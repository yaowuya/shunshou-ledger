import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/entry.dart';
import 'package:shunshou_ledger/ledger.dart';
import 'package:shunshou_ledger/store.dart';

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

    await tap('0.00');
    expect(find.text('输入金额'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '580.12');
    await tap('确定');
    await t.enterText(find.byType(TextField).first, '备注：早餐');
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
    expect(store.book.rows.length, 7);
    expect(store.book.rows.first.cents, 900);
    await t.tap(find.byTooltip('删除早餐'));
    await t.pumpAndSettle();
    await tap('确认删除');
    expect(store.book.rows.length, 6);
    await t.pump(const Duration(seconds: 2));
  });
}
