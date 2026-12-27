import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/presentation/entry/entry_page.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  testWidgets('点金额直接输入、写备注、补记昨天、队列回填及确认删除', (t) async {
    final store = LedgerStore.memory();
    t.view.physicalSize = const Size(360, 602);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: EntryPage(store: store)));
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      await t.tap(find.text(label).hitTestable().first);
      await t.pumpAndSettle();
    }

    await t.tap(
      find.descendant(of: find.byType(GridView), matching: find.text('早餐')),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('entry-amount')));
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(Dialog), findsNothing);
    final amount = find.descendant(
      of: find.byType(EntryPage),
      matching: find.byType(TextField),
    );
    expect(amount, findsOneWidget);
    await t.enterText(amount, '580.12');
    await t.pumpAndSettle();
    expect(find.text('保存').hitTestable(), findsOneWidget);
    await tap('备注');
    final noteField = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await t.enterText(noteField, '备注：早餐');
    await tap('完成');
    await t.pumpAndSettle();
    await tap('昨天');
    await tap('保存');
    final tx = store.book.rows.first;
    expect(tx.note, '备注：早餐');
    expect(tx.cents, 58012);
    final now = DateTime.now();
    expect(day(tx.date), DateTime(now.year, now.month, now.day - 1));
    await tap('¥580.12');
    await tap('9');
    await tap('保存');
    expect(store.book.rows.single.note, '备注：早餐');
    expect(store.book.rows.first.cents, 900);
    await t.tap(find.byTooltip('更多操作，早餐'));
    await t.pumpAndSettle();
    await tap('删除这笔账单');
    final confirmation = find.byType(Dialog);
    expect(confirmation, findsOneWidget);
    expect(
      find.descendant(of: confirmation, matching: find.textContaining('早餐')),
      findsWidgets,
    );
    final price = find.descendant(
      of: confirmation,
      matching: find.text('¥9.00'),
    );
    expect(price, findsOneWidget);
    // 金额与下方主按钮的右边缘相差明细卡的内边距。
    final action = find
        .ancestor(of: find.text('确认删除'), matching: find.byType(InkWell))
        .first;
    expect(t.getTopRight(action).dx - t.getTopRight(price).dx, closeTo(12, 1));
    await tap('取消');
    expect(store.book.rows.single.cents, 900);
    await t.tap(find.byTooltip('更多操作，早餐'));
    await t.pumpAndSettle();
    await tap('删除这笔账单');
    await tap('确认删除');
    expect(store.book.rows, isEmpty);
    await t.pump(const Duration(seconds: 2));
  });
}
