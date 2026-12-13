"""Verify the actual simulator process before any subsequent install or launch."""
import filecmp
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import time


def require(ok, reason):
    if not ok:
        sys.exit(f'Launch mismatch: {reason}')


def output(*cmd):
    return subprocess.check_output(cmd, text=True).strip()


def info(app):
    with (app / 'Info.plist').open('rb') as stream:
        return plistlib.load(stream)


def verify(root, device, app, line, source):
    product = info(app)
    expected = product['CFBundleIdentifier']
    match = re.fullmatch(r'([\w.-]+): ([1-9]\d*)', line)
    require(match, line)
    launched, pid = match.groups()
    require(expected == launched, f'{source} {root} installed={expected} launched={launched}')
    container = Path(output('xcrun', 'simctl', 'get_app_container', device, launched, 'app'))
    installed = info(container)
    binary = container / installed['CFBundleExecutable']
    require(installed['CFBundleIdentifier'] == expected and
            filecmp.cmp(app / product['CFBundleExecutable'], binary, shallow=False),
            f'{root} installed bundle differs from product')
    time.sleep(3)
    process = Path(output('ps', '-p', pid, '-o', 'comm='))
    require(process.samefile(binary), f'{source} {root} pid={pid} not running installed executable')
    print('Verified', source, root, device, expected, pid, flush=True)
    screenshot = Path('_build') / (root + ('-script' if source == 'script' else '') + '.png')
    subprocess.run(['xcrun', 'simctl', 'io', device, 'screenshot', screenshot], check=True)
    subprocess.run(['xcrun', 'simctl', 'terminate', device, expected], check=True)
    for _ in range(50):
        if subprocess.run(['ps', '-p', pid], stdout=subprocess.DEVNULL).returncode == 1:
            print('Stopped', source, root, device, expected, pid, flush=True)
            return
        time.sleep(.1)
    sys.exit(f'Launch mismatch: {source} {root} {pid} still active')


if __name__ == '__main__':
    root, device, log = sys.argv[1:]
    receipt, = re.findall(r'^[\w.-]+: \d+$', Path(log).read_text(), re.M)
    app = Path('_build/hosts/DerivedData/Build/Products/Release-iphonesimulator/Basis.app')
    verify(root, device, app, receipt, 'script')
