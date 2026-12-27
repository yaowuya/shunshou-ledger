import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/presentation/entry/entry_page.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/presentation/shared/ui.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );

  Future<void> launch(
    WidgetTester t, {
    Brightness brightness = Brightness.light,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 640);
    addTearDown(t.view.reset);
    t.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    await t.pumpWidget(LedgerApp(store: LedgerStore.memory()));
    await t.pumpAndSettle();
  }

  ThemeData theme(WidgetTester t) =>
      Theme.of(t.element(find.byType(Scaffold).last));

  Future<void> tap(WidgetTester t, String label) async {
    final target = find.text(label);
    expect(target, findsWidgets, reason: label);
    await t.ensureVisible(target.last);
    await t.pumpAndSettle();
    await t.tap(target.hitTestable().last);
    await t.pumpAndSettle();
  }

  Future<void> brightness(WidgetTester t, Brightness value) async {
    t.platformDispatcher.platformBrightnessTestValue = value;
    await t.pumpAndSettle();
  }

  testWidgets('默认跟随系统，明暗切换不改变原版首页布局和底栏', (t) async {
    await launch(t);
    expect(theme(t).scaffoldBackgroundColor, canvas);
    final items = [find.text('家庭账本'), find.text('记一笔'), find.text('设置')];
    final locations = items.map(t.getRect).toList();
    await brightness(t, Brightness.dark);
    expect(theme(t).brightness, Brightness.dark);
    expect(theme(t).scaffoldBackgroundColor, const Color(0xff101417));
    expect(items.map(t.getRect), locations);
    final surfaces = t.widgetList<Material>(find.byType(Material));
    expect(surfaces.any((m) => m.color == const Color(0xff1b232e)), isTrue);
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.light);
    await brightness(t, Brightness.light);
    expect(theme(t).scaffoldBackgroundColor, canvas);
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark);
    expect(items.map(t.getRect), locations);
  });

  testWidgets('设置可选卡通版，不受系统明暗影响，切回跟随系统立即生效', (t) async {
    await launch(t, brightness: Brightness.dark);
    await tap(t, '设置');
    expect(find.text('账本与设置'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('主题外观'),
      180,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 6,
    );
    await tap(t, '主题外观');
    await tap(t, '卡通版');
    expect(find.text('卡通版 ›'), findsOneWidget);
    expect(theme(t).scaffoldBackgroundColor, const Color(0xffffdf54));
    expect(theme(t).brightness, Brightness.light);
    await brightness(t, Brightness.light);
    await brightness(t, Brightness.dark);
    expect(theme(t).scaffoldBackgroundColor, const Color(0xffffdf54));
    await tap(t, '主题外观');
    await tap(t, '跟随系统');
    expect(theme(t).brightness, Brightness.dark);
    await brightness(t, Brightness.light);
    expect(theme(t).scaffoldBackgroundColor, canvas);
  });

  testWidgets('切换明暗时账本选择面板实时更新，保留正在输入的名称', (t) async {
    await launch(t);
    await tap(t, '设置');
    await tap(t, '当前账本 · 点击切换或新建 ›');
    final sheet = find.byType(BottomSheet);
    final field = find.descendant(of: sheet, matching: find.byType(TextField));
    await t.enterText(field, '旅行开销');
    for (final palette in [night, porcelain]) {
      await brightness(t, palette.brightness);
      expect(t.widget<BottomSheet>(sheet).backgroundColor, palette.surface);
      expect(t.widget<Text>(find.text('切换或管理账本')).style?.color, palette.ink);
      expect(t.widget<TextField>(field).controller!.text, '旅行开销');
    }
  });

  testWidgets('已打开的记账页与备注弹窗随系统更新，保留金额、选区和草稿', (t) async {
    await launch(t);
    await tap(t, '记一笔');
    final amount = find
        .descendant(
          of: find.byType(EntryPage),
          matching: find.byType(TextField),
        )
        .first;
    await t.enterText(amount, '13.40');
    final controller = t.widget<TextField>(amount).controller!;
    controller.selection = const TextSelection(baseOffset: 1, extentOffset: 3);
    final value = controller.value;
    await brightness(t, Brightness.dark);
    expect(t.widget<TextField>(amount).controller, same(controller));
    expect(controller.value, value);
    expect(t.widget<TextField>(amount).style?.color, const Color(0xfff0f4f9));
    await tap(t, '备注');
    final editor = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await t.enterText(editor, '晚饭');
    expect(t.widget<TextField>(editor).style?.color, const Color(0xfff0f4f9));
    await brightness(t, Brightness.light);
    expect(t.widget<TextField>(editor).style?.color, ink);
    expect(t.widget<TextField>(editor).controller!.text, '晚饭');
    await tap(t, '完成');
    expect(find.text('已备注'), findsOneWidget);
    expect(controller.text, '13.40');
  });
}
