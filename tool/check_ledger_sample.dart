// 本机只读验收。LEDGER_SAMPLE_CSV 指向解析工具生成的 UTF-8 明细表。
// 不打开 LedgerStore，不保存转换文件，不在失败信息中输出字段值或路径。
import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:shunshou_ledger/domain/backup.dart';
import 'package:shunshou_ledger/domain/filter.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/domain/overview_summary.dart';

void _check(bool condition) {
  if (!condition) throw StateError('核对失败');
}

typedef _Entry = ({
  DateTime date,
  bool income,
  int cents,
  String parent,
  String child,
  String note,
});

void main() {
  var stage = '打开 LEDGER_SAMPLE_CSV';
  try {
    Catalog.load(File('assets/categories.json').readAsStringSync());
    final source = File(Platform.environment['LEDGER_SAMPLE_CSV']!)
        .readAsBytesSync();
    final empty = Book.empty('验证');
    stage = '检查原始表头';
    try {
      Backup.preview(empty, source);
      stdout.writeln('原表可直接预览');
    } on FormatException {
      stdout.writeln('原表不能直接预览，以下仅验证内存映射后的七列');
    }
    stage = '读取多行字段并精确转换金额';
    final text = utf8.decode(source);
    final table = CsvToListConverter(
      shouldParseNumbers: false,
      allowInvalid: false,
      eol: text.contains('\r\n') ? '\r\n' : '\n',
    ).convert<String>(text);
    final header = table.first;
    _check(header.toSet().length == header.length);
    final projected = <List<String>>[
      ['收支', '交易日期', '一级分类', '二级分类', '金额', '备注', '流水ID'],
    ];
    final positive = [projected.first];
    final expected = <String, _Entry>{};
    final days = <DateTime, (int, int)>{};
    final months = <DateTime>{};
    final ids = <String>{};
    for (final row in table.skip(1)) {
      _check(row.length == header.length);
      String field(String key) => row[header.indexOf(key)];
      final id = field('交易ID');
      _check(id.isNotEmpty && ids.add(id) && field('币种') == 'CNY');
      final stamp = field('日期时间');
      _check(stamp.split(' ').first == field('日期'));
      final date = DateTime.parse(stamp);
      final part = field('金额').split('.');
      _check(RegExp(r'^\d+\.\d\d$').hasMatch(field('金额')));
      final cents = int.parse(part.first) * 100 + int.parse(part.last);
      final direction = field('收支类型');
      _check(direction == '收入' || direction == '支出');
      final income = direction == '收入';
      final parent = field('一级分类'), child = field('二级分类'), note = field('备注');
      final line = [direction, stamp, parent, child, field('金额'), note, id];
      projected.add(line);
      if (cents == 0) continue;
      positive.add(line);
      expected[id] = (
        date: date,
        income: income,
        cents: cents,
        parent: parent,
        child: child,
        note: note,
      );
      final d = DateTime(date.year, date.month, date.day);
      final (out, inc) = days[d] ?? (0, 0);
      days[d] = income ? (out, inc + cents) : (out + cents, inc);
      months.add(DateTime(date.year, date.month));
    }
    final zeros = projected.length - positive.length;
    stdout.writeln('原表 ${ids.length} 条，零金额 $zeros 条，正金额 ${expected.length} 条');
    stage = '含零金额的整批拒绝';
    if (zeros > 0) {
      var rejected = false;
      try {
        Backup.preview(
          empty,
          utf8.encode(const ListToCsvConverter().convert(projected)),
        );
      } on FormatException catch (e) {
        rejected = e.message.contains('金额超出范围');
      }
      _check(rejected && empty.rows.isEmpty);
      stdout.writeln('PASS 保留零金额时拒绝整批，原账本为空');
    }
    stage = '正金额流水预览';
    final bytes = utf8.encode(const ListToCsvConverter().convert(positive));
    final watch = Stopwatch()..start();
    final plan = Backup.preview(empty, bytes);
    watch.stop();
    _check(plan.added == expected.length && plan.duplicates == 0);
    stdout.writeln('PASS 映射后首次预览 ${watch.elapsedMilliseconds} ms');
    void verify(Book book) {
      _check(book.rows.length == expected.length);
      for (final tx in book.rows) {
        final reference = expected[tx.id]!;
        _check(
          tx.date == reference.date &&
              tx.income == reference.income &&
              tx.cents == reference.cents &&
              tx.note == reference.note &&
              book.parent(tx).name == reference.parent &&
              book.cat(tx.categoryId).name == reference.child,
        );
      }
    }

    stage = '逐笔字段核对';
    verify(plan.merged);
    verify(plan.replaced);
    final book = plan.merged;
    stdout.writeln('PASS 合并与覆盖逐笔核对编号、时间、方向、分、两级分类和备注');
    stage = '每日、每月和年累计';
    watch
      ..reset()
      ..start();
    final byDay = BillResult(const BillsQuery().apply(book));
    for (final entry in days.entries) {
      _check(byDay.totalsOn(entry.key) == entry.value);
    }
    for (final m in months) {
      final last = DateTime(m.year, m.month + 1, 0);
      final summary = OverviewSummary(book, last);
      var income = 0, expense = 0, annual = 0, count = 0;
      for (final item in expected.values) {
        if (item.date.year != m.year || item.date.month > m.month) continue;
        if (!item.income) annual += item.cents;
        if (item.date.month != m.month) continue;
        count++;
        if (item.income) {
          income += item.cents;
        } else {
          expense += item.cents;
        }
      }
      final details = BillResult(BillsQuery(range: summary.month).apply(book));
      _check(
        summary.monthIncome == income &&
            summary.monthExpense == expense &&
            summary.annualExpense == annual &&
            summary.monthCount == count &&
            details.expense == expense &&
            details.income == income &&
            details.rows.length == count,
      );
    }
    watch.stop();
    stdout.writeln(
      'PASS ${days.length} 个记账日，${months.length} 个有流水月份，全量核对 ${watch.elapsedMilliseconds} ms',
    );
    stage = '重复导入与双格式往返';
    for (final source in [
      bytes,
      Backup.encode(book, csv: false),
      Backup.encode(book, csv: true),
    ]) {
      final roundtrip = Backup.preview(book, source);
      _check(roundtrip.added == 0 && roundtrip.duplicates == expected.length);
      verify(roundtrip.replaced);
    }
    stdout.writeln('PASS 重复导入新增 0 条，CSV 和 JSON 往返字段一致');
  } catch (_) {
    stderr.writeln('FAIL $stage');
    exitCode = 1;
  }
}
