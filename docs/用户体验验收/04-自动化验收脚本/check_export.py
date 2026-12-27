"""Read back a named Android export of the four synthetic walkthrough transactions."""
import argparse
import csv
from datetime import datetime
from hashlib import sha256
import io
import json
from pathlib import Path
import re
import subprocess

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--serial', required=True)
p.add_argument('--adb', default='adb')
p.add_argument('--out', type=Path, required=True)
p.add_argument('name', help='从刚生成的验收快照面板抄录完整文件名')
args = p.parse_args()
if not re.fullmatch(r'127\.0\.0\.1:\d+|emulator-\d+', args.serial):
    p.error('只支持本地模拟器')
if not re.fullmatch(r'顺手记_家庭账本_全部_\d{4}-\d{2}-\d{2}_\d{6}\.(json|csv)', args.name):
    p.error('需要本轮四笔验收账的完整文件名')
path = '/sdcard/Download/Shunshou/' + args.name
# Read just the supplied name in binary mode. Do not list or copy other files.
data = subprocess.check_output([args.adb, '-s', args.serial, 'exec-out', 'cat', path], timeout=30)
expected = [('买菜', 1000, False), ('早餐', 800, False), ('工资收入', 20000, True), ('超市购物', 1000, False)]
if path.endswith('.json'):
    obj = json.loads(data)
    book = obj['book']
    if obj['version'] != 1 or book['name'] != '家庭账本' or book['budget'] != 10000:
        raise ValueError('不是版本 1 或预算与 100 元不符')
    names = {c['id']: c['name'] for c in book['categories'] if c.get('parentId')}
    if len(names) != 144:
        raise ValueError('子类数量与预置库不符')
    rows = [(names[r['categoryId']], r['cents'], r['income']) for r in book['rows']]
else:
    from decimal import Decimal
    if not data.startswith(b'\xef\xbb\xbf'):
        raise ValueError('CSV 缺少 UTF-8 BOM')
    reader = csv.DictReader(io.StringIO(data.decode('utf-8-sig')))
    if reader.fieldnames != ['交易类型', '日期', '分类', '子分类', '金额', '备注', '流水编号']:
        raise ValueError('CSV 列名或列顺序与约定不符')
    rows = [(r['子分类'], Decimal(r['金额']) * 100, {'收入': True, '支出': False}[r['交易类型']]) for r in reader]
if sorted(rows) != sorted(expected):
    raise ValueError('下载副本的收支金额、笔数或分类与四笔验收数据不符')
line = f'{datetime.now().astimezone().isoformat(timespec="seconds")} PASS {args.name} {len(data)} bytes SHA256 {sha256(data).hexdigest()} 4 笔 支出 28.00 收入 200.00'
print(line)
with (args.out / 'exports.txt').open('a', encoding='utf-8') as f:
    print(line, file=f)
