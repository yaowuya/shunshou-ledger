"""Read only the two MuMuQA fixtures explicitly exported by the app."""
import argparse
import csv
import datetime
import io
import json
import re
import subprocess
from hashlib import sha256
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('--adb', default='adb')
parser.add_argument('--serial', required=True)
args = parser.parse_args()
if not re.fullmatch(r'127\.0\.0\.1:\d+', args.serial):
    parser.error('Select the local MuMu ADB address explicitly')


def device(command):
    return subprocess.check_output([args.adb, '-s', args.serial, 'exec-out', command], timeout=15)


def record(*parts):
    text = ' '.join(map(str, parts))
    with Path('docs/verification/logs/mumu-file-roundtrip.log').open('a', encoding='utf8') as out:
        print(text, file=out)
    print(text, flush=True)


record(datetime.datetime.now().astimezone().isoformat(), 'CHECK Downloads/Shunshou/')
folder = '/sdcard/Download/Shunshou'
names = device('ls -1 ' + folder).decode('utf8').splitlines()
for fmt in ('csv', 'json'):
    fixtures = [n for n in names if re.fullmatch(r'顺手记_MuMuQA_全部_[0-9_-]+\.' + fmt, n)]
    if not fixtures:
        raise SystemExit('No exported MuMuQA ' + fmt)
    name = max(fixtures)
    data = device('cat ' + folder + '/' + name)
    record('FILE', name, len(data), 'bytes', 'SHA-256', sha256(data).hexdigest())
    if fmt == 'csv':
        rows = list(csv.DictReader(io.StringIO(data.decode('utf-8-sig'))))
        assert len(rows) == 2
        assert {(row['交易类型'], row['子分类'], row['金额']) for row in rows} == {
            ('支出', '早餐', '20.00'), ('收入', '工资收入', '200.00')}
        record('PASS CSV: 2 rows, expense 20.00, income 200.00')
    else:
        book = json.loads(data)['book']
        assert book['budget'] == 600000 and book['name'] == 'MuMuQA'
        assert len(book['rows']) == 2
        assert {(r['income'], r['cents']) for r in book['rows']} == {(False, 2000), (True, 20000)}
        assert sum(c.get('parentId') is not None for c in book['categories']) == 144
        record('PASS JSON: 2 rows, expense 2000 cents, income 20000 cents, budget 600000 cents and 144 categories')
