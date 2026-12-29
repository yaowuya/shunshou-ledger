import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/application/appearance.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/presentation/bills/studio_bills.dart';
import 'package:shunshou_ledger/presentation/shared/ui.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );

  Future<void> tap(WidgetTester t, String title) async {
    final target = find.text(title);
    expect(target, findsWidgets, reason: title);
    if (target.hitTestable().evaluate().isEmpty) {
      await t.ensureVisible(target.first);
      await t.pumpAndSettle();
    }
    await t.tap(target.hitTestable().first);
    await t.pumpAndSettle();
  }

  late LedgerStore store;
  Future<void> open(WidgetTester t, Appearance mode) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.reset);
    store = LedgerStore.memory();
    addTearDown(store.dispose);
    await store.appearance.select(mode);
    final now = DateTime.now();
    for (final (name, cents, date, note) in [
      ('早餐', 1825, now, '热豆浆'),
      ('工资收入', 108000, now, '兼职'),
      ('买菜', 3640, DateTime(now.year, now.month, 0), '上月'),
    ]) {
      final category = store.book.leaves.firstWhere((c) => c.name == name);
      await store.save(
        Tx(
          id: name,
          categoryId: category.id,
          income: category.income,
          cents: cents,
          date: date,
          note: note,
        ),
      );
    }
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
    await tap(t, '明细');
  }

  testWidgets('薄荷留白明细默认本月至今，搜索和收支切换同步更新汇总', (t) async {
    await open(t, Appearance.mint);
    expect(find.text('共 2 笔'), findsOneWidget);
    expect(find.text('支出 ¥18.25'), findsOneWidget);
    expect(find.text('收入 ¥1,080.00'), findsOneWidget);
    expect(find.text('今天'), findsOneWidget);
    expect(find.text('买菜'), findsNothing);
    await t.enterText(find.byType(TextField), '豆浆');
    await t.pumpAndSettle();
    expect(find.text('共 1 笔'), findsOneWidget);
    expect(find.text('收入 ¥0.00'), findsOneWidget);
    await tap(t, '收入');
    expect(find.text('没有符合条件的账单'), findsOneWidget);
    await t.tap(find.byTooltip('清空搜索'));
    await t.pumpAndSettle();
    expect(find.text('工资收入'), findsOneWidget);
    expect(find.text('早餐'), findsNothing);
    expect(find.text('支出 ¥0.00'), findsNothing);
    await t.tap(find.byTooltip('返回'));
    await t.pumpAndSettle();
    await tap(t, '本月收入');
    expect(find.text('账单明细'), findsOneWidget);
    expect(find.text('本月收入'), findsOneWidget);
    expect(find.text('共 1 笔'), findsOneWidget);
    await tap(t, '全部');
    expect(find.text('本月收入'), findsNothing);
    expect(find.text('共 2 笔'), findsOneWidget);
  });

  Future<void> tooltip(WidgetTester t, String label) async {
    await t.tap(find.byTooltip(label).hitTestable().first);
    await t.pumpAndSettle();
  }

  for (final (mode, brightness) in [
    (Appearance.system, Brightness.light),
    (Appearance.system, Brightness.dark),
    (Appearance.cartoon, Brightness.light),
    (Appearance.receipt, Brightness.light),
  ]) {
    testWidgets('${mode.label} ${brightness.name} 明细排序最右，上下等距且不随重置按钮跳动', (
      t,
    ) async {
      t.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
      await open(t, mode);
      final search = find.byKey(const ValueKey('bills-search'));
      final summary = find.byType(StudioBillSummary);
      final sortByTime = find.text('按时间 ↓');
      final sortByAmount = find.text('按金额 ↓');
      Finder pill(Finder label) =>
          find.ancestor(of: label, matching: find.byType(Pill));
      Rect bounds(Finder label) => t.getRect(pill(label));
      void checkSort(Finder label) {
        final sort = bounds(label);
        expect(sort.right, closeTo(t.getRect(search).right, .01));
        expect(sort.right, closeTo(t.getRect(summary).right, .01));
        expect(sort.top - bounds(find.text('全部分类')).bottom, closeTo(10, .01));
        expect(t.getRect(summary).top - sort.bottom, closeTo(10, .01));
        expect(label.hitTestable(), findsOneWidget);
      }

      expect(
        find.descendant(of: search, matching: find.byTooltip('筛选')),
        findsOneWidget,
      );
      expect(find.byTooltip('选择范围').hitTestable(), findsOneWidget);
      expect(find.text('全部分类'), findsNothing);
      expect(sortByTime, findsNothing);
      expect(
        find.text(mode == Appearance.receipt ? '共 2 笔' : '共 3 笔'),
        findsOneWidget,
      );
      await tooltip(t, '筛选');
      expect(
        t.getSemantics(find.byTooltip('收起')),
        isSemantics(
          isButton: true,
          hasTapAction: true,
          hasExpandedState: true,
          isExpanded: true,
        ),
      );
      expect(find.text('重置筛选'), findsNothing);
      checkSort(sortByTime);
      final before = bounds(sortByTime);
      await tap(t, '按时间 ↓');
      checkSort(sortByAmount);
      expect(bounds(sortByAmount).topRight, before.topRight);
      final reset = find.text('重置筛选');
      expect(t.getRect(reset).right, lessThan(bounds(sortByAmount).left));
      expect(t.getCenter(reset).dy, closeTo(before.center.dy, 1));
      await tap(t, '一日三餐');
      checkSort(sortByAmount);
      await tooltip(t, '收起');
      expect(bounds(sortByAmount).right, closeTo(t.getRect(search).right, .01));
      expect(find.byTooltip('移除分类筛选').hitTestable(), findsOneWidget);
      expect(find.text('共 1 笔'), findsOneWidget);
      await tooltip(t, '筛选');
      await tap(t, '重置筛选');
      checkSort(sortByTime);
      t.view.physicalSize = const Size(412, 824);
      await t.pumpAndSettle();
      checkSort(sortByTime);
      await tap(t, '支出');
      checkSort(sortByTime);
      t.view.physicalSize = const Size(320, 640);
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpAndSettle();
      expect(reset.hitTestable(), findsOneWidget);
      checkSort(sortByTime);
      await tap(t, '按时间 ↓');
      checkSort(sortByAmount);
      await tap(t, '重置筛选');
      await tap(t, '按时间 ↓');
      await tooltip(t, '收起');
      expect(
        bounds(sortByAmount).top - bounds(find.text('收入')).bottom,
        closeTo(10, .01),
      );
      expect(
        t.getRect(summary).top - bounds(sortByAmount).bottom,
        closeTo(10, .01),
      );
      await tooltip(t, '筛选');
      await tap(t, '一日三餐');
      await tooltip(t, '收起');
      final chip = find.byTooltip('移除分类筛选');
      final strip = t.getRect(
        find.ancestor(of: chip, matching: find.byType(Strip)),
      );
      expect(t.getRect(chip).right, lessThanOrEqualTo(strip.right + .01));
      expect(chip.hitTestable(), findsOneWidget);
      expect(
        bounds(sortByAmount).right,
        closeTo(t.getRect(summary).right, .01),
      );
      expect(t.takeException(), isNull);

      // 模拟比 Android 双倍字号更大的系统辅助字号。
      t.view.physicalSize = const Size(320, 900);
      t.platformDispatcher.textScaleFactorTestValue = 3.2;
      await t.pumpAndSettle();
      await tooltip(t, '筛选');
      checkSort(sortByAmount);
      expect(reset.hitTestable(), findsOneWidget);
      expect(t.getRect(reset).right, lessThan(bounds(sortByAmount).left));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('筛选标签保留导入分类名称中的全部可见文字', (t) async {
    await open(t, Appearance.system);
    const name = '家用\n食品';
    await store.setCategories([
      for (final c in store.book.categories)
        if (c.name == '一日三餐')
          Category.fromJson({...c.toJson(), 'name': name})
        else
          c,
    ]);
    await t.pumpAndSettle();
    await tooltip(t, '筛选');
    final label = find.text(name);
    expect(t.renderObject<RenderParagraph>(label).didExceedMaxLines, isFalse);
    await tap(t, name);
    expect(find.text('共 1 笔'), findsOneWidget);
  });

  testWidgets('空账本默认可记第一笔，主动搜索后可直接重置', (t) async {
    await open(t, Appearance.mint);
    await store.create('空白账本');
    await t.pumpAndSettle();
    expect(find.text('记录第一笔'), findsOneWidget);
    await t.enterText(find.byType(TextField), '早餐');
    await t.pumpAndSettle();
    await tap(t, '重置筛选');
    await tap(t, '记录第一笔');
    expect(find.byKey(const ValueKey('entry-amount')), findsOneWidget);
  });

  testWidgets('仅有以前月份的记录时，从本月空结果能直接查看全部日期', (t) async {
    await open(t, Appearance.mint);
    await store.delete('早餐');
    await store.delete('工资收入');
    await t.pumpAndSettle();
    expect(find.text('共 0 笔'), findsOneWidget);
    await tap(t, '查看全部日期');
    expect(find.text('买菜'), findsOneWidget);
  });

  testWidgets('从统计进入的分类可移除，返回恢复统计页', (t) async {
    await open(t, Appearance.mint);
    await tap(t, '统计');
    await tap(t, '一日三餐');
    expect(find.text('账单明细'), findsOneWidget);
    expect(find.text('共 1 笔'), findsOneWidget);
    expect(find.text('早餐'), findsOneWidget);
    await tap(t, '全部');
    expect(find.text('共 1 笔'), findsOneWidget);
    await tooltip(t, '移除分类筛选');
    expect(find.text('共 2 笔'), findsOneWidget);
    await tooltip(t, '返回');
    expect(find.text('统计分析'), findsOneWidget);
  });

  testWidgets('蓝调海岸切换日期范围、分类与金额排序，返回明细保留条件', (t) async {
    await open(t, Appearance.coast);
    await tooltip(t, '选择范围');
    for (final label in ['今天', '近 7 天', '本月', '本年', '昨天', '自定义日期']) {
      expect(
        find.descendant(of: find.byType(Dialog), matching: find.text(label)),
        findsOneWidget,
      );
    }
    await tap(t, '全部日期');
    expect(find.text('共 3 笔'), findsOneWidget);
    await tap(t, '支出');
    await tooltip(t, '筛选');
    expect(find.text('支出 ¥54.65'), findsOneWidget);
    expect(find.text('支出 ¥36.40'), findsOneWidget);
    expect(find.text('支出 ¥18.25'), findsOneWidget);
    await tap(t, '按时间 ↓');
    await tooltip(t, '收起');
    expect(find.text('按金额 ↓'), findsOneWidget);
    expect(
      t.getTopLeft(find.text('买菜')).dy,
      lessThan(t.getTopLeft(find.text('早餐')).dy),
    );
    await tap(t, '买菜');
    expect(find.text('上月'), findsOneWidget);
    await tooltip(t, '返回');
    expect(find.text('按金额 ↓'), findsOneWidget);
    expect(find.text('共 2 笔'), findsOneWidget);
    await tooltip(t, '筛选');
    await tap(t, '一日三餐');
    await tooltip(t, '收起');
    expect(find.text('共 1 笔'), findsOneWidget);
    await tap(t, '收入');
    expect(find.byTooltip('移除分类筛选'), findsNothing);
    expect(find.text('工资收入'), findsOneWidget);
    await tooltip(t, '选择范围');
    await tap(t, '自定义日期');
    expect(find.text('选择日期范围'), findsOneWidget);
    await tap(t, DateTime.now().day.toString());
    await tap(t, '确认范围');
    expect(find.text('共 1 笔'), findsOneWidget);
    expect(find.text('工资收入'), findsOneWidget);
  });

  testWidgets('周末小票修改后返回详情，再记一笔、左滑删除与详情删除同步汇总', (t) async {
    await open(t, Appearance.receipt);
    await tap(t, '支出');
    await tap(t, '早餐');
    expect(find.text('−¥18.25', findRichText: true), findsOneWidget);
    await tap(t, '编辑这笔');
    await t.enterText(find.byKey(const ValueKey('entry-amount')), '37.60');
    await t.pumpAndSettle();
    await tap(t, '保存');
    await t.pump(const Duration(seconds: 2));
    expect(find.text('账单详情'), findsOneWidget);
    expect(find.text('−¥37.60', findRichText: true), findsOneWidget);
    await tap(t, '再记一笔');
    await tap(t, '保存');
    await t.pump(const Duration(seconds: 2));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('共 2 笔'), findsOneWidget);
    expect(find.text('支出 ¥75.20'), findsOneWidget);
    await t.drag(find.text('早餐').first, const Offset(-140, 0));
    await t.pumpAndSettle();
    expect(find.text('编辑'), findsOneWidget);
    await tap(t, '删除');
    await tap(t, '确认删除');
    expect(find.text('账单已删除'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(find.text('共 1 笔'), findsOneWidget);
    await tap(t, '早餐');
    await tap(t, '删除账单');
    await tap(t, '确认删除');
    expect(find.text('账单已删除'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(find.text('账单明细'), findsOneWidget);
    expect(find.text('共 0 笔'), findsOneWidget);
    await tap(t, '重置筛选');
    expect(find.text('工资收入'), findsOneWidget);
    expect(find.text('买菜'), findsNothing);
    expect(find.text('共 1 笔'), findsOneWidget);
    await tooltip(t, '选择范围');
    await tap(t, '全部日期');
    expect(find.text('买菜'), findsOneWidget);
  });

  testWidgets('320 宽放大文字后，长分类和大金额仍可查阅、筛选与删除前核对', (t) async {
    await open(t, Appearance.mint);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    const name = '自定义的超长早餐分类名称用于窄屏核对';
    await store.setCategories([
      for (final c in store.book.categories)
        c.name == '早餐' ? Category.fromJson({...c.toJson(), 'name': name}) : c,
    ]);
    await store.save(
      Tx(
        id: '早餐',
        categoryId: store.book.leaves.firstWhere((c) => c.name == name).id,
        income: false,
        cents: maxCents,
        date: DateTime.now(),
        note: '超长备注' * 80,
      ),
    );
    await t.pumpAndSettle();
    await tooltip(t, '筛选');
    await tooltip(t, '选择范围');
    await tap(t, '近 7 天');
    await tooltip(t, '收起');
    await tap(t, name);
    expect(find.text('−¥999,999,999.99', findRichText: true), findsOneWidget);
    await tap(t, '删除账单');
    expect(find.textContaining('¥999,999,999.99'), findsWidgets);
    await tap(t, '取消');
    expect(t.takeException(), isNull);
  });

  testWidgets('午夜节拍隐藏金额覆盖明细、详情和删除确认，取消并返回保留搜索', (t) async {
    await open(t, Appearance.midnight);
    await t.enterText(find.byType(TextField), '豆浆');
    await t.pumpAndSettle();
    expect(find.text('−¥18.25'), findsOneWidget);
    await t.tap(find.byTooltip('隐藏金额'));
    await t.pumpAndSettle();
    final visibleAmount = find.textContaining(
      RegExp(r'¥[0-9]'),
      findRichText: true,
    );
    expect(visibleAmount, findsNothing);
    expect(find.text('支出 ¥••••'), findsOneWidget);
    await tap(t, '早餐');
    expect(find.text('账单详情'), findsOneWidget);
    expect(find.text('一日三餐 / 早餐'), findsOneWidget);
    expect(find.text('热豆浆'), findsOneWidget);
    expect(visibleAmount, findsNothing);
    await tap(t, '删除账单');
    expect(find.text('确认删除'), findsOneWidget);
    expect(visibleAmount, findsNothing);
    await tap(t, '取消');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('共 1 笔'), findsOneWidget);
    expect(find.text('豆浆'), findsOneWidget);
    await t.tap(find.byTooltip('显示金额'));
    await t.pumpAndSettle();
    expect(find.text('−¥18.25'), findsOneWidget);
  });
}
