#!/usr/bin/env node
// Render a built shot to frames, an mp4 and review sheets.   node engine/render.mjs shots/<id> [options]
//   --frames a-b     only these frames (default: all)          --w 1920 --h 1080   output size
//   --still 0,18,36  just these frames as qa/still_NNNN.jpg (fast look; no mp4)
//   --half           render at 960x540 (quick motion check)        --fps 30   output frame rate (default 30)
// Shots are written in 24 fps frame numbers (f); the renderer samples them at --fps, so a 72-frame shot gives 90
// output frames at 30 fps. --frames and --still are in the shot's own 24 fps frame numbers.
// Writes shots/<id>/frames/NNNN.jpg, shots/<id>/<id>.mp4, shots/<id>/qa/sheet.jpg (8 frames across the shot) and
// qa/strip.jpg (8 consecutive frames from the middle). One render at a time on this machine: it waits for a lock.
import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { pathToFileURL } from 'node:url';
const args = process.argv.slice(2);
const shot = path.resolve(args[0]); const id = path.basename(shot);
const opt = { w: 1920, h: 1080, frames: null, still: null, fps: 30 };
for (let i = 1; i < args.length; i++) {
  if (args[i] === '--w') opt.w = +args[++i]; else if (args[i] === '--h') opt.h = +args[++i];
  else if (args[i] === '--frames') opt.frames = args[++i].split('-').map(Number);
  else if (args[i] === '--still') opt.still = args[++i].split(',').map(Number);
  else if (args[i] === '--half') { opt.w = 960; opt.h = 540; }
  else if (args[i] === '--fps') opt.fps = +args[++i];
}
const FFMPEG = process.env.FFMPEG || 'ffmpeg';
const CHROME = process.env.CHROME || [
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '/Applications/Chromium.app/Contents/MacOS/Chromium',
  '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
  '/usr/bin/google-chrome', '/usr/bin/google-chrome-stable', '/usr/bin/chromium', '/usr/bin/chromium-browser', '/snap/bin/chromium',
  ...['PROGRAMFILES', 'PROGRAMFILES(X86)', 'LOCALAPPDATA'].flatMap(k => process.env[k] ? [
    process.env[k] + '\\Google\\Chrome\\Application\\chrome.exe', process.env[k] + '\\Microsoft\\Edge\\Application\\msedge.exe'] : []),
].find(p => fs.existsSync(p)) || 'google-chrome';
const LOCK = path.join(os.tmpdir(), 'video-2d-anime-gpu.lock');
const sleep = ms => new Promise(r => setTimeout(r, ms));
async function lock() {
  for (let k = 0; k < 2400; k++) {
    try { fs.mkdirSync(LOCK); fs.writeFileSync(path.join(LOCK, 'pid'), String(process.pid)); return; }
    catch {
      try {
        const pid = +fs.readFileSync(path.join(LOCK, 'pid'), 'utf8'); let alive = true;
        try { process.kill(pid, 0); } catch { alive = false; }
        if (!alive || Date.now() - fs.statSync(LOCK).mtimeMs > 15 * 60e3) fs.rmSync(LOCK, { recursive: true, force: true });
      } catch {}
      await sleep(1000);
    }
  }
  throw new Error('GPU lock timeout');
}
const unlock = () => { try { if (+fs.readFileSync(path.join(LOCK, 'pid'), 'utf8') === process.pid) fs.rmSync(LOCK, { recursive: true, force: true }); } catch {} };
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'video-2d-anime-chrome-'));
let chrome;
const done = code => { try { chrome && chrome.kill('SIGKILL'); } catch {} try { fs.rmSync(tmp, { recursive: true, force: true }); } catch {} unlock(); process.exit(code); };
process.on('SIGINT', () => done(130)); process.on('SIGTERM', () => done(143));
await lock();
chrome = spawn(CHROME, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${tmp}`,
  ...(process.platform === 'darwin' ? ['--use-angle=metal'] : []), '--enable-gpu', '--ignore-gpu-blocklist', '--hide-scrollbars', '--no-first-run', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
const killer = setTimeout(() => { console.error('render timeout'); done(2); }, 40 * 60e3);
let buf = '', started = false;
chrome.stderr.on('data', async d => {
  buf += d; const m = buf.match(/DevTools listening on (ws:\/\/\S+)/); if (!m || started) return; started = true;
  try {
    const ws = new WebSocket(m[1]); await new Promise(r => ws.onopen = r);
    let seq = 0; const pending = new Map();
    ws.onmessage = ev => { const msg = JSON.parse(ev.data); const p = pending.get(msg.id); if (!p) return; pending.delete(msg.id); clearTimeout(p.timer); msg.error ? p.rej(new Error(msg.error.message)) : p.res(msg.result); };
    const send = (method, params = {}, sessionId) => new Promise((res, rej) => { const i = ++seq; const timer = setTimeout(() => { pending.delete(i); rej(new Error(method + ' timed out')); }, 180e3); pending.set(i, { res, rej, timer }); ws.send(JSON.stringify({ id: i, method, params, sessionId })); });
    const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
    const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
    await send('Emulation.setDeviceMetricsOverride', { width: opt.w, height: opt.h, deviceScaleFactor: 1, mobile: false }, sessionId);
    await send('Page.enable', {}, sessionId);
    await send('Page.navigate', { url: pathToFileURL(path.join(shot, 'build', 'shot.html')).href + `?w=${opt.w}&h=${opt.h}` }, sessionId);
    const ev = async expr => (await send('Runtime.evaluate', { expression: expr, returnByValue: true }, sessionId)).result.value;
    for (let k = 0; k < 600 && !(await ev('window.__READY===true')); k++) await sleep(150);
    const err = await ev('window.__ERR||""'); if (err) { console.log(err); done(1); }
    const total = await ev('window.__FRAMES');
    const k = opt.fps / 24, f0 = opt.frames ? opt.frames[0] : 0, f1 = opt.frames ? opt.frames[1] + 1 : total;
    const list = opt.still ? opt.still.map(f => [f, f]) : Array.from({ length: Math.round((f1 - f0) * k) }, (_, i) => [Math.round(f0 * k) + i, (Math.round(f0 * k) + i) / k]);
    const outDir = path.join(shot, opt.still ? 'qa' : 'frames'); fs.mkdirSync(outDir, { recursive: true }); fs.mkdirSync(path.join(shot, 'qa'), { recursive: true });
    const t0 = Date.now();
    if (!opt.still && !opt.frames) for (const old of fs.readdirSync(outDir)) if (/^\d{4}\.jpg$/.test(old)) fs.rmSync(path.join(outDir, old));
    for (const [n, f] of list) {
      await ev(`window.__setFrame(${f}, ${n})`);
      const shotImg = await send('Page.captureScreenshot', { format: 'jpeg', quality: 96 }, sessionId);
      fs.writeFileSync(path.join(outDir, (opt.still ? 'still_' : '') + String(n).padStart(4, '0') + '.jpg'), Buffer.from(shotImg.data, 'base64'));
    }
    console.log(`rendered ${list.length} frame(s) of ${id} at ${opt.w}x${opt.h}, ${opt.fps} fps, in ${((Date.now() - t0) / 1000).toFixed(1)} s`);
    clearTimeout(killer);
    try { chrome.kill('SIGKILL'); } catch {}
    unlock();
    if (!opt.still && !opt.frames) {
      const run = a => { const r = spawnSync(FFMPEG, ['-y', '-v', 'error', ...a]); if (r.status !== 0) console.error(String(r.stderr)); };
      run(['-framerate', String(opt.fps), '-i', path.join(outDir, '%04d.jpg'), '-c:v', 'libx264', '-crf', '14', '-preset', 'medium', '-pix_fmt', 'yuv420p', '-threads', '3', path.join(shot, id + '.mp4')]);
      const nOut = list.length, step = Math.max(1, Math.floor(nOut / 8)), mid = Math.max(0, Math.floor(nOut / 2) - 4);
      run(['-framerate', String(opt.fps), '-i', path.join(outDir, '%04d.jpg'), '-vf', `select='not(mod(n\\,${step}))',scale=640:-2,tile=4x2`, '-frames:v', '1', '-q:v', '3', path.join(shot, 'qa', 'sheet.jpg')]);
      run(['-framerate', String(opt.fps), '-start_number', String(mid), '-i', path.join(outDir, '%04d.jpg'), '-vf', 'scale=640:-2,tile=4x2', '-frames:v', '1', '-q:v', '3', path.join(shot, 'qa', 'strip.jpg')]);
      console.log('wrote', path.join(shot, id + '.mp4'), 'and qa/sheet.jpg, qa/strip.jpg');
    }
    done(0);
  } catch (e) { console.error(String(e)); done(1); }
});
