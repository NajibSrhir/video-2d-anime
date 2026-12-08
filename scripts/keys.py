#!/usr/bin/env python3
"""Keep an image-generator API key out of the chat, out of files and out of the shell profile.

  python3 keys.py set OPENAI_API_KEY      ask for the key in a hidden box, store it in the system keychain
  python3 keys.py has OPENAI_API_KEY      say stored / not stored (never prints the key)
  python3 keys.py run -- <command ...>    run a command with every stored key in its environment
  python3 keys.py delete OPENAI_API_KEY   remove it

macOS: Keychain (`security`, built in). Windows: Credential Manager, Linux: Secret Service, both through the
`keyring` Python package (pip install keyring). With no terminal, a small window asks for the key on any system.
The key is typed by the user only. An agent never types it, reads it aloud or writes it anywhere.
"""
import getpass, os, platform, re, subprocess, sys

NAMES = ('OPENAI_API_KEY', 'GEMINI_API_KEY')
SERVICE = 'video-2d-anime'
MAC = platform.system() == 'Darwin'
USER = getpass.getuser()
SAFE = re.compile(r'^[A-Za-z0-9_.\-]{8,400}$')


def _keyring():
    try:
        import keyring
        return keyring
    except ImportError:
        sys.exit(f'No keychain library: run "{sys.executable} -m pip install keyring", then try again.')


def get(name):
    """The key from the environment, else from the keychain, else ''."""
    if os.environ.get(name):
        return os.environ[name]
    if MAC:
        r = subprocess.run(['security', 'find-generic-password', '-a', USER, '-s', f'{SERVICE}:{name}', '-w'],
                           capture_output=True, text=True)
        return r.stdout.strip() if r.returncode == 0 else ''
    try:
        import keyring
        return keyring.get_password(SERVICE, name) or ''
    except Exception:
        return ''


def _ask(name):
    """Hidden entry: a hidden terminal prompt, else a system dialog (macOS), else a small window (any system)."""
    if sys.stdin.isatty():
        return getpass.getpass(f'{name} (hidden, nothing will show): ').strip()
    if not MAC:
        try:
            import tkinter
            from tkinter import simpledialog
            root = tkinter.Tk(); root.withdraw(); root.attributes('-topmost', True)
            v = simpledialog.askstring('video-2d-anime', f'Paste your {name}. It is stored in your system keychain only.',
                                       show='*', parent=root)
            root.destroy()
        except Exception:
            sys.exit('No window available: run this command yourself in a terminal, the key is typed hidden.')
        if not v:
            sys.exit('Cancelled: nothing stored.')
        return v.strip()
    script = (f'display dialog "Paste your {name}. It is stored in your Mac keychain only." '
              'default answer "" with hidden answer with title "video-2d-anime" buttons {"Cancel", "Store"} '
              'default button "Store"\nreturn text returned of result')
    r = subprocess.run(['osascript', '-e', script], capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit('Cancelled: nothing stored.')
    return r.stdout.strip()


def store(name, value):
    if not SAFE.match(value):
        sys.exit('That does not look like an API key (empty, too short or unexpected characters): nothing stored.')
    if MAC:
        # through stdin of `security -i`, so the key never appears in a process list
        cmd = f'add-generic-password -U -a "{USER}" -s "{SERVICE}:{name}" -w "{value}"\n'
        r = subprocess.run(['security', '-i'], input=cmd, capture_output=True, text=True)
        if r.returncode != 0 or not get(name):
            sys.exit('The keychain refused the key: ' + (r.stderr.strip()[:200] or 'unknown reason'))
    else:
        _keyring().set_password(SERVICE, name, value)
    print(f'stored: {name} (in the system keychain, service "{SERVICE}:{name}")')


def delete(name):
    if MAC:
        subprocess.run(['security', 'delete-generic-password', '-a', USER, '-s', f'{SERVICE}:{name}'],
                       capture_output=True, text=True)
    else:
        try:
            _keyring().delete_password(SERVICE, name)
        except Exception:
            pass
    print(f'removed: {name}')


def main(a):
    if len(a) >= 2 and a[0] in ('set', 'has', 'delete'):
        name = a[1]
        if not re.match(r'^[A-Z][A-Z0-9_]{2,40}$', name):
            sys.exit('Key names look like OPENAI_API_KEY.')
        if a[0] == 'set':
            store(name, sys.stdin.readline().strip() if '--stdin' in a else _ask(name))
        elif a[0] == 'has':
            ok = bool(get(name)); print(f"{name}: {'stored' if ok else 'not stored'}"); sys.exit(0 if ok else 1)
        else:
            delete(name)
    elif len(a) >= 3 and a[0] == 'run' and a[1] == '--':
        env = dict(os.environ)
        for n in NAMES:
            v = get(n)
            if v:
                env[n] = v
        os.execvpe(a[2], a[2:], env)
    else:
        sys.exit(__doc__)


if __name__ == '__main__':
    main(sys.argv[1:])
