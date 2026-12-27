"""Run Flutter tests, bind their exact events to the case tables and report gaps."""
import argparse
from collections import Counter, defaultdict
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
UAT = HERE.parent
ROOT = UAT.parents[1]
CASES = UAT / '02-用户验收用例'
RUNS = UAT / '05-验收执行记录'
STATES = ('通过', '失败', '未验证')


def cases():
    rows = {}
    for doc in sorted(CASES.glob('*.md')):
        for number, line in enumerate(doc.read_text(encoding='utf-8').splitlines(), 1):
            if not line.startswith('|'):
                continue
            cells = [c.strip() for c in line.strip('|').split('|')]
            if cells[0] == '编号' or cells[0].startswith('-'):
                continue
            key = cells[0]
            if (len(cells) != 6 or not all(cells) or key in rows or
                    not re.fullmatch(doc.name[0] + r'\d{2,}', key)):
                raise ValueError(f'用例编号或列异常 {doc.name} L{number} {key}')
            rows[key] = (doc.name, *cells[1:])
    if not set('ABCDEFG') <= {k[0] for k in rows}:
        raise ValueError('用例文件缺失')
    return rows


def fingerprint():
    files = [ROOT / 'pubspec.yaml', ROOT / 'pubspec.lock',
             *ROOT.glob('lib/**/*.dart'), *ROOT.glob('test/**/*.dart'),
             *ROOT.glob('assets/**/*'), *HERE.glob('*.dart')]
    result = hashlib.sha256()
    for path in sorted(files):
        if path.is_file():
            result.update(path.relative_to(ROOT).as_posix().encode() + b'\0')
            result.update(hashlib.sha256(path.read_bytes()).digest())
    return result.hexdigest()


def run(out):
    env = os.environ.copy()
    for var in ('NO_PROXY', 'no_proxy'):
        env[var] = env.get(var, '') + ',localhost,127.0.0.1,::1'
    tests = sorted(HERE.glob('*_test.dart'))
    if not tests:
        raise ValueError('未发现验收脚本')
    command = [shutil.which('flutter') or 'flutter', 'test', '--no-pub', '--machine',
               '--concurrency=3', 'test', *(p.relative_to(ROOT).as_posix() for p in tests)]
    digest = fingerprint()
    started = datetime.now().astimezone().isoformat(timespec='seconds')
    suites, active, records, messages = {}, {}, [], defaultdict(list)
    finished = False
    success = False
    process = subprocess.Popen(command, cwd=ROOT, env=env, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, text=True, encoding='utf-8', errors='replace')
    for line in process.stdout:
        try:
            event = json.loads(line)
        except ValueError:
            print(line.strip())
            continue
        if not isinstance(event, dict):
            continue
        kind = event.get('type')
        if kind == 'suite':
            suite = event['suite']
            suites[suite['id']] = Path(suite['path']).name
        elif kind == 'testStart':
            item = event['test']
            active[item['id']] = item
        elif kind in ('error', 'print'):
            msg = str(event.get('error') or event.get('message') or '')
            messages[event.get('testID')].append(msg)
        elif kind == 'testDone':
            tid = event['testID']
            test = active.pop(tid)
            ok = event['result'] == 'success'
            if event.get('hidden') and ok:
                continue
            state = '未验证' if event.get('skipped') else '通过' if ok else '失败'
            record = dict(file=suites[test['suiteID']], name=test['name'], line=test.get('line'), state=state)
            if state != '通过' or record['file'] == 'experience_test.dart':
                diagnostic = '\n'.join(messages[tid]).strip()
                for prefix in (str(ROOT), ROOT.as_posix(), str(Path.home()), Path.home().as_posix()):
                    diagnostic = diagnostic.replace(prefix, '.')
                record['message'] = diagnostic
                print(record['file'], record['name'], state, diagnostic[:900])
            records.append(record)
        elif kind == 'done':
            finished = True
            success = event['success']
    code = process.wait()
    result = dict(started=started, finished=finished, success=success,
                  exitCode=code, fingerprint=digest, command=['flutter', *command[1:]],
                  tests=sorted(records, key=lambda r: (r['file'], r['line'] or 0, r['name'])))
    (out / 'flutter.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    return result


def observations(out, rows):
    seen = {}
    notes = out / '现场判定.md'
    if not notes.exists():
        return seen
    for line in notes.read_text(encoding='utf-8').splitlines():
        if not line.startswith('|') or '编号' in line[:8] or line[1:].strip().startswith('-'):
            continue
        ids, state, proof, note = [c.strip() for c in line.strip('|').split('|')]
        if not note or state not in STATES:
            raise ValueError(line)
        links = []
        for path in proof.split():
            target = (UAT / '07-截图与验证证据' / path).resolve()
            if not target.is_relative_to(UAT) or not target.is_file():
                raise ValueError(f'现场证据缺失 {path}')
            links.append(f'[{target.stem}](../../07-截图与验证证据/{path})')
        if state != '未验证' and not links:
            raise ValueError(line)
        for key in ids.split():
            if key not in rows or key in seen:
                raise ValueError(f'现场判定编号无效或重复 {key}')
            seen[key] = state, ' '.join(links) + ' ' + note
    return seen


def report(out, rows, result):
    if result['fingerprint'] != fingerprint():
        raise ValueError('应用、测试或资源已变化，请另开一轮验收')
    records = result['tests']
    manual = observations(out, rows)
    issues, used, totals, lines = [], set(), defaultdict(Counter), []
    lookup = []
    for key, (source, task, given, steps, expected, binding) in rows.items():
        detail, states = [], []
        if binding != '手动':
            for token in binding.split(' & '):
                name, sep, part = token.partition('#')
                found = [n for n, r in enumerate(records, 1) if r['file'] == name and sep and part and part in r['name']]
                if len(found) != 1:
                    issues.append(f'{key} 绑定匹配 {len(found)} 条 {token}')
                    states.append('未验证')
                    detail.append('绑定需复核')
                    continue
                n = found[0]
                used.add(n)
                states.append(records[n-1]['state'])
                detail.append(f'[T{n:03}](测试索引.md#t{n:03})')
        if key in manual:
            state, proof = manual[key]
            states.append(state)
            detail.append(proof)
        state = ('失败' if '失败' in states else '未验证' if not states or '未验证' in states else '通过')
        if not detail:
            detail.append('缺少本轮完整操作或观察证据，按用例前置条件复验')
        totals[source][state] += 1
        evidence = ' · '.join(detail)
        lines.append(f'| {key} | {task} | {state} | {evidence} |')
        lookup.append([key, source[:-3], state, task, given, steps, expected, binding, evidence])
    counts = sum(totals.values(), Counter())
    headline = '　'.join(f'{s} {counts[s]}' for s in STATES)
    status = Counter(r['state'] for r in records)
    tests = '　'.join(f'{s} {status[s]}' for s in STATES)
    summary = [f'# 用例判定 · {out.name}', '', f'共 {len(rows)} 项　{headline}', '',
               f'Flutter 测试共 {len(records)} 条　{tests}。一条测试可覆盖多个观察点，同一用例只计一次。', '',
               '[测试索引](测试索引.md) · [运行数据](flutter.json)', '',
               '| 用例库 | 项数 | 通过 | 失败 | 未验证 |', '|---|---:|---:|---:|---:|']
    for source, c in totals.items():
        summary.append(f'| [{source[:-3]}](../../02-用户验收用例/{source}) | {sum(c.values())} | {c["通过"]} | {c["失败"]} | {c["未验证"]} |')
    if not result['finished'] or not records:
        issues.append('运行器未正常结束或没有收集到测试，不能签收')
    if not result['success'] or result['exitCode'] != 0:
        issues.append(f'Flutter 未全通过，退出码 {result["exitCode"]}，见测试索引')
    if issues:
        summary.extend(['', '## 执行异常', '', *('- ' + e for e in issues)])
    summary.extend(['', '## 逐项结论', '', '| 编号 | 用户任务 | 结果 | 本轮证据或缺口 |', '|---|---|---|---|', *lines])
    (out / '逐项结果.md').write_text('\n'.join(summary) + '\n', encoding='utf-8')
    index = ['# 测试索引', '', '编号只在本轮内有效。失败的原始输出见 flutter.json 内的 message。', '']
    for n, r in enumerate(records, 1):
        path = ('../../04-自动化验收脚本/' if (HERE / r['file']).exists() else '../../../../test/') + r['file']
        index += [f'### T{n:03}', '', f'{r["state"]} · [{r["file"]}]({path}) · {r["name"]}' + (' （补充检查）' if n not in used else ''), '']
    (out / '测试索引.md').write_text('\n'.join(index), encoding='utf-8')
    template = (HERE / 'index.template.html').read_text(encoding='utf-8')
    data = dict(date=result['started'][:10], summary=summary[2], rows=lookup,
                tests={f'T{i:03}': f"{r['file']} · {r['name']} · {r['state']}"
                       for i, r in enumerate(records, 1)})
    payload = json.dumps(data, ensure_ascii=False).replace('<', r'\u003c')
    (out / '验收索引.html').write_text(template.replace('__UAT_DATA__', payload), encoding='utf-8')
    print('Flutter', len(records), tests, '\n用例', len(rows), headline, '\n', out)
    for issue in issues:
        print(issue, file=sys.stderr)
    if issues or counts['失败'] or status['失败']:
        return 1
    return 2 if counts['未验证'] or status['未验证'] else 0


def main():
    p = argparse.ArgumentParser(description=__doc__)
    group = p.add_mutually_exclusive_group()
    group.add_argument('--run', default=None, help='新建一轮，默认使用本地时间')
    group.add_argument('--report', help='在已有记录中补录现场判定后重新汇总')
    opt = p.parse_args()
    name = opt.report or opt.run or datetime.now().strftime('%Y%m%d-%H%M%S')
    if not re.fullmatch('[0-9A-Za-z_-]+', name):
        p.error('轮次名仅支持英文、数字、下划线和连字符')
    out = RUNS / name
    if opt.report:
        result = json.loads((out / 'flutter.json').read_text(encoding='utf-8'))
    else:
        cases()  # 在长时间执行测试前先校验目录，结束后读入本轮新增的现场条目。
        out.mkdir(parents=True, exist_ok=False)
        result = run(out)
    return report(out, cases(), result)


if __name__ == '__main__':
    sys.exit(main())
