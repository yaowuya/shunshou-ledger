"""Build a separately installable Flutter acceptance package without changing the checkout."""
import argparse
import hashlib
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[3]
APP = 'com.shunshou.shunshou_ledger'


def replace_once(path, original, new):
    text = path.read_text(encoding='utf-8')
    if text.count(original) != 1:
        raise ValueError(f'请核对当前 Android 配置 {path.name}')
    path.write_text(text.replace(original, new), encoding='utf-8')


def build(tag):
    """Build an isolated offline APK using the locked dependencies."""
    if not re.fullmatch(r'uat[0-9a-z]{1,16}', tag):
        raise ValueError('仅允许 uat 开头的独立包名后缀')
    package = f'{APP}.{tag}'
    cache = ROOT / 'build'
    cache.mkdir(exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix='uat-', dir=cache))
    print('Build directory', work, flush=True)
    for item in ('lib', 'assets', 'android'):
        shutil.copytree(ROOT / item, work / item, ignore=shutil.ignore_patterns(
            '.gradle', '.kotlin', '.cxx', 'build', 'local.properties', 'key.properties',
            '*.jks', '*.keystore', '*.iml', '.idea'))
    for name in ('pubspec.yaml', 'pubspec.lock', '.metadata'):
        shutil.copy2(ROOT / name, work / name)
    app = work / 'android/app'
    replace_once(app / 'build.gradle.kts', f'applicationId = "{APP}"',
                 f'applicationId = "{package}"')
    replace_once(app / 'src/main/AndroidManifest.xml', 'android:label="顺手记"',
                 'android:label="顺手记验收"')
    flutter = shutil.which('flutter') or 'flutter'
    subprocess.run([flutter, 'pub', 'get', '--offline', '--enforce-lockfile'],
                   cwd=work, check=True)
    subprocess.run([flutter, 'build', 'apk', '--release', '--no-pub'],
                   cwd=work, check=True)
    apk = work / 'build/app/outputs/flutter-apk/app-release.apk'
    print('Package', package)
    print('APK', apk)
    print('SHA256', hashlib.sha256(apk.read_bytes()).hexdigest())


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('tag', help='复用的验收包后缀，如 uat01（同一模拟器只保留一个）')
    options = parser.parse_args()
    try:
        build(options.tag)
    except ValueError as error:
        parser.error(str(error))
