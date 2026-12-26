"""Validate the APK and save a human-readable, app-scoped build record."""
from datetime import datetime
from hashlib import sha256
import argparse
import os
from pathlib import Path
import subprocess
from zipfile import ZipFile

parser = argparse.ArgumentParser()
parser.add_argument('--sdk', type=Path, default=os.environ.get('ANDROID_HOME'))
parser.add_argument('--build-tools', default='36.0.0')
parser.add_argument('--apk', type=Path, default=Path('build/app/outputs/flutter-apk/app-release.apk'))
parser.add_argument('--log', type=Path, default=Path('docs/verification/logs/release-apk.log'))
args = parser.parse_args()
if args.sdk is None:
    parser.error('Pass --sdk or set ANDROID_HOME')
tools = args.sdk / 'build-tools' / args.build_tools
apk = args.apk
summary = [datetime.now().astimezone().isoformat(timespec='seconds'),
           f'APK {apk.name}  {apk.stat().st_size} bytes',
           'SHA-256 ' + sha256(apk.read_bytes()).hexdigest()]
with ZipFile(apk) as package:
    assert package.testzip() is None, 'Damaged APK'
    for abi in ['armeabi-v7a', 'arm64-v8a', 'x86_64']:
        for name in ['libflutter.so', 'libapp.so']:
            assert package.getinfo(f'lib/{abi}/{name}').file_size > 0
    assert package.getinfo('assets/flutter_assets/assets/categories.json').file_size > 0
    summary.append('PASS archive integrity, Flutter code for three ABIs, local SVG catalog')
badging = subprocess.check_output([tools / ('aapt.exe' if os.name == 'nt' else 'aapt'),
                                   'dump', 'badging', apk]).decode('utf8')
assert "package: name='com.shunshou.shunshou_ledger'" in badging
assert "application-label:'顺手记'" in badging
summary.extend(line for line in badging.splitlines() if line.startswith((
    'package:', 'sdkVersion:', 'targetSdkVersion:', 'application-label:',
    'uses-permission:', 'native-code:')))
verify = subprocess.check_output(['java', '-jar', tools / 'lib' / 'apksigner.jar',
                                  'verify', '--verbose', apk])
summary.append(verify.decode('utf8', errors='replace').strip())
summary.append('PASS APK verification')
report = '\n'.join(summary) + '\n'
args.log.parent.mkdir(exist_ok=True, parents=True)
args.log.write_text(report, encoding='utf8')
print(report)
