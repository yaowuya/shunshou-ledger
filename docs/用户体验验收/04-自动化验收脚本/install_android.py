"""Install or update the single acceptance package on an explicitly selected local emulator."""
import argparse
from datetime import datetime
from hashlib import sha256
from pathlib import Path
import re
import subprocess
import zipfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--sdk', required=True, type=Path)
parser.add_argument('--tools', default='36.0.0')
parser.add_argument('--serial', required=True)
parser.add_argument('--out', type=Path, required=True)
parser.add_argument('apk', type=Path)
args = parser.parse_args()
if not re.fullmatch(r'127\.0\.0\.1:\d+|emulator-\d+', args.serial):
    parser.error('只允许本机模拟器')
adb = [args.sdk / 'platform-tools/adb.exe', '-s', args.serial]
aapt = args.sdk / 'build-tools' / args.tools / 'aapt.exe'


def output(*cmd):
    return subprocess.check_output(cmd, timeout=90).decode('utf-8').strip()


badging = output(aapt, 'dump', 'badging', args.apk)
package = re.match(r"package: name='(com\.shunshou\.shunshou_ledger\.uat[0-9a-z]{1,16})'", badging)
if not package or "application-label:'顺手记验收'" not in badging:
    parser.error('包名或显示名称不符合验收包规则')
name = package.group(1)
installed = [
    line.removeprefix('package:').strip()
    for line in output(*adb, 'shell', 'pm', 'list', 'packages', 'com.shunshou.shunshou_ledger.uat').splitlines()
    if line.strip().startswith('package:')
]
others = [p for p in installed if p != name]
if others:
    parser.error('模拟器已存在其他验收包 ' + ', '.join(others) + '；只更新同一个验收包，不再并排安装多个副本')
updating = name in installed
with zipfile.ZipFile(args.apk) as archive:
    if archive.testzip() is not None or not archive.getinfo('lib/x86_64/libapp.so').file_size:
        parser.error('验收包损坏或缺少 x86_64')
info = [datetime.now().astimezone().isoformat(timespec='seconds'),
        'mode: update (-r)' if updating else 'mode: fresh install',
        'APK SHA256 ' + sha256(args.apk.read_bytes()).hexdigest(),
        *(x for x in badging.splitlines() if x.startswith(('package:', 'sdkVersion:', 'targetSdkVersion:',
                                                         'uses-permission:', 'application-label:'))),
        'Android ' + output(*adb, 'shell', 'getprop', 'ro.build.version.release'),
        output(*adb, 'shell', 'wm', 'size'), output(*adb, 'shell', 'wm', 'density')]
args.out.mkdir(parents=True, exist_ok=True)
with (args.out / 'install.txt').open('x', encoding='utf-8') as log:
    install_cmd = [*adb, 'install', *(('-r',) if updating else ()), args.apk]
    info.append(output(*install_cmd))
    info.append(output(*adb, 'shell', 'pm', 'list', 'packages', name))
    print(*info, sep='\n', file=log)
    print(*info, sep='\n')
if info[-1] != 'package:' + name or 'Success' not in info[-2]:
    raise RuntimeError('未能确认验收包已安装')
