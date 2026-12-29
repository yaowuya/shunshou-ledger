import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  late LedgerStore store;
  Future<void> open(WidgetTester t, {Size size = const Size(360, 616)}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    store = LedgerStore.memory();
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final f = find.text(label).hitTestable();
    expect(f, findsWidgets, reason: label);
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  testWidgets('小屏空概览能直接点到记录第一笔', (t) async {
    await open(t);
    await tap(t, '记录第一笔');
    expect(find.text('常用 · 12'), findsOneWidget);
  });

  testWidgets('无收入子类时不显示常用支出，切回支出仍可选择', (t) async {
    await open(t);
    await store.setCategories(
      store.book.categories.where((c) => !c.income || c.primary).toList(),
    );
    await t.pumpAndSettle();
    await tap(t, '记一笔');
    await tap(t, '收入');
    expect(find.text('早餐'), findsNothing);
    expect(find.text('请先在分类管理中添加二级分类'), findsOneWidget);
    await tap(t, '支出');
    expect(find.text('常用 · 12'), findsOneWidget);
  });

  testWidgets('合并的生活与购物支出和单一生活开支标签可区分', (t) async {
    await open(t);
    for (final name in ['买菜', '超市购物']) {
      final c = store.book.leaves.firstWhere((e) => e.name == name);
      await store.save(
        Tx(
          id: name,
          categoryId: c.id,
          income: false,
          cents: 1000,
          date: DateTime.now(),
        ),
      );
    }
    await t.pumpAndSettle();
    await tap(t, '生活开支');
    expect(find.text('生活＋购物'), findsOneWidget);
    await t.tap(find.byTooltip('筛选'));
    await t.pumpAndSettle();
    expect(find.text('生活开支'), findsOneWidget);
    expect(find.text('共 2 笔'), findsOneWidget);
    expect(find.text('支出 ¥20.00'), findsOneWidget);
    await t.ensureVisible(find.text('生活开支'));
    await t.pumpAndSettle();
    await tap(t, '生活开支');
    expect(find.text('共 1 笔'), findsOneWidget);
    expect(find.text('支出 ¥10.00'), findsOneWidget);
  });

  testWidgets('确认备注后返回可继续填写或放弃，只在明确保存时入账', (t) async {
    await open(t);
    await tap(t, '记一笔');
    await tap(t, '8');
    await tap(t, '备注');
    await t.enterText(find.byKey(const ValueKey('entry-note')), '临时说明');
    await tap(t, '完成');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    await tap(t, '继续填写');
    expect(find.text('已备注'), findsOneWidget);
    expect(
      t
          .widget<TextField>(find.byKey(const ValueKey('entry-amount')))
          .controller!
          .text,
      '8',
    );
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await tap(t, '放弃填写');
    expect(store.book.rows, isEmpty);
    expect(find.text('家庭账本'), findsOneWidget);
  });

  testWidgets('按可见字符计数的备注可以保存并在账单中读回', (t) async {
    await open(t);
    await tap(t, '记一笔');
    await tap(t, '5');
    await tap(t, '备注');
    final text = '𠮷🌿' * 1000;
    await t.enterText(find.byKey(const ValueKey('entry-note')), text);
    await tap(t, '完成');
    await tap(t, '保存');
    expect(store.book.rows.map((tx) => tx.note), [text]);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('280 宽的设置页仍可打开备份并选择格式', (t) async {
    await open(t, size: const Size(280, 390));
    await store.create('用于测试窄屏备份的长名称账本');
    await t.pumpAndSettle();
    await tap(t, '设置');
    await t.ensureVisible(find.text('生成本地备份'));
    await t.pumpAndSettle();
    await tap(t, '生成本地备份');
    expect(find.text('JSON 完整账本'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
