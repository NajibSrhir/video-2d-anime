#!/usr/bin/env python3
"""Build a shot page.   python3 engine/build.py shots/<id>
Bundles build/consts.glsl + engine/engine.glsl + shots/<id>/shot.glsl with the vendored vendored GLSL library, lints
it, and writes shots/<id>/build/shot.html (self-contained: shaders + gzip geometry). Run engine/trace.py first."""
import subprocess, sys, json, pathlib, gzip, base64
shot = pathlib.Path(sys.argv[1]).resolve()
eng = pathlib.Path(__file__).resolve().parent
tool = eng / 'vendor' / 'scripts' / 'glsl_tools.py'
consts = (shot / 'build' / 'consts.glsl').read_text()
def bundle(name, text):
    src = shot / 'build' / f'_{name}.glsl'; out = shot / 'build' / f'{name}.bundled.glsl'
    src.write_text(text)
    subprocess.run([sys.executable, '-I', str(tool), 'bundle', str(src), '-o', str(out)], check=True)
    # the host page declares uData and uDist; declare them for the compile check only
    chk = shot / 'build' / f'_{name}.check.glsl'
    chk.write_text('uniform sampler2D uData;\nuniform sampler2D uDist;\n' + out.read_text())
    r = subprocess.run([sys.executable, '-I', str(tool), 'check', str(chk)], capture_output=True, text=True)
    bad = [l for l in r.stdout.splitlines() if l.startswith('ERROR')]
    if bad: print('\n'.join(bad)); sys.exit(1)
    src.unlink(); chk.unlink()
    return out.read_text()
shot_src = (shot / 'shot.glsl').read_text()
import re
clash = re.findall(r'^\s*#define\s+(PI|TAU)\b', shot_src, re.M)
if clash: print(f"ERROR shot.glsl must not #define {', '.join(sorted(set(clash)))}: they are library constants (the bundle then fails with 'undeclared identifier')"); sys.exit(1)
defaults = ''.join(f'#ifndef {k}\n#define {k} {v}\n#endif\n' for k, v in (('SHOT_GRAIN', '0.022'), ('SHOT_VIGNETTE', '0.30')))
main = bundle('shot', consts + '\n' + (eng / 'engine.glsl').read_text() + '\n' + shot_src + '\n' + defaults + (eng / 'main.glsl').read_text())
dist = bundle('dist', consts + '\n' + (eng / 'dist.glsl').read_text())
raw, packed = shot / 'build' / 'data.f32', shot / 'build' / 'data.f32.gz'          # a repo may ship only the gzip geometry
data = base64.b64encode(gzip.compress(raw.read_bytes(), 6) if raw.exists() else packed.read_bytes()).decode()
esc = lambda s: json.dumps(s).replace('</', '<\\/')
html = (eng / 'host.html').read_text()
html = html.replace('/*__TITLE__*/', f'shot {shot.name}').replace('/*__SHOT__*/""', esc(main)).replace('/*__DIST__*/""', esc(dist))
html = html.replace('/*__META__*/{}', (shot / 'build' / 'meta.json').read_text()).replace('/*__DATA__*/""', '"' + data + '"')
(shot / 'build' / 'shot.html').write_text(html)
print('wrote', shot / 'build' / 'shot.html', len(html), 'bytes')
