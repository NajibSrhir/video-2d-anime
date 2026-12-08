#!/usr/bin/env python3
"""Step 0: check every prerequisite of the skill and say how to fix what is missing."""
import importlib.util, os, platform, shutil, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import keys as KEYS

SYS = platform.system()
MAC, WIN = SYS == 'Darwin', SYS == 'Windows'

def how(mac, win, linux):
    """The install command for the machine this runs on."""
    return mac if MAC else win if WIN else linux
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
add('node 22+', major >= 22, how('brew install node', 'winget install OpenJS.NodeJS.LTS', 'install Node 22+ from nodejs.org or your package manager'))

# Chrome
win_dirs = [os.environ.get(k, '') for k in ('PROGRAMFILES', 'PROGRAMFILES(X86)', 'LOCALAPPDATA')]
chrome = os.environ.get('CHROME') or next((p for p in [
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '/Applications/Chromium.app/Contents/MacOS/Chromium',
    '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
    *[os.path.join(d, 'Google', 'Chrome', 'Application', 'chrome.exe') for d in win_dirs if d],
    *[os.path.join(d, 'Microsoft', 'Edge', 'Application', 'msedge.exe') for d in win_dirs if d],
    *[shutil.which(n) or '' for n in ('google-chrome', 'google-chrome-stable', 'chromium', 'chromium-browser')],
    '/snap/bin/chromium'] if p and os.path.exists(p)), '')
add('browser (Chrome, Chromium or Edge)', bool(chrome),
    how('brew install --cask google-chrome', 'winget install Google.Chrome', 'install google-chrome or chromium')
    + ', or set CHROME to the browser path')

# ffmpeg
add('ffmpeg', bool(os.environ.get('FFMPEG') or shutil.which('ffmpeg')),
    how('brew install ffmpeg', 'winget install Gyan.FFmpeg', 'sudo apt install ffmpeg (or your package manager)')
    + ', or set FFMPEG to its path')

# optional shader compiler
add('glslangValidator (optional, checks shaders before render)', bool(shutil.which('glslangValidator')),
    how('brew install glslang', 'winget install KhronosGroup.glslang (or skip)', 'sudo apt install glslang-tools'), required=False)

# image route
codex = shutil.which('codex')
codex_ok = bool(codex) and 'logged in' in run([codex, 'login', 'status']).lower()
keys = [k for k in KEYS.NAMES if KEYS.get(k)]  # environment or system keychain; the value is never printed
add('pictures: ChatGPT subscription through Codex CLI', codex_ok,
    'npm install -g @openai/codex, then: codex login (choose "Sign in with ChatGPT")', required=False)
add('pictures: API key (OPENAI_API_KEY or GEMINI_API_KEY)', bool(keys),
    f'the user runs: {os.path.basename(sys.executable)} scripts/keys.py set OPENAI_API_KEY (hidden box, stored in the system keychain)', required=False)

missing = 0
for name, ok, fix, req in rows:
    print(f"{'OK     ' if ok else ('MISSING' if req else 'absent ')} {name}" + ('' if ok else f'\n        fix: {fix}'))
    missing += (not ok and req)
pictures = codex_ok or bool(keys)
print(f'\nSystem: {SYS} {platform.machine()}, Python {platform.python_version()} at {sys.executable}')
print('GPU: WebGL2 is tested by the first render (render.mjs reports it if absent).')
if not pictures:
    print('PICTURES: no route ready. The user must pick one (or supply their own images) before key art.')
print('READY' if missing == 0 else f'NOT READY: {missing} required item(s) missing')
sys.exit(1 if missing else 0)
