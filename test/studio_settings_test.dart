import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/application/appearance.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );

  Future<LedgerStore> openSettings(WidgetTester t, Appearance mode) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.reset);
    final store = LedgerStore.memory();
    addTearDown(store.dispose);
    await store.appearance.select(mode);
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
    await t.tap(find.text('设置'));
    await t.pumpAndSettle();
    return store;
  }

  Future<void> scrollTo(WidgetTester t, String text, {bool up = false}) =>
      t.scrollUntilVisible(
        find.text(text),
        up ? -130 : 130,
        scrollable: find.byType(Scrollable).first,
      );

  Future<void> tap(WidgetTester t, String text) async {
    final target = find.text(text);
    if (target.hitTestable().evaluate().isEmpty) {
      await t.ensureVisible(target.last);
      await t.pumpAndSettle();
    }
    await t.tap(target.hitTestable().last);
    await t.pumpAndSettle();
  }

  testWidgets('预算弹窗支持快捷金额与精确到分，设置行与页头同步控制金额可见性', (t) async {
    final store = await openSettings(t, Appearance.coast);
    await tap(t, '月度支出预算');
    await tap(t, '¥3,000');
    await tap(t, '保存预算');
    expect(store.book.budget, 300000);
    expect(find.text('¥3,000.00'), findsOneWidget);
    await tap(t, '月度支出预算');
    await t.enterText(find.byType(TextField), '99.99');
    await tap(t, '保存预算');
    expect(find.textContaining('预算至少 100 元'), findsOneWidget);
    expect(store.book.budget, 300000);
    await t.enterText(find.byType(TextField), '1234.56');
    await tap(t, '保存预算');
    expect(find.text('¥1,234.56'), findsOneWidget);
    await tap(t, '隐藏金额');
    expect(find.text('已开启'), findsOneWidget);
    expect(find.text('¥1,234.56'), findsNothing);
    expect(find.text('¥••••'), findsOneWidget);
    await t.ensureVisible(find.byTooltip('显示金额'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('显示金额'));
    await t.pumpAndSettle();
    expect(find.text('已关闭'), findsOneWidget);
    expect(find.text('¥1,234.56'), findsOneWidget);
  });

  testWidgets('放大字号时仍能新建长名称账本、切回原账本并打开本地备份', (t) async {
    final store = await openSettings(t, Appearance.receipt);
    await store.setBudget(123456);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpAndSettle();
    const name = '每月日用消费以及家庭出行计划的独立账本';
    await tap(t, '当前账本');
    await t.enterText(find.byType(TextField), name);
    await tap(t, '新建');
    expect(store.book.name, name);
    expect(find.text('未设置'), findsOneWidget);
    await tap(t, name);
    await tap(t, '家庭账本');
    expect(find.text('¥1,234.56'), findsOneWidget);
    await scrollTo(t, '生成本地备份');
    await tap(t, '生成本地备份');
    expect(find.text('JSON 完整账本'), findsOneWidget);
    await t.tap(find.byTooltip('关闭'));
    await t.pumpAndSettle();
    await scrollTo(t, '主题外观', up: true);
    await tap(t, '主题外观');
    expect(find.text('选择设计方案'), findsOneWidget);
    await tap(t, '午夜节拍');
    expect(store.appearance.value, Appearance.midnight);
  });

  testWidgets('小屏从原版切换到四套设计后，设置页可直接切换账本与外观，再回到原版', (t) async {
    final store = await openSettings(t, Appearance.system);
    for (final mode in [
      Appearance.mint,
      Appearance.midnight,
      Appearance.coast,
      Appearance.receipt,
      Appearance.cartoon,
      Appearance.system,
    ]) {
      await scrollTo(t, '主题外观');
      await tap(t, '主题外观');
      await tap(t, mode.label);
      expect(store.appearance.value, mode);
      if (mode == Appearance.system || mode == Appearance.cartoon) {
        await scrollTo(t, '当前账本 · 点击切换或新建 ›', up: true);
        expect(find.text('当前账本 · 点击切换或新建 ›'), findsOneWidget);
        expect(find.text('隐藏金额'), findsNothing);
        continue;
      }
      expect(find.text('当前账本').hitTestable(), findsOneWidget);
      expect(
        find.text('0 笔记录 · ${store.book.leaves.length} 个子分类'),
        findsOneWidget,
      );
      expect(find.text('${mode.label} ›').hitTestable(), findsOneWidget);
      await tap(t, '家庭账本');
      expect(find.text('切换或管理账本'), findsOneWidget);
      await t.tap(find.byTooltip('关闭'));
      await t.pumpAndSettle();
    }
  });
}
