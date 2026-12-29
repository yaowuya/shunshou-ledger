import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/presentation/entry/entry_page.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  final bill = Tx(
    id: 'duplicate',
    categoryId: 'group0.2',
    income: false,
    cents: 12345,
    date: DateTime(2026, 12, 24, 20, 21, 55, 765),
    note: '确认的原备注',
    conflictOf: 'source',
  );

  test('删除和恢复写入磁盘，失败后能重试，重启仍保留时间与冲突来源', () async {
    final dir = await Directory.systemTemp.createTemp('receipt-check-');
    addTearDown(() => dir.delete(recursive: true));
    final store = await LedgerStore.open(dir);
    final id = store.book.id;
    await store.save(bill);
    await store.delete(bill.id, bookId: id, expected: bill);
    expect((await LedgerStore.open(dir)).book.rows, isEmpty);
    final blocked = await Directory('${dir.path}/ledger.json.new').create();
    await expectLater(
      store.restoreDeleted(bill, bookId: id),
      throwsA(isA<FileSystemException>()),
    );
    expect(store.book.rows, isEmpty);
    await blocked.delete();
    await store.restoreDeleted(bill, bookId: id);
    expect(
      (await LedgerStore.open(dir)).book.rows.single.toJson(),
      bill.toJson(),
    );
  });

  test('删除与撤销在排队执行时核实账单，不能误删、覆盖或换本恢复', () async {
    final store = LedgerStore.memory();
    final id = store.book.id;
    final newer = Tx.fromJson({...bill.toJson(), 'cents': 1888});
    await store.save(bill);
    final save = store.save(newer);
    final stale = store.delete(bill.id, bookId: id, expected: bill);
    await save;
    await expectLater(stale, throwsFormatException);
    expect(store.book.rows.single, same(newer));
    await store.delete(newer.id, bookId: id, expected: newer);
    final restore = store.restoreDeleted(newer, bookId: id);
    final duplicate = store.restoreDeleted(bill, bookId: id);
    await restore;
    await expectLater(duplicate, throwsFormatException);
    expect(store.book.rows.single, same(newer));
    await store.delete(newer.id, bookId: id, expected: newer);
    final change = store.create('旅行');
    final wrongBook = store.restoreDeleted(newer, bookId: id);
    await change;
    await expectLater(wrongBook, throwsFormatException);
    expect(store.books.every((b) => b.rows.isEmpty), isTrue);
  });

  testWidgets('撤销只恢复最后删除的一笔，不打断正在录入的草稿', (t) async {
    final store = LedgerStore.memory();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 616);
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: EntryPage(store: store)));
    await t.pumpAndSettle();
    Future<void> tap(Finder finder) async {
      await t.tap(finder.hitTestable());
      await t.pumpAndSettle();
    }

    final amount = find.byKey(const ValueKey('entry-amount'));
    for (final name in ['早餐', '地铁']) {
      await tap(
        find.descendant(of: find.byType(GridView), matching: find.text(name)),
      );
      await t.enterText(amount, '8.25');
      await t.pumpAndSettle();
      await tap(find.text('保存'));
    }
    final breakfast = store.book.rows.last;
    await t.enterText(amount, '17+3');
    for (final name in ['地铁', '早餐']) {
      await tap(find.byTooltip('更多操作，$name'));
      await tap(find.text('删除这笔账单'));
      await tap(find.text('确认删除'));
    }
    expect(store.book.rows, isEmpty);
    await tap(find.text('撤销'));
    expect(store.book.rows.single.toJson(), breakfast.toJson());
    expect(t.widget<TextField>(amount).controller!.text, '17+3');
    expect(find.text('撤销'), findsNothing);
    await t.pump(const Duration(seconds: 2));
  });
}
