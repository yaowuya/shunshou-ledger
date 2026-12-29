import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/application/appearance.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/presentation/entry/studio_entry.dart';
import 'package:shunshou_ledger/presentation/shared/studio_dock.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  late LedgerStore store;
  Future<void> open(WidgetTester t, Appearance mode, Size screen) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = screen;
    t.view.padding = const FakeViewPadding(top: 24);
    addTearDown(t.view.reset);
    store = LedgerStore.memory();
    addTearDown(store.dispose);
    await store.appearance.select(mode);
    await store.save(
      Tx(
        id: 'today',
        categoryId: 'group0.0',
        income: false,
        cents: 815,
        date: DateTime.now(),
      ),
    );
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
  }

  for (final size in const [
    Size(320, 568),
    Size(360, 592),
    Size(360, 640),
    Size(360, 684),
    Size(390, 826),
  ]) {
    testWidgets(
      '${size.width.toInt()}×${size.height.toInt()} 含状态栏，首次与连记均完整显示十二个分类和末排按键',
      (t) async {
        await open(t, Appearance.midnight, size);
        await t.tap(find.text('记一笔'));
        await t.pumpAndSettle();
        for (final saved in [false, true]) {
          if (saved) {
            await t.tap(find.text('8'));
            await t.pumpAndSettle();
            await t.tap(find.text('保存'));
            await t.pumpAndSettle();
            await t.pump(const Duration(seconds: 2));
            expect(find.text('本次已记 1 笔'), findsOneWidget);
          }
          final grid = t.getRect(find.byType(GridView));
          final cells = find.byType(StudioEntryCategory);
          expect(cells.hitTestable(), findsNWidgets(12));
          expect(
            t.getBottomRight(cells.last).dy,
            lessThanOrEqualTo(grid.bottom + .1),
            reason: '已记=$saved，末行边界必须在网格内',
          );
          final labels = find.descendant(
            of: cells,
            matching: find.byType(Text),
          );
          expect(labels.hitTestable(), findsNWidgets(12));
          final zero = find.widgetWithText(StudioEntryKey, '0');
          expect(t.getBottomRight(zero).dy, lessThanOrEqualTo(size.height));
          if (size.width == 360 && !saved) {
            expect(t.getSize(zero).height, greaterThanOrEqualTo(44));
          }
        }
      },
    );
  }

  testWidgets('320 小屏同时预留顶部和底部安全区，回执不遮住第三排文字', (t) async {
    await open(t, Appearance.midnight, const Size(320, 568));
    t.view.padding = const FakeViewPadding(top: 24, bottom: 16);
    await t.pumpAndSettle();
    await t.tap(find.text('记一笔'));
    await t.pumpAndSettle();
    final firstGrid = t.getRect(find.byType(GridView));
    expect(
      t.getBottomRight(find.byType(StudioEntryCategory).last).dy,
      lessThanOrEqualTo(firstGrid.bottom + .1),
    );
    for (final label in ['8', '保存']) {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }
    await t.pump(const Duration(seconds: 2));
    final cells = find.byType(StudioEntryCategory);
    final grid = t.getRect(find.byType(GridView));
    expect(
      t.getBottomRight(cells.last).dy,
      lessThanOrEqualTo(grid.bottom + .1),
    );
    expect(
      find.descendant(of: cells, matching: find.byType(Text)).hitTestable(),
      findsNWidgets(12),
    );
    expect(
      t.getBottomRight(find.widgetWithText(StudioEntryKey, '0')).dy,
      lessThanOrEqualTo(552),
    );
  });

  testWidgets('海岸插图按受限内容宽度排布，宽屏也能看见预算与流水', (t) async {
    await open(t, Appearance.coast, const Size(1600, 900));
    await store.setBudget(180000);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    final title = find.text('平均每天还可用');
    final width = t.getTopRight(title).dx - t.getTopLeft(title).dx;
    expect(width, greaterThan(80));
  });

  testWidgets('通栏底色延至手势区，按钮和内容不被系统底边遮挡', (t) async {
    await open(t, Appearance.receipt, const Size(390, 826));
    t.view.padding = const FakeViewPadding(top: 24, bottom: 30);
    await t.pumpAndSettle();
    expect(t.getBottomLeft(find.byType(StudioDock)).dy, 826);
    expect(
      t.getBottomLeft(find.byKey(const ValueKey('studio-nav-2'))).dy,
      lessThanOrEqualTo(796),
    );
    expect(t.getBottomLeft(find.byType(CustomScrollView).first).dy, 730);
  });

  testWidgets('流水日合计和支出分组的金额靠右对齐', (t) async {
    await open(t, Appearance.mint, const Size(390, 826));
    t.view.padding = const FakeViewPadding(top: 36, bottom: 16);
    await store.setBudget(500000);
    await t.pumpAndSettle();
    expect(t.getTopRight(find.text('支出 ¥8.15')).dx, closeTo(390 - 18 - 19, 1));
    await t.tap(find.text('统计'));
    await t.pumpAndSettle();
    final group = find
        .ancestor(of: find.text('一日三餐'), matching: find.byType(Row))
        .first;
    final amount = find.descendant(of: group, matching: find.text('¥8.15'));
    expect(t.getTopRight(amount).dx, closeTo(390 - 18 - 16 - 14, 1));
    expect(find.text('详细统计').hitTestable(), findsOneWidget);
  });

  for (final mode in [
    Appearance.mint,
    Appearance.coast,
    Appearance.midnight,
    Appearance.receipt,
  ]) {
    testWidgets('${mode.label} 320 宽及双倍字号下，大额支出和预算可浏览和隐藏', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await open(t, mode, const Size(320, 568));
      await store.setBudget(98765432112);
      await store.save(
        Tx(
          id: 'large',
          categoryId: 'group0.1',
          income: false,
          cents: 98765432199,
          date: DateTime.now(),
          note: '测试长备注和年度服务账单',
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.tap(find.byTooltip('隐藏金额'));
      await t.pumpAndSettle();
      for (final tab in ['概览', '统计']) {
        await t.tap(find.text(tab));
        await t.pumpAndSettle();
        expect(
          find.textContaining(RegExp(r'¥[0-9]'), findRichText: true),
          findsNothing,
        );
        expect(find.bySemanticsLabel(RegExp(r'¥[0-9]')), findsNothing);
        expect(t.takeException(), isNull);
      }
    });
  }
}
