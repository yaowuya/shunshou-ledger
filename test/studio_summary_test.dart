import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/domain/overview_summary.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  Tx expense(int day, int cents) => Tx(
    id: 'tx$day',
    categoryId: 'group0.0',
    income: false,
    cents: cents,
    date: DateTime(2026, 1, day, 13),
  );

  test('近七天跨过年末，补齐无流水的日期，包含今天，剔除明天和上周同日', () {
    final data = Book.empty('年度').copyWith(
      rows: [
        expense(-5, 1),
        expense(-4, 730),
        expense(0, 1200),
        expense(2, 175),
        expense(3, 5),
      ],
    );
    final summary = OverviewSummary(data, DateTime(2026, 1, 2));
    expect(
      summary.week.map((e) => e.date),
      List.generate(7, (i) => DateTime(2025, 12, 27 + i)),
    );
    expect(summary.week.map((e) => e.bills.expense), [
      730,
      0,
      0,
      0,
      1200,
      0,
      175,
    ]);
    expect(summary.monthExpense, 175);
  });

  test('蓝调海岸日均余额按分舍去余数，闰月含今天，未设预算和超支均不推算', () {
    final initial = Book.empty('预算');
    final last = DateTime(2024, 2, 29);
    expect(OverviewSummary(initial, last).dailyAvailable, isNull);
    final funded = initial.copyWith(budget: 10001);
    expect(OverviewSummary(funded, last).dailyAvailable, 10001);
    final before = OverviewSummary(funded, DateTime(2024, 2, 27));
    expect(before.daysRemaining, 3);
    expect(before.dailyAvailable, 3333);
    for (final spent in [10001, 10002]) {
      final data = funded.copyWith(rows: [expense(2, spent)]);
      expect(
        OverviewSummary(data, DateTime(2026, 1, 2)).dailyAvailable,
        spent == 10001 ? 0 : null,
      );
    }
  });
}
