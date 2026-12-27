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
    Size size = const Size(360, 640),
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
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

  testWidgets('320×568 可选四款固定配色，系统明暗变化后仍保持选中与文字对比度', (t) async {
    const presets = [
      ('薄荷留白', 0xfff2f8f5, 0xff026c4b, Brightness.light),
      ('午夜节拍', 0xff101110, 0xffc1f968, Brightness.dark),
      ('蓝调海岸', 0xffedf5ff, 0xff004fbe, Brightness.light),
      ('周末小票', 0xffebe9e2, 0xffb5321d, Brightness.light),
    ];
    await launch(t, size: const Size(320, 568));
    await tap(t, '设置');
    await t.scrollUntilVisible(
      find.text('主题外观'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(t, '主题外观');
    expect(find.text('桃桃手账'), findsNothing);
    for (final (label, background, accent, expected) in presets) {
      expect(find.text(label).hitTestable(), findsOneWidget, reason: label);
      await tap(t, label);
      expect(find.text('$label ›'), findsOneWidget);
      for (final system in [Brightness.light, Brightness.dark]) {
        await brightness(t, system);
        final selected = theme(t);
        expect(selected.brightness, expected);
        expect(selected.scaffoldBackgroundColor, Color(background));
        expect(selected.colorScheme.primary, Color(accent));
        expect(
          SystemChrome.latestStyle?.statusBarIconBrightness,
          expected == Brightness.dark ? Brightness.light : Brightness.dark,
        );
      }
      final colors = theme(t).extension<LedgerPalette>()!;
      for (final (fg, bg) in [
        (colors.ink, colors.surface),
        (colors.ink, colors.mist),
        (colors.accent, colors.mist),
        (colors.onAction, colors.action),
        (colors.onAccent, colors.accent),
        (colors.onDanger, colors.danger),
      ]) {
        final levels = [fg.computeLuminance(), bg.computeLuminance()]..sort();
        expect(
          (levels.last + .05) / (levels.first + .05),
          greaterThanOrEqualTo(4.5),
          reason: '$label $fg / $bg',
        );
      }
      await tap(t, '主题外观');
      for (final name in ['跟随系统', '卡通版', ...presets.map((p) => p.$1)]) {
        expect(
          t.getSemantics(find.text(name)),
          isSemantics(
            isButton: true,
            hasTapAction: true,
            isSelected: name == label,
            hint: name == '跟随系统'
                ? '随系统切换浅色与深色'
                : name == '午夜节拍'
                ? '固定深色'
                : '固定浅色',
          ),
          reason: name,
        );
      }
    }
    await tap(t, '跟随系统');
    expect(theme(t).scaffoldBackgroundColor, night.canvas);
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
