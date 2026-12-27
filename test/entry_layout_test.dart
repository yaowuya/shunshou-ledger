import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/presentation/entry/entry_page.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/presentation/shared/ui.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  late LedgerStore store;
  Future<void> open(WidgetTester t, Size size, {LedgerStore? initial}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    store = initial ?? LedgerStore.memory();
    await t.pumpWidget(MaterialApp(home: EntryPage(store: store)));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String name) async {
    await t.tap(find.text(name).hitTestable().first);
    await t.pumpAndSettle();
  }

  final items = find.descendant(
    of: find.byType(GridView),
    matching: find.byType(Panel),
  );
  test('常用按不同账本的金额以外的使用次数排名，超过 12 项按日期破同分', () {
    final book = Book.empty('工作');
    final choices = book.leaves.where((c) => !c.income).take(15).toList();
    final txs = [
      for (final (i, c) in choices.indexed)
        Tx(
          id: 'x$i',
          categoryId: c.id,
          income: false,
          cents: 1500 - i,
          date: DateTime(2026, 1, i + 1),
        ),
      Tx(
        id: 'extra',
        categoryId: choices.first.id,
        income: false,
        cents: 1,
        date: DateTime(2025, 1),
      ),
      Tx(
        id: 'salary',
        categoryId: book.leaves.firstWhere((c) => c.income).id,
        income: true,
        cents: 1000,
        date: DateTime(2026, 2),
      ),
    ];
    expect(book.copyWith(rows: txs).commonExpenses.map((c) => c.id), [
      choices.first.id,
      ...choices.reversed.take(11).map((c) => c.id),
    ]);
    expect(Book.empty('另一账本').commonExpenses.first.name, '早餐');
  });
  testWidgets('进入记一笔按当地时段预选三餐，常用已满也能看到选中项，手选后不跳回', (t) async {
    final s = LedgerStore.memory();
    final used = s.book.leaves
        .where((c) => !c.income && c.parentId != 'group0')
        .take(12);
    for (final c in used) {
      await s.save(
        Tx(
          id: c.id,
          categoryId: c.id,
          income: false,
          cents: 100,
          date: DateTime(2025),
        ),
      );
    }
    final ranked = s.book.commonExpenses;
    final hour = DateTime.now().hour;
    final meal = hour < 11
        ? '早餐'
        : hour < 17
        ? '中餐'
        : '晚餐';
    await open(t, const Size(360, 616), initial: s);
    expect(find.text(meal), findsNWidgets(2));
    expect(items.hitTestable(), findsNWidgets(12));
    expect(
      find.descendant(of: items.first, matching: find.text(ranked.first.name)),
      findsOneWidget,
    );
    await tap(t, '2');
    await tap(t, '保存');
    expect(
      s.book.cat(s.book.rows.firstWhere((r) => r.cents == 200).categoryId).name,
      meal,
    );
    await t.tap(items.first);
    await t.pumpAndSettle();
    await tap(t, '昨天');
    await tap(t, '3');
    await tap(t, '保存');
    expect(
      s.book.rows.firstWhere((r) => r.cents == 300).categoryId,
      ranked.first.id,
    );
    await t.pump(const Duration(seconds: 2));
  });
  testWidgets('编辑或再记一笔沿用原分类，不受当前时段影响', (t) async {
    final s = LedgerStore.memory();
    final c = s.book.leaves.firstWhere((c) => c.name == '买菜');
    final tx = Tx(
      id: 'grocery',
      categoryId: c.id,
      income: false,
      cents: 580,
      date: DateTime(2025),
    );
    await s.save(tx);
    for (final editing in [true, false]) {
      await t.pumpWidget(
        MaterialApp(
          home: EntryPage(
            key: ValueKey(editing),
            store: s,
            edit: editing ? tx : null,
            repeat: editing ? null : tx,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('买菜'), findsNWidgets(2));
      await tap(t, '保存');
      await t.pump(const Duration(seconds: 2));
      expect(s.book.rows, hasLength(editing ? 1 : 2));
      expect(s.book.rows.every((x) => x.categoryId == c.id), isTrue);
    }
  });
  testWidgets('360 宽设备四列三排常用均可点，首次和连续录入不需要翻页', (t) async {
    await open(t, const Size(360, 616));
    expect(find.text('常用 · 12'), findsOneWidget);
    expect(items.hitTestable(), findsNWidgets(12));
    expect(t.getSize(items.first).height, greaterThanOrEqualTo(52));
    final last = t
        .widget<Text>(
          find.descendant(of: items.last, matching: find.byType(Text)),
        )
        .data;
    await t.tap(items.last);
    await t.pumpAndSettle();
    await tap(t, '1');
    await tap(t, '保存');
    expect(store.book.cat(store.book.rows.first.categoryId).name, last);
    expect(items.hitTestable(), findsNWidgets(12));
    expect(t.getSize(items.last).height, greaterThanOrEqualTo(48));
    expect(find.text('已记 1 笔'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(t.takeException(), isNull);
  });
  testWidgets('键盘在小屏不超过 170 高，分类空间优先且保留数字键位置', (t) async {
    await open(t, const Size(360, 616));
    final upper = t.getRect(
      find.ancestor(of: find.text('1'), matching: find.byType(Panel)).first,
    );
    final lower = t.getRect(
      find.ancestor(of: find.text('0'), matching: find.byType(Panel)).first,
    );
    expect(lower.bottom - upper.top, lessThanOrEqualTo(170));
    expect(t.getSize(find.byType(GridView)).height, greaterThanOrEqualTo(184));
    expect(upper.height, greaterThanOrEqualTo(36));
    expect(find.byIcon(Icons.backspace_outlined).hitTestable(), findsOneWidget);
  });
  testWidgets('备注默认隐藏，关闭不改已填备注，完成、编辑和清空正确', (t) async {
    await open(t, const Size(360, 616));
    final editor = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    expect(editor, findsNothing);
    await tap(t, '昨天');
    await tap(t, '3');
    await tap(t, '备注');
    t.view.viewInsets = const FakeViewPadding(bottom: 280);
    await t.pumpAndSettle();
    await t.enterText(editor, '  一份午餐  ');
    await tap(t, '完成');
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(editor, findsNothing);
    await tap(t, '已备注');
    expect(find.text('一份午餐'), findsOneWidget);
    await t.enterText(editor, '不要保存');
    await t.tap(find.byTooltip('关闭'));
    await t.pumpAndSettle();
    await tap(t, '保存');
    expect(store.book.rows.first.note, '一份午餐');
    final now = DateTime.now();
    expect(
      day(store.book.rows.first.date),
      DateTime(now.year, now.month, now.day - 1),
    );
    expect(find.text('已备注'), findsNothing);
    await tap(t, '¥3.00');
    await tap(t, '已备注');
    expect(find.text('一份午餐'), findsOneWidget);
    await tap(t, '清空备注');
    await tap(t, '保存');
    expect(store.book.rows.first.note, isEmpty);
    await t.pump(const Duration(seconds: 2));
    expect(t.takeException(), isNull);
  });
  testWidgets('常用随当前账本实际使用频次更新，不影响收入与完整分类', (t) async {
    final s = LedgerStore.memory();
    final c = s.book.leaves.firstWhere((e) => e.name == '演唱会');
    for (int i = 0; i < 2; i++) {
      await s.save(
        Tx(
          id: 'a$i',
          categoryId: c.id,
          income: false,
          cents: 100,
          date: DateTime.now(),
        ),
      );
    }
    await open(t, const Size(390, 820), initial: s);
    expect(items, findsNWidgets(12));
    expect(
      find.descendant(of: items.first, matching: find.text('演唱会')),
      findsOneWidget,
    );
    await tap(t, '收入');
    expect(find.text('常用 · 12'), findsNothing);
    expect(find.text('工资收入'), findsWidgets);
    await tap(t, '支出');
    await t.ensureVisible(find.text('生活开支 · 11'));
    await t.pumpAndSettle();
    await tap(t, '生活开支 · 11');
    expect(items, findsNWidgets(11));
    await t.ensureVisible(find.text('常用 · 12'));
    await t.pumpAndSettle();
    await tap(t, '常用 · 12');
    expect(items, findsNWidgets(12));
  });
  testWidgets('常用不足 12 个时不重复补齐，窄屏仍能操作', (t) async {
    final s = LedgerStore.memory();
    await s.create('少量分类');
    final c = s.book.leaves.first;
    await s.setCategories([s.book.cat(c.parentId!), c]);
    await open(t, const Size(320, 568), initial: s);
    expect(find.text('常用 · 1'), findsOneWidget);
    expect(items, findsOneWidget);
    expect(find.text('备注').hitTestable(), findsOneWidget);
    expect(find.text('前天').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
