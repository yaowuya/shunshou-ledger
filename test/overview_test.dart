import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/ledger.dart';
import 'package:shunshou_ledger/overview.dart';
import 'package:shunshou_ledger/store.dart';
import 'package:shunshou_ledger/filter.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  testWidgets('未收到恢复通知时也按前台当前日期重新核对月度汇总', (t) async {
    final s = LedgerStore.memory();
    final now = DateTime.now();
    await s.save(
      Tx(
        id: 'today',
        categoryId: 'group0.0',
        income: false,
        cents: 800,
        date: now,
      ),
    );
    final previous = DateTime(now.year, now.month, 0);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Overview(
            store: s,
            lastRefresh: previous,
            onBills: (_) {},
            onAnalytics: (_, _) {},
            onSettings: () {},
            onBudget: () {},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('1 笔 ›'), findsOneWidget);
    expect(find.text('${now.month}月累计支出 · 已认真记录 1 天'), findsOneWidget);
  });

  testWidgets('超过 12 条时仍然显示完整日合计，图例与支出明细一致', (t) async {
    final s = LedgerStore.memory();
    await s.create('测试');
    final now = DateTime.now();
    final c = s.book.leaves.firstWhere((e) => e.name == '零食');
    for (int i = 0; i < 14; i++) {
      await s.save(
        Tx(
          id: 'test-$i',
          categoryId: c.id,
          income: false,
          cents: 1000,
          date: DateTime(now.year, now.month, now.day, 0, i),
        ),
      );
    }
    BillsQuery? filter;
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 800);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Overview(
            store: s,
            onBills: (value) => filter = value,
            onAnalytics: (_, _) {},
            onSettings: () {},
            onBudget: () {},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('¥140.00'), findsNWidgets(3));
    await t.tap(find.text('生活开支'));
    await t.pumpAndSettle();
    expect(filter!.apply(s.book).total(false), 14000);
    expect(t.takeException(), isNull);
  });
}
