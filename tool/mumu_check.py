"""Capture timestamped, app-scoped evidence from a selected local MuMu instance.

Use Python -I -X utf8. Actions run in order and stop on failed checks.
Coordinates use a 360 x 640 reference frame. No device data is cleared.
"""
import argparse
from datetime import datetime
from hashlib import sha256
from pathlib import Path
import re
import subprocess
import time
import xml.etree.ElementTree as ET

PACKAGE = 'com.shunshou.shunshou_ledger'
parser = argparse.ArgumentParser()
parser.add_argument('--adb', default='adb')
parser.add_argument('--serial', required=True)
parser.add_argument('--out', type=Path, default=Path('docs/verification'))
parser.add_argument('actions', nargs='+')
args = parser.parse_args()
if not re.fullmatch(r'127\.0\.0\.1:\d+', args.serial):
    parser.error('Select the local MuMu ADB address explicitly')
logs = args.out / 'logs'
shots = args.out / 'screenshots'
for folder in (logs, shots):
    folder.mkdir(exist_ok=True, parents=True)


def log(text):
    line = f'{datetime.now().astimezone().isoformat(timespec="seconds")} {text}'
    print(line, flush=True)
    with (logs / 'mumu-actions.log').open('a', encoding='utf-8') as f:
        print(line, file=f)


def adb(*cmd, binary=False):
    result = subprocess.run([args.adb, '-s', args.serial, *map(str, cmd)],
                            capture_output=True, timeout=50, check=True)
    return result.stdout if binary else result.stdout.decode('utf8').strip()


def shell(*cmd):
    return adb('shell', *cmd)


def foreground():
    # A different build can share both the package prefix and activity class.
    current = shell('dumpsys', 'activity', 'activities').splitlines()
    focused = [line for line in current if 'mCurrentFocus=' in line]
    if not focused:
        focused = [line for line in current if 'ResumedActivity' in line]
    if not any(f' {PACKAGE}/' in line for line in focused):
        raise RuntimeError('Target app is not in foreground')


def nodes():
    for _ in range(3):
        output = adb('exec-out', 'uiautomator', 'dump', '/dev/tty')
        if '<hierarchy' in output and '</hierarchy>' in output:
            tree = ET.fromstring(output[output.index('<hierarchy'):output.index('</hierarchy>') + 12])
            return [n.attrib for n in tree.iter('node') if n.attrib.get('package') == PACKAGE]
        time.sleep(.4)
    raise RuntimeError('Accessibility hierarchy unavailable')


def label(node):
    return (node.get('content-desc') or node.get('text') or '').strip()


def locate(text):
    items = nodes()
    matching = [n for n in items if text in label(n)]
    if not matching:
        raise AssertionError('Not visible in app: ' + text)
    return min(matching, key=lambda n: len(label(n)))


def run(action):
    op, _, value = action.partition('=')
    if op == 'launch' or op == 'restart':
        if op == 'restart':
            shell('am', 'force-stop', PACKAGE)
        result = shell('am', 'start', '-W', '-n', PACKAGE + '/.MainActivity')
        if 'Status: ok' not in result:
            raise RuntimeError('Android activity did not start')
        time.sleep(1.6)
        foreground()
        log(f'PASS {op} ' + ' '.join(x.strip() for x in result.splitlines()
                                      if 'Status:' in x or 'TotalTime:' in x))
        return
    if op == 'wait':
        time.sleep(float(value))
        return
    foreground()
    if op == 'list':
        for n in nodes():
            if label(n):
                print(n['bounds'], label(n)[:90])
        return
    if op == 'shot':
        if not re.fullmatch('[a-zA-Z0-9_-]+', value):
            raise ValueError('Invalid screenshot name')
        data = adb('exec-out', 'screencap', '-p', binary=True)
        if not data.startswith(b'\x89PNG'):
            raise ValueError('Invalid PNG')
        (shots / (value + '.png')).write_bytes(data)
        log(f'CAPTURE {value}.png {len(data)} bytes SHA-256 {sha256(data).hexdigest()}')
        return
    if op == 'logs':
        pid = shell('pidof', '-s', PACKAGE)
        if not pid.isdigit():
            raise RuntimeError('No process')
        rows = adb('logcat', '-d', '--pid=' + pid, '-v', 'threadtime', 'flutter:I', 'AndroidRuntime:E', '*:S')
        rows = re.sub(r'https?://\S+', '[URL omitted]', rows)
        with (logs / 'mumu-app.log').open('a', encoding='utf-8') as f:
            print(f'\n{datetime.now().isoformat()} pid={pid}\n{rows}', file=f)
        failures = re.findall(r'FATAL EXCEPTION|Unhandled Exception|EXCEPTION CAUGHT|overflowed by|\bE (?:flutter|AndroidRuntime)\b', rows, re.I)
        log(f'CHECK pid={pid} Flutter/AndroidRuntime error markers={len(failures)}')
        if failures:
            raise AssertionError('See mumu-app.log')
        return
    if op in ('tap', 'expect'):
        node = locate(value)
        if op == 'expect':
            log(f'PASS visible {value}')
            return
        x, y, r, b = map(int, re.findall(r'\d+', node['bounds']))
        foreground()  # The target can change while collecting the UI hierarchy.
        shell('input', 'tap', (x+r)//2, (y+b)//2)
    elif op in ('point', 'swipe'):
        dims = re.findall(r'(\d+)x(\d+)', shell('wm', 'size'))[-1]
        coords = [round(float(v) * int(dims[i % 2]) / (360,640)[i % 2]) for i,v in enumerate(value.split(','))]
        if op == 'point' and len(coords) == 2:
            shell('input', 'tap', *coords)
        elif op == 'swipe' and len(coords) == 4:
            shell('input', 'swipe', *coords, 380)
        else:
            raise ValueError('Bad coordinate count')
    elif op == 'back':
        shell('input', 'keyevent', 'KEYCODE_BACK')
    elif op == 'input' and re.fullmatch('[A-Za-z0-9.]+', value):
        shell('input', 'text', value)
    else:
        raise ValueError('Invalid test step')
    log('ACTION '+action)
    time.sleep(.45)


log('DEVICE ' + args.serial + ' ' + PACKAGE)
for action in args.actions:
    try:
        run(action)
    except Exception as error:
        log(f'FAIL {action} {type(error).__name__} {error}')
        raise
