"""Drive a dedicated Android acceptance build on a local emulator. No app data reset."""
import argparse
from datetime import datetime
from hashlib import sha256
from pathlib import Path
import re
import subprocess
import time
import xml.etree.ElementTree as ET

APP = 'com.shunshou.shunshou_ledger'
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--adb', default='adb')
parser.add_argument('--serial', required=True)
parser.add_argument('--tag', required=True)
parser.add_argument('--out', type=Path, required=True)
parser.add_argument('--scenario', type=Path)
parser.add_argument('actions', nargs='*')
args = parser.parse_args()
if not re.fullmatch(r'127\.0\.0\.1:\d+|emulator-\d+', args.serial):
    parser.error('只支持本机模拟器')
if not re.fullmatch('uat[0-9a-z]{1,16}', args.tag):
    parser.error('只运行验收包')
package = APP + '.' + args.tag
args.out.mkdir(exist_ok=True, parents=True)


def adb(*cmd, binary=False):
    call = [args.adb, '-s', args.serial, *map(str, cmd)]
    data = subprocess.run(call, capture_output=True, check=True, timeout=45).stdout
    return data if binary else data.decode('utf-8', errors='replace').strip()


def shell(*cmd):
    return adb('shell', *cmd)


def foreground():
    windows = shell('dumpsys', 'window')
    if not any('mCurrentFocus=' in x and package + '/' in x for x in windows.splitlines()):
        raise RuntimeError('当前窗口不是指定的独立验收包，停止操作')


def labels():
    raw = adb('exec-out', 'uiautomator', 'dump', '/dev/tty')
    result = []
    if '<hierarchy' in raw and '</hierarchy>' in raw:
        root = ET.fromstring(raw[raw.index('<hierarchy'):raw.index('</hierarchy>') + 12])
        for n in root.iter('node'):
            text = (n.get('content-desc') or n.get('text') or '').strip()
            if text and n.get('package') == package:
                result.append((text, n.get('bounds')))
    return result


def perform(action):
    op, _, value = action.partition('=')
    if op in ('launch', 'restart'):
        if op == 'restart':
            shell('am', 'force-stop', package)
        info = shell('am', 'start', '-W', '-n', package + '/' + APP + '.MainActivity')
        if 'Status: ok' not in info:
            raise RuntimeError(info)
        time.sleep(2)
        foreground()
        return package + ' ' + ' '.join(x for x in info.splitlines() if x.startswith('TotalTime:'))
    if op == 'wait':
        time.sleep(float(value))
        return ''
    foreground()
    if op == 'show':
        for label, bounds in labels():
            print(bounds, label.replace('\n', ' / '))
    elif op in ('tap', 'expect') and value:
        for attempt in range(3):
            matches = [(s, b) for s, b in labels() if value in s]
            if matches:
                break
            time.sleep(.4)
        if not matches:
            raise AssertionError('未见 ' + value)
        text, box = min(matches, key=lambda pair: len(pair[0]))
        if op == 'tap':
            foreground()
            x, y, r, b = map(int, re.findall(r'-?\d+', box))
            shell('input', 'tap', (x+r)//2, (y+b)//2)
            time.sleep(.45)
        return box + ' ' + ' / '.join(text.splitlines())
    elif op == 'shot' and re.fullmatch('[a-zA-Z0-9_-]+', value):
        data = adb('exec-out', 'screencap', '-p', binary=True)
        foreground()
        if not data.startswith(b'\x89PNG'):
            raise RuntimeError('截图无效')
        with (args.out / (value + '.png')).open('xb') as f:
            f.write(data)
        return sha256(data).hexdigest()
    elif op in ('point', 'swipe'):
        size = re.findall(r'(\d+)x(\d+)', shell('wm', 'size'))[-1]
        density = int(re.findall(r'\d+', shell('wm', 'density'))[-1])
        if tuple(int(x)*160/density for x in size) != (360, 640):
            raise ValueError('坐标步骤仅限 360 × 640 逻辑像素')
        points = [int(float(x) * density / 160) for x in value.split(',')]
        if op == 'point' and len(points) == 2:
            shell('input', 'tap', *points)
        elif op == 'swipe' and len(points) == 4:
            shell('input', 'swipe', *points, 380)
        else:
            raise ValueError(action)
    elif op == 'back':
        shell('input', 'keyevent', 'KEYCODE_BACK')
    elif op == 'input' and re.fullmatch('[a-zA-Z0-9.]+', value):
        shell('input', 'text', value)
    elif op == 'errors':
        pid = shell('pidof', '-s', package)
        if not pid.isdigit():
            raise RuntimeError('应用进程不存在')
        logs = adb('logcat', '-d', '--pid=' + pid, 'flutter:I', 'AndroidRuntime:E', '*:S')
        if re.search('FATAL EXCEPTION|Unhandled Exception|EXCEPTION CAUGHT|overflowed by| E (flutter|AndroidRuntime)', logs, re.I):
            raise RuntimeError('当前应用进程日志有错误标记')
        return f'pid={pid} markers=0'
    else:
        raise ValueError(action)
    time.sleep(.45)
    return ''


steps = args.scenario.read_text(encoding='utf-8').splitlines() if args.scenario else []
for step in [*steps, *args.actions]:
    step = step.strip()
    if not step or step.startswith('#'):
        continue
    stamp = datetime.now().astimezone().isoformat(timespec='seconds')
    with (args.out / 'actions.txt').open('a', encoding='utf-8') as log:
        try:
            line = f'{stamp} OK {step} {perform(step)}'.rstrip()
        except Exception as error:
            print(stamp, 'STOP', step, type(error).__name__, str(error), file=log)
            raise
        print(line, file=log)
        print(line, flush=True)
