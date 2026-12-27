import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/domain/report.dart';

void main() {
  late Book empty;
  setUpAll(() {
    Catalog.load(File('assets/categories.json').readAsStringSync());
    empty = Book.empty('统计');
  });

  Tx row(String id, String category, DateTime date, int cents) => Tx(
    id: id,
    categoryId: category,
    income: empty.cat(category).income,
    cents: cents,
    date: date,
  );

  test('本月、季度、本年均截至当天，历年覆盖未来流水，自定义保留选取粒度', () {
    final today = DateTime(2026, 5, 17, 12);
    final book = empty.copyWith(
      rows: [
        row('after', 'group0.0', DateTime(2026, 6), 100),
        row('before', 'group0.0', DateTime(2024, 12, 31), 200),
      ],
    );
    for (final (period, month) in [
      (ReportPeriod.month, 5),
      (ReportPeriod.quarter, 4),
      (ReportPeriod.year, 1),
    ]) {
      final span = period.rangeFor(book, today);
      expect(span.start, DateTime(2026, month));
      expect(span.end, day(today));
    }
    final all = ReportPeriod.all.rangeFor(book, today);
    expect(all.start, DateTime(2024, 12, 31));
    expect(all.end, DateTime(2026, 6));
    expect(ReportPeriod.all.rangeFor(empty, today).days, 1);
    final chosen = DateSpan(
      DateTime(2024, 2),
      DateTime(2024, 2, 29),
      byMonth: true,
    );
    expect(
      ReportPeriod.custom.rangeFor(book, today, custom: chosen),
      same(chosen),
    );
    expect(ReportPeriod.custom.rangeFor(book, today).days, 17);
  });

  test('逐月收支裁剪首尾并补齐空月，日均包括闰日，同额峰值取较晚月', () {
    final span = DateSpan(DateTime(2024, 1, 30), DateTime(2024, 3, 2));
    final book = empty.copyWith(
      rows: [
        row('before', 'group0.0', DateTime(2024, 1, 29, 23), 500),
        row('first', 'group0.0', span.start, 165),
        row('pay', 'group16.0', DateTime(2024, 1, 31), 1001),
        row('last', 'group0.0', DateTime.utc(2024, 3, 2, 23, 59), 165),
        row('after', 'group16.0', DateTime(2024, 3, 3), 600),
      ],
    );
    final report = AnalyticsReport(book, span);
    expect(report.scale, ReportScale.month);
    expect(report.bars, same(report.bars));
    expect(() => report.bars.clear(), throwsUnsupportedError);
    expect(
      report.bars.map((b) => (b.range.start, b.range.end, b.expense, b.income)),
      [
        (span.start, DateTime(2024, 1, 31), 165, 1001),
        (DateTime(2024, 2), DateTime(2024, 2, 29), 0, 0),
        (DateTime(2024, 3), span.end, 165, 0),
      ],
    );
    expect(report.peak.range.start, DateTime(2024, 3));
    expect(report.peak.range.end, span.end);
    expect(
      (report.income, report.expense, report.net, report.daily),
      (1001, 330, 671, 10),
    );
  });

  test('高频按笔数、金额和分类编号取前三，大额同分按时间倒序，性质只计支出', () {
    final today = DateTime(2026, 5, 2);
    final book = empty.copyWith(
      rows: [
        row('older', 'group7.0', DateTime(2026, 5), 300),
        row('newer', 'group3.0', today, 300),
        row('a', 'group0.0', today, 100),
        row('b', 'group0.0', today, 101),
        row('third', 'group1.0', today, 150),
        row('pay', 'group16.0', today, 900),
      ],
    );
    final report = AnalyticsReport(book, monthToDate(today));
    expect(report.scale, ReportScale.day);
    expect(report.frequent.map((g) => g.category.id), [
      'group0.0',
      'group3.0',
      'group7.0',
    ]);
    expect(report.frequent.first.average, 101);
    expect(report.largest.map((t) => t.id), ['newer', 'older', 'third']);
    expect(report.meals, 201);
    expect(report.byNature, {
      SpendingNature.fixed: 351,
      SpendingNature.special: 300,
      SpendingNature.flexible: 300,
    });
  });

  test('跨十二个月后按年汇总，年度收入记录倒序并跳过无收入年份', () {
    final span = DateSpan(DateTime(2024, 12, 31), DateTime(2026, 1, 2));
    final book = empty.copyWith(
      rows: [
        row('old', 'group16.0', span.start, 200),
        row('expense', 'group0.0', DateTime(2025), 300),
        row('new', 'group16.0', span.end, 400),
      ],
    );
    final report = AnalyticsReport(book, span);
    expect(report.scale, ReportScale.year);
    expect(report.incomeCount, 2);
    expect(report.savingsPerHundred, 5000);
    expect(AnalyticsReport(empty, span).savingsPerHundred, isNull);
    expect(report.incomeHistory.map((b) => b.income), [400, 200]);
    expect(report.incomeHistory.first.range.end, span.end);
    expect(report.incomeHistory.last.range.start, span.start);
  });
}
