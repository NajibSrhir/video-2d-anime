#!/usr/bin/env python3
"""Step 0: check every prerequisite of the skill and say how to fix what is missing."""
import importlib.util, os, platform, shutil, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import keys as KEYS

MAC = platform.system() == 'Darwin'
rows = []

def add(name, ok, fix, required=True):
    rows.append((name, ok, fix, required))

def run(cmd):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=20); return (r.stdout + r.stderr).strip()
    except Exception:
        return ''

# Python libraries
for mod, pkg in [('cv2', 'opencv-python'), ('numpy', 'numpy'), ('scipy', 'scipy'), ('PIL', 'pillow')]:
    add(f'python: {pkg}', importlib.util.find_spec(mod) is not None, f'{sys.executable} -m pip install {pkg}')

# Node 22+
node = shutil.which('node')
major = 0
if node:
    v = run([node, '--version']).lstrip('v').split('.')[0]
    major = int(v) if v.isdigit() else 0
add('node 22+', major >= 22, 'brew install node' if MAC else 'install Node 22+ from nodejs.org')

# Chrome
chrome = os.environ.get('CHROME') or next((p for p in [
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    shutil.which('google-chrome') or '', shutil.which('chromium') or ''] if p and os.path.exists(p)), '')
add('google chrome', bool(chrome), 'install Google Chrome, or set CHROME=/path/to/chrome')

# ffmpeg
add('ffmpeg', bool(os.environ.get('FFMPEG') or shutil.which('ffmpeg')),
    'brew install ffmpeg' if MAC else 'install ffmpeg, or set FFMPEG=/path')

# optional shader compiler
add('glslangValidator (optional, checks shaders before render)', bool(shutil.which('glslangValidator')),
    'brew install glslang' if MAC else 'install glslang-tools', required=False)

# image route
codex = shutil.which('codex')
codex_ok = bool(codex) and 'logged in' in run([codex, 'login', 'status']).lower()
keys = [k for k in KEYS.NAMES if KEYS.get(k)]  # environment or system keychain; the value is never printed
add('pictures: ChatGPT subscription through Codex CLI', codex_ok,
    'npm install -g @openai/codex, then: codex login (choose "Sign in with ChatGPT")', required=False)
add('pictures: API key (OPENAI_API_KEY or GEMINI_API_KEY)', bool(keys),
    'the user runs: python3 scripts/keys.py set OPENAI_API_KEY (hidden box, stored in the system keychain)', required=False)

missing = 0
for name, ok, fix, req in rows:
    print(f"{'OK     ' if ok else ('MISSING' if req else 'absent ')} {name}" + ('' if ok else f'\n        fix: {fix}'))
    missing += (not ok and req)
pictures = codex_ok or bool(keys)
print('\nGPU: WebGL2 is tested by the first render (render.mjs reports it if absent).')
if not pictures:
    print('PICTURES: no route ready. The user must pick one (or supply their own images) before key art.')
print('READY' if missing == 0 else f'NOT READY: {missing} required item(s) missing')
sys.exit(1 if missing else 0)
