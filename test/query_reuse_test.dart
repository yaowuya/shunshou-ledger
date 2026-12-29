import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/presentation/bills/bills_page.dart';
import 'package:shunshou_ledger/domain/filter.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/domain/overview_summary.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );

  Tx row(String id, DateTime when, {String note = ''}) => Tx(
    id: id,
    categoryId: 'group0.1',
    income: false,
    cents: 123450,
    date: when,
    note: note,
  );

  test('同本复用只读时间排序，原始导出顺序不变，替换流水后独立计算', () {
    final a = row('a', DateTime(2026, 2, 2));
    final b = row('b', DateTime(2026, 2, 3));
    final book = Book.empty('排序').copyWith(rows: [a, b]);
    const q = BillsQuery();
    final rows = q.apply(book);
    expect(rows, [b, a]);
    expect(q.apply(book), same(rows));
    expect(() => rows.removeLast(), throwsUnsupportedError);
    expect(book.rows, [a, b]);
    expect(q.apply(book.copyWith(rows: [a])), [a]);
    expect(q.apply(book), [b, a]);
  });

  test('大类与子类索引只读，调序只影响新版本', () {
    final book = Book.empty('分类');
    final meals = book.children('group0');
    expect(book.children('group0'), same(meals));
    expect(book.groups(false), same(book.groups(false)));
    expect(() => meals.clear(), throwsUnsupportedError);
    expect(() => book.groups(true).clear(), throwsUnsupportedError);
    final reversed = book.copyWith(
      categories: book.categories.reversed.toList(),
    );
    expect(reversed.children('group0'), meals.reversed);
    expect(reversed.groups(true), book.groups(true).reversed);
    expect(book.children('invalid'), isEmpty);
  });

  test('同一组父分类原地更新、跨日或改变排序方式时不复用旧结果', () {
    final now = DateTime(2026, 1, 1);
    final book = Book.empty('筛选').copyWith(rows: [row('a', now)]);
    final groups = {'group0'};
    final cache = BillQueryCache();
    BillResult query(DateTime day, {bool amount = false}) => cache.resolve(
      book,
      BillsQuery(parents: groups, range: DateSpan(day, day)),
      search: '',
      amount: amount,
    );
    expect(query(now).rows, hasLength(1));
    expect(query(now), same(query(now)));
    groups.clear();
    expect(query(now).rows, isEmpty);
    groups.add('group0');
    expect(query(now, amount: true).amount, isTrue);
    expect(query(now).rows, hasLength(1));
    expect(query(DateTime(2026, 1, 2)).rows, isEmpty);
  });

  test('搜索保留原金额格式、备注、分类与设备日历边界', () {
    final first = row('a', DateTime.utc(2024, 2, 29, 23, 59), note: 'ABC123');
    final next = row('b', DateTime(2024, 3, 1));
    final book = Book.empty('检索').copyWith(rows: [first, next]);
    final q = BillsQuery(
      range: DateSpan(DateTime(2024, 2), DateTime(2024, 2, 29)),
    );
    for (final s in [
      '  aBc1 ',
      '三餐',
      '中餐',
      '1234.50',
      '¥1,234.5',
      ',',
      '.',
      '¥',
    ]) {
      expect(q.apply(book, search: s), [first], reason: s);
    }
    expect(q.apply(book, search: '1234,50'), isEmpty);
    expect(const BillsQuery().apply(book, amount: true).toSet(), {first, next});
  });

  test('跨时区导入的 UTC 容器按墙上时间排序，概览不截断第十二笔的日期', () {
    final base = Book.empty('跨时区');
    final first = DateTime(2026, 3, 8, 1, 45);
    final other = DateTime.utc(2026, 3, 8, 2, 30);
    final last = DateTime(2026, 3, 8, 3, 5);
    final book = base.copyWith(
      rows: [
        for (var i = 0; i < 11; i++) row('ahead$i', DateTime(2026, 3, 10, i)),
        row('earlier', first),
        row('gap', other),
        row('later', last),
        row('yesterday', DateTime(2026, 3, 7, 23)),
      ],
    );
    final summary = OverviewSummary(book, DateTime(2026, 3, 11));
    expect(summary.recent.rows.skip(11).map((t) => t.id), [
      'later',
      'gap',
      'earlier',
    ]);
    expect(summary.recent.totalsOn(first), (3 * 123450, 0));
    expect(
      const BillsQuery().apply(book, amount: true).skip(11).map((t) => t.id),
      ['later', 'gap', 'earlier', 'yesterday'],
    );
  });

  test('第十二笔当日不截断，月累计排除未来，收支、日合计与图例下钻一致', () {
    final today = DateTime(2026, 2, 1);
    final base = Book.empty('月结');
    final salary = base.leaves.firstWhere((c) => c.income);
    final book = base.copyWith(
      rows: [
        row('older', DateTime(2025, 12, 30)),
        for (var i = 0; i < 13; i++) row('$i', DateTime(2026, 1, 31, i)),
        row('today', DateTime(2026, 2, 1, 21)),
        row('future', DateTime(2026, 2, 2)),
        Tx(
          id: 'income',
          categoryId: salary.id,
          income: true,
          cents: 200,
          date: today,
        ),
      ],
    );
    final result = OverviewSummary(book, today);
    expect(result.recent.rows, hasLength(16));
    expect(result.monthCount, 2);
    expect(result.recordedDays, 1);
    expect(result.monthIncome, 200);
    expect(result.monthExpense, 123450);
    expect(result.annualExpense, 14 * 123450);
    expect(result.recent.totalsOn(today), (123450, 200));
    expect(result.recent.totalsOn(DateTime(2026, 1, 31)), (13 * 123450, 0));
    expect(book.usageCount('group0'), 16);
    expect(book.usageCount('group0.1'), 16);
    expect(book.usageCount(salary.id), 1);
    for (var i = 0; i < 4; i++) {
      final q = BillsQuery(
        income: false,
        parents: result.parentsFor(i),
        range: result.month,
      );
      expect(q.apply(book).total(false), result.buckets[i]);
    }
    expect(OverviewSummary(book, DateTime(2026, 2, 2)).monthCount, 3);
    expect(book.copyWith(rows: []).usageCount('group0.1'), 0);
  });

  Future<LedgerStore> open(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 740);
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    final store = LedgerStore.memory();
    await store.save(row('a', DateTime.now(), note: 'Lunch'));
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
    return store;
  }

  testWidgets('输入和计算只刷新金额及操作键，分类网格与选择仍可更新', (t) async {
    await open(t);
    await t.tap(find.text('记一笔'));
    await t.pumpAndSettle();
    final grid = t.widget<GridView>(find.byType(GridView));
    for (final k in ['1', '+', '2', '=']) {
      await t.tap(find.text(k).hitTestable().last);
      await t.pumpAndSettle();
      expect(t.widget<GridView>(find.byType(GridView)), same(grid), reason: k);
    }
    final amount = find.byKey(const ValueKey('entry-amount'));
    await t.enterText(amount, '30.20');
    await t.pumpAndSettle();
    expect(t.widget<GridView>(find.byType(GridView)), same(grid));
    expect(find.text('保存'), findsOneWidget);
    await t.tap(find.text('收入').hitTestable().first);
    await t.pumpAndSettle();
    expect(find.text('工资收入'), findsWidgets);
    expect(t.widget<TextField>(amount).controller!.text, '30.20');
  });

  testWidgets('明细收起筛选和换肤复用结果，修改搜索和账本后重新计算', (t) async {
    final store = await open(t);
    List<Tx> rows() => t.widget<BillList>(find.byType(BillList)).rows;
    Future<void> tap(String label) async {
      await t.tap(find.text(label).hitTestable().first);
      await t.pumpAndSettle();
    }

    final initial = rows();
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await t.pumpAndSettle();
    expect(rows(), same(initial));
    await tap('明细');
    await t.tap(find.byTooltip('筛选'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('选择范围'));
    await t.pumpAndSettle();
    await tap('本月');
    await t.enterText(find.byType(TextField), 'Lunch');
    await t.pumpAndSettle();
    final found = rows();
    expect(found.single.id, 'a');
    await t.tap(find.byTooltip('收起'));
    await t.pumpAndSettle();
    expect(rows(), same(found));
    t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await t.pumpAndSettle();
    expect(rows(), same(found));
    await store.save(row('b', DateTime.now(), note: 'Lunch'));
    await t.pumpAndSettle();
    expect(rows(), hasLength(2));
    expect(find.text('共 2 笔'), findsOneWidget);
    expect(find.text('支出 ¥2,469.00'), findsOneWidget);
    await t.tap(find.byTooltip('筛选'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Tea');
    await t.pumpAndSettle();
    expect(rows(), isEmpty);
  });
}
