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

  test('排除大额支出仅剔除达到阈值支出且保留收入和原始提示计数', () {
    final today = DateTime(2026, 12, 27);
    final book = empty.copyWith(
      rows: [
        row('rent', 'group4.1', DateTime(2026, 12, 1), 100000),
        row('almost', 'group0.1', DateTime(2026, 12, 2), 99999),
        row('pay', 'group16.0', DateTime(2026, 12, 3), 820000),
      ],
    );
    final full = AnalyticsReport(book, monthToDate(today));
    expect(full.hasLargeExpense, isTrue);
    expect(full.excludedExpenseCount, 0);
    expect(full.expense, 199999);

    final daily = AnalyticsReport(
      book,
      monthToDate(today),
      maxExpenseCents: largeExpenseThresholdCents,
    );
    expect(daily.hasLargeExpense, isTrue);
    expect(daily.excludedExpenseCount, 1);
    expect(daily.expense, 99999);
    expect(daily.income, 820000);
    expect(daily.rows.map((r) => r.id), unorderedEquals(['almost', 'pay']));
  });

  test('预算消耗节奏计算累计、预测与剩余日均，非整月或未设预算时为空', () {
    final today = DateTime(2026, 12, 10);
    final book = empty.copyWith(
      budget: 310000,
      rows: [
        row('d1', 'group4.1', DateTime(2026, 12, 1), 50000),
        row('d5', 'group0.1', DateTime(2026, 12, 5), 25000),
        row('d10', 'group0.2', DateTime(2026, 12, 10), 25000),
        row('pay', 'group16.0', DateTime(2026, 12, 3), 800000),
      ],
    );
    final pace = AnalyticsReport(book, monthToDate(today)).budgetPace!;
    expect(pace.budget, 310000);
    expect(pace.spent, 100000);
    expect(pace.remaining, 210000);
    expect(pace.elapsedDays, 10);
    expect(pace.monthDays, 31);
    expect(pace.remainingDays, 22); // 10..31 含首尾
    expect(pace.projected, 310000);
    expect(pace.dailyAvailable, 210000 ~/ 22);
    expect(pace.points, hasLength(10));
    expect(pace.points[0].cumCents, 50000);
    expect(pace.points[4].cumCents, 75000);
    expect(pace.points[9].cumCents, 100000);

    expect(AnalyticsReport(empty, monthToDate(today)).budgetPace, isNull);
    expect(
      AnalyticsReport(
        book,
        DateSpan(DateTime(2026, 11, 1), DateTime(2026, 12, 10)),
      ).budgetPace,
      isNull,
    );
    expect(
      AnalyticsReport(
        book,
        DateSpan(DateTime(2026, 12, 2), DateTime(2026, 12, 10)),
      ).budgetPace,
      isNull,
    );
  });

  test('日历热力图按月份切分并在范围外标记 false，分位等级严格单调', () {
    final span = DateSpan(DateTime(2026, 11, 29), DateTime(2026, 12, 5));
    final book = empty.copyWith(
      rows: [
        row('nov', 'group4.1', DateTime(2026, 11, 29), 50000),
        row('d1', 'group0.0', DateTime(2026, 12, 1), 1000),
        row('d2', 'group0.1', DateTime(2026, 12, 2), 3000),
        row('d3', 'group0.2', DateTime(2026, 12, 3), 9000),
        row('d4', 'group3.0', DateTime(2026, 12, 4), 25000),
      ],
    );
    final report = AnalyticsReport(book, span);
    expect(report.heatmapMonths, [(2026, 11), (2026, 12)]);
    final nov = report.heatmapFor(2026, 11);
    expect(nov, hasLength(30));
    expect(nov[27].inRange, isFalse);
    expect(nov[28].cents, 50000);
    expect(nov[28].level, inInclusiveRange(1, 6));
    final dec = report.heatmapFor(2026, 12);
    expect(dec, hasLength(31));
    expect(dec[0].level, greaterThanOrEqualTo(1));
    expect(dec[3].level, greaterThanOrEqualTo(dec[0].level));
    expect(dec[4].cents, 0);
    expect(dec[4].level, 0);
    expect(dec[5].inRange, isFalse);
  });

  test('星期分布按实际出现天数计算日均，短范围无某星期不除零', () {
    // 2026-12-01 是周二，2026-12-08 也是周二（周二出现 2 次，其余 1 次）
    final span = DateSpan(DateTime(2026, 12, 1), DateTime(2026, 12, 8));
    final book = empty.copyWith(
      rows: [
        row('tue1', 'group0.0', DateTime(2026, 12, 1), 1000),
        row('tue2', 'group0.1', DateTime(2026, 12, 8), 3000),
        row('sat', 'group0.2', DateTime(2026, 12, 5), 6000),
      ],
    );
    final report = AnalyticsReport(book, span);
    expect(report.weekdays, hasLength(7));
    final tue = report.weekdays[DateTime.tuesday - 1];
    expect((tue.days, tue.cents, tue.count, tue.average), (2, 4000, 2, 2000));
    final mon = report.weekdays[DateTime.monday - 1];
    expect((mon.days, mon.cents, mon.average), (1, 0, 0));
    final sat = report.weekdays[DateTime.saturday - 1];
    expect((sat.days, sat.cents, sat.average), (1, 6000, 6000));
    // 工作日共 6 天 (Tue..Fri + Mon + Tue) 合计 4000 -> 667；周末共 2 天合计 6000 -> 3000
    expect(report.weekdayAverage, 667);
    expect(report.weekendAverage, 3000);

    final oneDay = AnalyticsReport(
      book,
      DateSpan(DateTime(2026, 12, 1), DateTime(2026, 12, 1)),
    );
    expect(oneDay.weekendAverage, 0);
  });

  test('金额分档与二八集中度采用精确分整数，超大金额不溢出', () {
    final today = DateTime(2026, 12, 10);
    final book = empty.copyWith(
      rows: [
        row('a', 'group0.0', today, 1999),
        row('b', 'group0.1', today, 2000),
        row('c', 'group0.2', today, 5000),
        row('d', 'group3.0', today, 20000),
        row('e', 'group4.1', today, 100000),
        row('pay', 'group16.0', today, 500000),
      ],
    );
    final report = AnalyticsReport(book, monthToDate(today));
    expect(report.amountBuckets.map((b) => b.count), [1, 1, 1, 1, 1]);
    expect(report.amountBuckets.map((b) => b.cents), [
      1999,
      2000,
      5000,
      20000,
      100000,
    ]);
    // 总支出 128999，80% = 103199.2；房租 100000 未达 80%，加超市购物 20000 = 120000 跨过 80%。
    expect(report.paretoCount, 2);
    expect(report.pareto.map((p) => p.group.category.id), [
      'group4.1',
      'group3.0',
      'group0.2',
      'group0.1',
      'group0.0',
    ]);
    expect(report.pareto[0].reachesEighty, isFalse);
    expect(report.pareto[1].crossedEighty, isTrue);

    final huge = empty.copyWith(
      rows: [
        row('h1', 'group0.0', today, maxCents),
        row('h2', 'group0.1', today, maxCents),
      ],
    );
    final hugeReport = AnalyticsReport(huge, monthToDate(today));
    expect(hugeReport.paretoCount, 2);
    expect(hugeReport.pareto.last.crossedEighty, isTrue);
  });
}
