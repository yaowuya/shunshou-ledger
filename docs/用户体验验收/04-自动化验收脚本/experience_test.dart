import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/presentation/shared/ui.dart';

import 'bill_checks.dart';
import 'navigation.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  late LedgerStore store;

  Future<void> launch(
    WidgetTester t, {
    Size size = const Size(390, 844),
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    store = LedgerStore.memory();
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final found = find.text(label).hitTestable();
    expect(found, findsWidgets, reason: '应可点击「$label」');
    await t.tap(found.first);
    await t.pumpAndSettle();
  }

  Future<void> steps(WidgetTester t, List<String> labels) async {
    for (final label in labels) {
      await tap(t, label);
    }
  }

  Future<void> back(WidgetTester t) async {
    expect(await systemBack(), isTrue);
    await t.pumpAndSettle();
  }

  Future<void> verifyTotals(
    WidgetTester t,
    int count,
    int expense,
    int net,
  ) async {
    expect(find.text('$count 笔 ›'), findsOneWidget);
    expect(find.text('剩余 ¥${100 - expense}.00'), findsOneWidget);
    expect(find.text('¥$expense.00'), findsWidgets);
    await tap(t, '$count 笔 ›');
    expectBillSummary('共 $count 笔 · 支出 ¥$expense.00 · 收入 +¥200.00');
    await back(t);
    await steps(t, ['统计', '本月', '收支结余']);
    expect(find.text('+¥$net.00'), findsWidgets);
    expect(find.text('¥$expense.00'), findsWidgets);
    await tap(t, '概览');
  }

  testWidgets('联查中餐的新增修改复制取消删除与确认删除', (t) async {
    await launch(t);
    await tap(t, '设置月度预算');
    await t.enterText(find.byType(TextField), '100');
    await steps(t, ['保存预算', '记一笔', '中餐', '1', '8', '备注']);
    await t.enterText(find.byKey(const ValueKey('entry-note')), 'Lunch');
    await steps(t, ['完成', '保存', '收入', '2', '0', '0', '保存', '返回']);
    final original = store.book.rows.singleWhere((tx) => tx.note == 'Lunch');
    expect(store.book.cat(original.categoryId).name, '中餐');
    await verifyTotals(t, 2, 18, 182);
    await steps(t, ['明细', '中餐', '编辑这笔', '1', '5', '保存', '返回']);
    expect(
      store.book.rows.singleWhere((tx) => tx.id == original.id).cents,
      1500,
    );
    expect(find.text('Lunch'), findsOneWidget);
    await back(t);
    await tap(t, '概览');
    await verifyTotals(t, 2, 15, 185);
    await steps(t, ['明细', '中餐', '再记一笔', '保存', '返回']);
    expect(
      store.book.rows
          .where((tx) => tx.note == 'Lunch')
          .map((tx) => tx.id)
          .toSet(),
      hasLength(2),
    );
    await back(t);
    await tap(t, '概览');
    await verifyTotals(t, 3, 30, 170);
    await steps(t, ['明细', '中餐', '删除账单', '取消']);
    expect(store.book.rows.length, 3);
    expect(store.book.rows.total(false), 3000);
    await steps(t, ['删除账单', '确认删除', '概览']);
    await verifyTotals(t, 2, 15, 185);
  });

  for (final size in [
    const Size(320, 568),
    const Size(360, 640),
    const Size(390, 844),
  ]) {
    testWidgets('首屏五次点击记录中餐 ${size.width.toInt()}', (t) async {
      await launch(t, size: size);
      expect(find.text('记一笔').hitTestable(), findsOneWidget);
      await steps(t, ['记一笔', '中餐', '1', '8', '保存']);
      expect(find.text('已记 1 笔').hitTestable(), findsOneWidget);
      expect(store.book.rows.single.cents, 1800);
      expect(store.book.cat(store.book.rows.single.categoryId).name, '中餐');
      await t.pump(const Duration(seconds: 2));
    });
  }

  testWidgets('统计触控区域和误触间隔', (t) async {
    await launch(t, size: const Size(360, 640));
    Rect ink(Finder child) => t.getRect(
      find.ancestor(of: child, matching: find.byType(InkWell)).first,
    );
    final entry = ink(find.text('记一笔'));
    await steps(t, ['记一笔', '1']);
    final digit = ink(find.text('1', findRichText: false).last);
    final plus = ink(find.text('+'));
    final minus = ink(find.text('−'));
    final save = ink(find.text('保存'));
    final note = ink(find.text('备注'));
    final meal = ink(
      find.descendant(of: find.byType(GridView), matching: find.text('中餐')),
    );
    for (final e in {
      '记一笔': entry,
      '1': digit,
      '+': plus,
      '−': minus,
      '保存': save,
      '备注': note,
      '中餐': meal,
    }.entries) {
      debugPrint('${e.key} ${e.value.size}');
      expect(e.value.shortestSide, greaterThanOrEqualTo(24));
    }
    debugPrint('加减间距 ${minus.left - plus.right}');
    expect(minus.left, greaterThan(plus.right));
    expect(save.top, greaterThan(plus.bottom));
    expect(find.text('保存').hitTestable(), findsOneWidget);
    expect(
      t
          .widget<Pill>(
            find.ancestor(
              of: find.text('常用 · 12'),
              matching: find.byType(Pill),
            ),
          )
          .active,
      isTrue,
    );
  });

  testWidgets('确认备注后返回防止无提示丢失草稿', (t) async {
    await launch(t);
    await steps(t, ['记一笔', '1', '8', '备注']);
    await t.enterText(find.byKey(const ValueKey('entry-note')), '出差午餐');
    await tap(t, '完成');
    await back(t);
    expect(store.book.rows, isEmpty);
    if (find.byType(Dialog).evaluate().isNotEmpty) return;
    await tap(t, '记一笔');
    expect(find.text('已备注'), findsOneWidget, reason: '系统返回没有提示，再打开后应能找回刚才的草稿');
    expect(
      t
          .widget<TextField>(find.byKey(const ValueKey('entry-amount')))
          .controller!
          .text,
      '18',
    );
    await tap(t, '已备注');
    expect(find.text('出差午餐'), findsOneWidget);
  });

  testWidgets('同名的大类与汇总筛选应可区分', (t) async {
    await launch(t);
    for (final name in ['买菜', '超市购物']) {
      await store.save(
        Tx(
          id: name,
          categoryId: store.book.leaves.firstWhere((c) => c.name == name).id,
          income: false,
          cents: 1000,
          date: DateTime.now(),
        ),
      );
    }
    await t.pumpAndSettle();
    await tap(t, '生活开支');
    expectBillSummary('共 2 笔 · 支出 ¥20.00');
    final combined = find.widgetWithText(Pill, '生活＋购物');
    final single = find.widgetWithText(Pill, '生活开支');
    expect(combined.hitTestable(), findsOneWidget);
    expect(t.widget<Pill>(combined).active, isTrue);
    expect(single, findsNothing);
    await showBillFilters(t);
    expect(t.widget<Pill>(combined).active, isTrue);
    expect(single, findsOneWidget);
    expect(t.widget<Pill>(single).active, isFalse);
    await t.ensureVisible(single);
    await t.pumpAndSettle();
    await tap(t, '生活开支');
    expect(combined, findsNothing);
    expect(t.widget<Pill>(single).active, isTrue);
    expectBillSummary('共 1 笔 · 支出 ¥10.00');
    expect(find.text('买菜'), findsOneWidget);
    expect(find.text('超市购物'), findsNothing);
  });
}
