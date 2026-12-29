import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  late LedgerStore store;
  Future<void> start(
    WidgetTester t, {
    double width = 390,
    double height = 844,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, height);
    addTearDown(t.view.reset);
    store = LedgerStore.memory();
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
  }

  Future<void> click(WidgetTester t, String text) async {
    final f = find.text(text).hitTestable();
    expect(f, findsWidgets, reason: '可点击 $text');
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  testWidgets('原型主流程，连续记账算式、编辑和删除', (t) async {
    await start(t);
    expect(find.text('家庭账本'), findsOneWidget);
    expect(find.text('示例账本'), findsNothing);
    expect(find.text('0 笔 ›'), findsOneWidget);
    expect(find.text('设置月度预算'), findsOneWidget);
    expect(find.text('这个账本还没有记录'), findsOneWidget);
    for (final key in [
      '记一笔',
      '早餐',
      '1',
      '2',
      '.',
      '3',
      '+',
      '0',
      '.',
      '0',
      '5',
      '=',
      '保存',
    ]) {
      await click(t, key);
    }
    expect(store.book.rows.first.cents, 1235);
    final id = store.book.rows.first.id;
    expect(find.text('已记 1 笔'), findsOneWidget);
    for (final key in ['收入', '2', '0', '0', '保存', '返回']) {
      await click(t, key);
    }
    expect(store.book.rows.total(true), 20000);
    expect(store.book.rows.length, 2);
    await click(t, '明细');
    await t.tap(find.byTooltip('筛选'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '12.35');
    await t.pumpAndSettle();
    await click(t, '早餐');
    await click(t, '编辑这笔');
    await click(t, '8');
    await click(t, '保存');
    expect(store.book.rows.firstWhere((r) => r.id == id).cents, 800);
    expect(store.book.rows.length, 2);
    await t.tap(find.byType(BackButton).hitTestable());
    await t.pumpAndSettle();
    if (find.text('账单详情').evaluate().isEmpty) {
      await t.enterText(find.byType(TextField).first, '8.00');
      await t.pumpAndSettle();
      await click(t, '早餐');
    }
    await click(t, '删除账单');
    await click(t, '取消');
    expect(store.book.rows.length, 2);
    await click(t, '删除账单');
    await click(t, '确认删除');
    expect(store.book.rows.length, 1);
    expect(store.book.rows.total(false), 0);
  });
  testWidgets('明细搜索与切换筛选，左滑编辑、日期范围', (t) async {
    await start(t);
    final c = store.book.leaves.firstWhere((c) => c.name == '日常用品');
    await store.save(
      Tx(
        id: 'search',
        categoryId: c.id,
        income: false,
        cents: 2940,
        date: DateTime.now(),
        note: '家庭日常补货',
      ),
    );
    await t.pumpAndSettle();
    await click(t, '明细');
    await click(t, '收入');
    await click(t, '重置筛选');
    await t.tap(find.byTooltip('筛选'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '家庭日常补货');
    await t.pumpAndSettle();
    expect(find.text('日常用品'), findsOneWidget);
    await t.drag(find.text('日常用品'), const Offset(-180, 0));
    await t.pumpAndSettle();
    await click(t, '编辑');
    await click(t, '取消');
    await t.tap(find.byType(BackButton).hitTestable());
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('选择范围'));
    await t.pumpAndSettle();
    await click(t, '自定义日期');
    expect(find.text('选择日期范围'), findsOneWidget);
    await click(t, '清空');
  });
  testWidgets('小屏切换导航、统计、预算、分类与空账本', (t) async {
    await start(t, width: 320, height: 640);
    for (final text in [
      '统计',
      '收支结余',
      '收入来源',
      '支出结构',
      '设置',
      '月度支出预算',
      '¥6,000',
      '保存预算',
    ]) {
      await click(t, text);
    }
    expect(store.book.budget, 600000);
    await t.ensureVisible(find.text('分类与图标管理'));
    await t.pumpAndSettle();
    await click(t, '分类与图标管理');
    expect(find.text('分类管理'), findsOneWidget);
    await click(t, '新增大类');
    await t.enterText(find.byType(TextField).last, '图书');
    await click(t, '保存');
    expect(store.book.groups(false).last.name, '图书');
    await t.tap(find.byType(BackButton).hitTestable());
    await t.pumpAndSettle();
    await store.create('空账本');
    await t.pumpAndSettle();
    await click(t, '概览');
    expect(find.text('空账本'), findsOneWidget);
    await click(t, '记一笔');
    await click(t, '2');
    await click(t, '保存');
    expect(store.book.rows.single.cents, 200);
    await t.pump(const Duration(seconds: 2));
    expect(t.takeException(), isNull);
  });
}
