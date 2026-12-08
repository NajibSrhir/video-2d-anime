#!/usr/bin/env node
// Draw frames of the one-file film headlessly.   node engine/film_check.mjs dist/FILM.html OUTDIR f1,f2,...   (f in 24 fps film frames)
import { spawn } from 'node:child_process';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { pathToFileURL } from 'node:url';
const [file, outDir, list] = process.argv.slice(2);
const frames = list.split(',').map(Number);
fs.mkdirSync(outDir, { recursive: true });
const LOCK = path.join(os.tmpdir(), 'video-2d-anime-gpu.lock');
const sleep = ms => new Promise(r => setTimeout(r, ms));
for (let k = 0; ; k++) { try { fs.mkdirSync(LOCK); fs.writeFileSync(path.join(LOCK, 'pid'), String(process.pid)); break; } catch { if (k > 600) throw new Error('lock'); try { const pid = +fs.readFileSync(path.join(LOCK, 'pid'), 'utf8'); try { process.kill(pid, 0); } catch { fs.rmSync(LOCK, { recursive: true, force: true }); } } catch {} await sleep(1000); } }
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'video-2d-anime-film-'));
const CHROME = process.env.CHROME || [
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '/Applications/Chromium.app/Contents/MacOS/Chromium',
  '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
  '/usr/bin/google-chrome', '/usr/bin/google-chrome-stable', '/usr/bin/chromium', '/usr/bin/chromium-browser', '/snap/bin/chromium',
  ...['PROGRAMFILES', 'PROGRAMFILES(X86)', 'LOCALAPPDATA'].flatMap(k => process.env[k] ? [
    process.env[k] + '\\Google\\Chrome\\Application\\chrome.exe', process.env[k] + '\\Microsoft\\Edge\\Application\\msedge.exe'] : []),
].find(p => fs.existsSync(p)) || 'google-chrome';
const chrome = spawn(CHROME, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${tmp}`, ...(process.platform === 'darwin' ? ['--use-angle=metal'] : []), '--enable-gpu', '--ignore-gpu-blocklist', '--hide-scrollbars', '--no-first-run', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
const done = code => { try { chrome.kill('SIGKILL'); } catch {} try { fs.rmSync(tmp, { recursive: true, force: true }); } catch {} try { fs.rmSync(LOCK, { recursive: true, force: true }); } catch {} process.exit(code); };
setTimeout(() => { console.error('timeout'); done(2); }, 20 * 60e3);
let buf = '', started = false;
chrome.stderr.on('data', async d => {
  buf += d; const m = buf.match(/DevTools listening on (ws:\/\/\S+)/); if (!m || started) return; started = true;
  try {
    const ws = new WebSocket(m[1]); await new Promise(r => ws.onopen = r);
    let seq = 0; const pending = new Map();
    ws.onmessage = ev => { const msg = JSON.parse(ev.data); const p = pending.get(msg.id); if (!p) return; pending.delete(msg.id); msg.error ? p.rej(new Error(msg.error.message)) : p.res(msg.result); };
    const send = (method, params = {}, sessionId) => new Promise((res, rej) => { const i = ++seq; pending.set(i, { res, rej }); ws.send(JSON.stringify({ id: i, method, params, sessionId })); });
    const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
    const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
    await send('Emulation.setDeviceMetricsOverride', { width: 1920, height: 1080, deviceScaleFactor: 1, mobile: false }, sessionId);
    await send('Page.enable', {}, sessionId);
    await send('Page.navigate', { url: pathToFileURL(path.resolve(file)).href + '?w=1920&h=1080' }, sessionId);
    const ev = async (expr, wait) => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: !!wait }, sessionId); if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails).slice(0, 600)); return r.result.value; };
    for (let k = 0; k < 800 && !(await ev('window.__READY===true')); k++) await sleep(150);
    const t0 = Date.now();
    for (const f of frames) {
      await ev(`window.__setFrame(${f})`, true);
      const err = await ev('window.__ERR||""'); if (err) { console.log('ERR at', f, err.slice(0, 800)); done(1); }
      const img = await send('Page.captureScreenshot', { format: 'jpeg', quality: 95 }, sessionId);
      fs.writeFileSync(path.join(outDir, String(Math.round(f * 100)).padStart(7, '0') + '.jpg'), Buffer.from(img.data, 'base64'));
    }
    console.log(`drew ${frames.length} frames in ${((Date.now() - t0) / 1000).toFixed(1)} s`);
    done(0);
  } catch (e) { console.error(String(e)); done(1); }
});
