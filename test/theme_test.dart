import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/application/appearance.dart';
import 'package:shunshou_ledger/presentation/entry/entry_page.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/presentation/shared/studio.dart';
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

  String hex(Color c) =>
      '#${c.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

  void checkEntry(WidgetTester t, Color background, Color foreground) {
    final add = t.widget<Pill>(find.widgetWithText(Pill, '记一笔'));
    expect(add.bg, background);
    expect(add.fg, foreground);
    expect(add.icon, Icons.add);
  }

  test('应用内图标与桌面图标原稿逐字节相同，底色与图标蓝一致', () {
    final svg = File('assets/porcelain-book.svg').readAsBytesSync();
    final text = utf8.decode(svg).toUpperCase();
    expect(text, contains(hex(launcherBlue)));
    expect(text, contains('#FFFEFA'));
    expect(text, contains('#FF9142'));
    expect(
      svg,
      equals(
        File('artifacts/app-icon-preview/porcelain-book.svg').readAsBytesSync(),
      ),
      reason: '应用内标识必须与桌面图标原稿逐字节相同',
    );
    expect(
      File('android/app/src/main/res/values/ic_launcher_colors.xml')
          .readAsStringSync()
          .toUpperCase(),
      contains(hex(launcherBlue)),
      reason: 'Android 自适应图标底色必须与图标蓝一致',
    );
    expect(
      File(
        'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png',
      ).existsSync(),
      isTrue,
    );
  });

  testWidgets('概览和切换账本使用同一份全彩蓝瓷手账，点击图标仍可管理账本', (t) async {
    await launch(t);
    final mark = find.byWidgetPredicate(
      (w) =>
          w is SvgPicture &&
          w.bytesLoader == const SvgAssetLoader('assets/porcelain-book.svg'),
    );
    void checkMark(double size) {
      expect(mark, findsOneWidget);
      expect(t.getSize(mark), Size.square(size));
      final image = t.widget<SvgPicture>(mark);
      expect(image.colorFilter, isNull);
      expect(image.excludeFromSemantics, isTrue);
    }

    checkMark(34);
    await brightness(t, Brightness.dark);
    checkMark(34);
    await t.tap(mark);
    await t.pumpAndSettle();
    await tap(t, '当前账本 · 点击切换或新建 ›');
    checkMark(40);
    await brightness(t, Brightness.light);
    checkMark(40);
    await t.tap(mark);
    await t.pumpAndSettle();
    expect(find.text('切换或管理账本'), findsNothing);
    expect(find.text('家庭账本'), findsOneWidget);
  });

  testWidgets('每套外观下账本标识都保持桌面图标的原色', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 640);
    addTearDown(t.view.reset);
    for (final mode in [
      Appearance.system,
      Appearance.cartoon,
      Appearance.mint,
      Appearance.midnight,
      Appearance.coast,
      Appearance.receipt,
    ]) {
      final store = LedgerStore.memory();
      await store.appearance.select(mode);
      await t.pumpWidget(LedgerApp(store: store));
      await t.pumpAndSettle();
      final mark = find.byWidgetPredicate(
        (w) =>
            w is SvgPicture &&
            w.bytesLoader == const SvgAssetLoader('assets/porcelain-book.svg'),
      );
      expect(mark, findsOneWidget, reason: mode.name);
      final image = t.widget<SvgPicture>(mark);
      expect(image.colorFilter, isNull, reason: mode.name);
      expect(image.excludeFromSemantics, isTrue, reason: mode.name);
      expect(t.getSize(mark), const Size.square(34), reason: mode.name);
      await t.pumpWidget(const SizedBox());
      store.dispose();
    }
  });

  testWidgets('白瓷记账页仅保存键使用图标蓝，切到深色沿用夜间操作色', (t) async {
    await launch(t);
    await tap(t, '记一笔');
    Color? keyColor(String key) =>
        t.widget<Panel>(find.widgetWithText(Panel, key).first).color;
    expect(keyColor('返回'), pale);
    await tap(t, '8');
    expect(keyColor('保存'), launcherBlue);
    expect(t.widget<Text>(find.text('保存')).style?.color, Colors.white);
    for (final key in [
      '1',
      '2',
      '3',
      '4',
      '5',
      '6',
      '7',
      '9',
      '.',
      '0',
      '清零',
      '+',
      '−',
    ]) {
      expect(keyColor(key), isNot(launcherBlue), reason: key);
    }
    await tap(t, '+');
    expect(keyColor('='), blue);
    await tap(t, '1');
    await tap(t, '=');
    expect(keyColor('保存'), launcherBlue);
    final blues = t
        .widgetList<Panel>(
          find.descendant(
            of: find.byType(EntryPage),
            matching: find.byType(Panel),
          ),
        )
        .where((p) => p.color == launcherBlue);
    expect(blues.length, 1, reason: '记账页只有保存键使用图标蓝');
    await brightness(t, Brightness.dark);
    expect(keyColor('保存'), night.action);
    expect(t.widget<Text>(find.text('保存')).style?.color, night.onAction);
    final levels = [
      night.onAction.computeLuminance(),
      night.action.computeLuminance(),
    ]..sort();
    expect(
      (levels.last + .05) / (levels.first + .05),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('默认跟随系统，明暗切换不改变原版首页布局和底栏', (t) async {
    await launch(t);
    expect(theme(t).scaffoldBackgroundColor, canvas);
    checkEntry(t, launcherBlue, Colors.white);
    expect(
      1.05 / (launcherBlue.computeLuminance() + .05),
      greaterThanOrEqualTo(4.5),
    );
    final items = [find.text('家庭账本'), find.text('记一笔'), find.text('设置')];
    final locations = items.map(t.getRect).toList();
    await brightness(t, Brightness.dark);
    expect(theme(t).brightness, Brightness.dark);
    expect(theme(t).scaffoldBackgroundColor, const Color(0xff101417));
    checkEntry(t, night.action, night.onAction);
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
    checkEntry(t, cartoon.action, cartoon.onAction);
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

  testWidgets('320×568 可选四款交互主题，系统明暗变化后仍保持选中与文字对比度', (t) async {
    const presets = [
      ('薄荷留白', 0xfff4f9f6, 0xff06694a, Brightness.light),
      ('午夜节拍', 0xff101110, 0xffc1f963, Brightness.dark),
      ('蓝调海岸', 0xfff0f6fc, 0xff0655bd, Brightness.light),
      ('周末小票', 0xffe9e8e3, 0xffae331f, Brightness.light),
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
      final entry = find.byKey(const ValueKey('studio-nav-2'));
      expect(t.widget<Material>(entry).color, colors.action);
      expect(t.widget<Text>(find.text('记一笔')).style?.color, colors.onAction);
      final icon = find.descendant(
        of: entry,
        matching: find.byType(StudioIcon),
      );
      expect(t.widget<StudioIcon>(icon).name, 'add');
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
