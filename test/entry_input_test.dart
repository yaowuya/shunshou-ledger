import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  final amount = find.descendant(
    of: find.byType(EntryPage),
    matching: find.byType(TextField),
  );
  final note = find.descendant(
    of: find.byType(Dialog),
    matching: find.byType(TextField),
  );
  Future<void> open(WidgetTester t, {Size size = const Size(360, 616)}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    store = LedgerStore.memory();
    await t.pumpWidget(MaterialApp(home: EntryPage(store: store)));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final target = find.text(label).hitTestable();
    await t.tap(target.last);
    await t.pumpAndSettle();
  }

  testWidgets('点击金额直接显示光标，光标和选区同时作用于内置键盘', (t) async {
    await open(t);
    expect(amount, findsOneWidget);
    await t.tap(amount);
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(Dialog), findsNothing);
    expect(
      t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    expect(find.text('常用 · 12'), findsOneWidget);
    final controller = t.widget<TextField>(amount).controller!;
    await t.enterText(amount, '13.45');
    controller.selection = const TextSelection.collapsed(offset: 1);
    await tap(t, '2');
    expect(controller.text, '123.45');
    expect(controller.selection.extentOffset, 2);
    controller.selection = const TextSelection(baseOffset: 1, extentOffset: 3);
    await tap(t, '9');
    expect(controller.text, '19.45');
    await t.tap(find.byIcon(Icons.backspace_outlined));
    await t.pumpAndSettle();
    expect(controller.text, '1.45');
    await tap(t, '保存');
    expect(store.book.rows.single.cents, 145);
    expect(controller.text, isEmpty);
    await t.pump(const Duration(seconds: 2));
  });
  testWidgets('冷启动首个金额框可用硬件键，编辑备注后不重复输入', (t) async {
    await open(t);
    await t.tap(amount);
    await t.pumpAndSettle();
    final controller = t.widget<TextField>(amount).controller!;
    Future<void> typeKey(LogicalKeyboardKey key, String char) async {
      await t.sendKeyEvent(key, character: char);
      await t.pump();
    }

    await typeKey(LogicalKeyboardKey.digit8, '8');
    await typeKey(LogicalKeyboardKey.numpad8, '8');
    expect(controller.text, '88');
    await typeKey(LogicalKeyboardKey.period, '.');
    await typeKey(LogicalKeyboardKey.digit5, '5');
    await typeKey(LogicalKeyboardKey.numpadAdd, '+');
    await typeKey(LogicalKeyboardKey.digit1, '1');
    await typeKey(LogicalKeyboardKey.equal, '=');
    expect(controller.text, '89.50');
    await tap(t, '备注');
    await t.enterText(note, '测试');
    await typeKey(LogicalKeyboardKey.digit4, '4');
    expect(controller.text, '89.50');
    await tap(t, '完成');
    await t.tap(amount);
    await t.pumpAndSettle();
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 2);
    await typeKey(LogicalKeyboardKey.numpad2, '2');
    expect(controller.text, '2.50');
    await t.sendKeyEvent(LogicalKeyboardKey.backspace);
    await t.pumpAndSettle();
    expect(controller.text, '0.50');
    await typeKey(LogicalKeyboardKey.digit3, '3');
    expect(controller.text, '3.50');
  });
  testWidgets('修改选中的运算符时保留左右金额，按等号才计算', (t) async {
    await open(t);
    await t.enterText(amount, '12+3');
    final controller = t.widget<TextField>(amount).controller!;
    controller.selection = const TextSelection(baseOffset: 2, extentOffset: 3);
    await t.sendKeyEvent(LogicalKeyboardKey.minus, character: '-');
    await t.pumpAndSettle();
    expect(controller.text, '12-3');
    await tap(t, '=');
    expect(controller.text, '9.00');
  });
  testWidgets('直接输入支持两位小数、加减和粘贴，非法内容不能覆盖有效金额', (t) async {
    await open(t, size: const Size(320, 568));
    expect(amount, findsOneWidget);
    final controller = t.widget<TextField>(amount).controller!;
    Future<void> type(String value) async {
      await t.enterText(amount, value);
      await t.pumpAndSettle();
    }

    await type('0.25');
    for (final bad in [
      '0.251',
      '1.0.3',
      '-5',
      '12a3',
      '1234567890',
      '12+5-3',
    ]) {
      await type(bad);
      expect(controller.text, '0.25');
    }
    await type('12.50−.25');
    expect(controller.text, '12.50-0.25');
    await tap(t, '=');
    expect(controller.text, '12.25');
    await tap(t, '+');
    await tap(t, '1');
    await tap(t, '=');
    expect(controller.text, '13.25');
    await tap(t, '清零');
    expect(controller.text, isEmpty);
    await type('999999999.99+999999999.99');
    expect(find.text('=').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
    await tap(t, '清零');
    await type('.8');
    await tap(t, '保存');
    expect(store.book.rows.single.cents, 80);
    await t.pump(const Duration(seconds: 2));
  });
  testWidgets('金额框拒绝多行粘贴，保留原值和选区，合法单行仍能替换', (t) async {
    await open(t);
    await t.enterText(amount, '18.50');
    await t.pumpAndSettle();
    final controller = t.widget<TextField>(amount).controller!;
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 2);
    final original = controller.value;
    final messenger = t.binding.defaultBinaryMessenger;
    var clipboard = '';
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': clipboard};
      if (call.method == 'Clipboard.hasStrings') return {'value': true};
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final editor = t.state<EditableTextState>(find.byType(EditableText));
    for (final text in ['12\n34', '12\r\n34', '12\r34', '12\n', '\n12']) {
      clipboard = text;
      await editor.pasteText(SelectionChangedCause.toolbar);
      await t.pumpAndSettle();
      expect(controller.value, original, reason: '拒绝整次粘贴，不得拼接、截断或移动光标');
    }
    clipboard = '25';
    await editor.pasteText(SelectionChangedCause.keyboard);
    await t.pumpAndSettle();
    expect(controller.text, '25.50');
    expect(store.book.rows, isEmpty);
  });

  testWidgets('最长金额算式在窄屏仍沿单行排版', (t) async {
    await open(t, size: const Size(320, 568));
    const expression = '999999999.99+999999999.99';
    await t.enterText(amount, expression);
    await t.pumpAndSettle();
    final editor = t.state<EditableTextState>(find.byType(EditableText));
    final render = editor.renderEditable;
    final start = render.getLocalRectForCaret(const TextPosition(offset: 0));
    final end = render.getLocalRectForCaret(
      const TextPosition(offset: expression.length),
    );
    expect(end.top, closeTo(start.top, 1));
    expect(end.left, greaterThan(start.left));
    expect(find.text('=').hitTestable(), findsOneWidget);
  });

  for (final replace in [true, false]) {
    testWidgets(replace ? '零开头切换运算符后仍须求值，不得保存正数' : '直接零减五求值不产生账单', (t) async {
      await open(t);
      for (final key in ['0', if (replace) '+', '−', '5']) {
        await tap(t, key);
      }
      final controller = t.widget<TextField>(amount).controller!;
      expect(controller.text, matches(r'^0(?:\.00)?-5$'));
      expect(find.text('保存'), findsNothing);
      await tap(t, '=');
      expect(find.text('返回').hitTestable(), findsOneWidget);
      expect(controller.text, isEmpty);
      expect(store.book.rows, isEmpty);
    });
  }

  testWidgets('备注弹窗在屏幕及键盘以上的可见区域居中，取消不改变原金额和备注', (t) async {
    await open(t);
    await tap(t, '备注');
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(Dialog), findsOneWidget);
    expect(note, findsOneWidget);
    final card = find
        .descendant(of: find.byType(Dialog), matching: find.byType(Panel))
        .first;
    expect(t.getCenter(card).dx, closeTo(180, 1));
    expect(t.getCenter(card).dy, closeTo(308, 1));
    expect(t.widget<Panel>(card).radius, 26);
    t.view.viewInsets = const FakeViewPadding(bottom: 280);
    await t.pumpAndSettle();
    expect(t.getCenter(card).dy, closeTo(168, 1));
    expect(find.text('完成').hitTestable(), findsOneWidget);
    expect(t.getBottomLeft(card).dy, lessThanOrEqualTo(336));
    await t.enterText(note, '原备注');
    await tap(t, '完成');
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    await t.enterText(amount, '35.50');
    await t.pumpAndSettle();
    await tap(t, '已备注');
    await t.enterText(note, '临时文字');
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(t.widget<TextField>(amount).controller!.text, '35.50');
    await tap(t, '保存');
    expect(store.book.rows.single.note, '原备注');
    await t.pump(const Duration(seconds: 2));
  });
}
