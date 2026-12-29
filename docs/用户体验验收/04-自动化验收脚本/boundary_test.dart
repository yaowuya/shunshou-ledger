import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/backup.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  test('只改本地版本字段也要拒绝且保留文件', () async {
    final dir = await Directory.systemTemp.createTemp('uat-version-');
    addTearDown(() => dir.delete(recursive: true));
    final store = await LedgerStore.open(dir);
    await store.setBudget(10000);
    final file = File('${dir.path}/ledger.json');
    final data = jsonDecode(await file.readAsString()) as Json;
    data['version'] = 99;
    final text = jsonEncode(data);
    await file.writeAsString(text);
    await expectLater(LedgerStore.open(dir), throwsFormatException);
    expect(await file.readAsString(), text);
  });

  for (final csv in [false, true]) {
    test('冲突账单经${csv ? 'CSV' : 'JSON'}恢复后重导原文件', () {
      final book = Book.empty('测试');
      final tx = Tx(
        id: 'txn-1',
        categoryId: 'group0.0',
        income: false,
        cents: 800,
        date: DateTime(2026, 1, 2, 7, 30),
      );
      final original = book.copyWith(rows: [tx]);
      final second = book.copyWith(
        rows: [
          Tx.fromJson({...tx.toJson(), 'cents': 900}),
        ],
      );
      final incoming = Backup.encode(second, csv: csv);
      final both = Backup.preview(original, incoming).merged;
      expect(both.rows, hasLength(2));
      expect(Backup.preview(both, incoming).added, 0);
      final restored = Backup.preview(
        Book.empty('新账本'),
        Backup.encode(both, csv: csv),
      ).replaced;
      expect(restored.rows.total(false), 1700);
      final repeated = Backup.preview(restored, incoming);
      expect(
        [
          repeated.added,
          repeated.duplicates,
          repeated.merged.rows.total(false),
        ],
        [0, 1, 1700],
        reason: '同一份 9 元源文件再次合并，不应把 17 元变为 26 元',
      );
    });
  }

  Future<LedgerStore> start(WidgetTester t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = LedgerStore.memory();
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
    await t.tap(find.text('记一笔'));
    await t.pumpAndSettle();
    return store;
  }

  final field = find.byKey(const ValueKey('entry-amount'));
  testWidgets('两行数字不能拼成另一笔金额', (t) async {
    final store = await start(t);
    await t.tap(field);
    await t.pumpAndSettle();
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => switch (call.method) {
        'Clipboard.getData' => {'text': '12\n34'},
        'Clipboard.hasStrings' => {'value': true},
        _ => null,
      },
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await t
        .state<EditableTextState>(find.byType(EditableText))
        .pasteText(SelectionChangedCause.toolbar);
    await t.pumpAndSettle();
    expect(store.book.rows, isEmpty);
    final amount = t.widget<TextField>(field).controller!.text;
    expect(amount, isEmpty, reason: '粘贴两行不同金额应拒绝，不应静默拼接成 $amount');
  });
  testWidgets('可见计数内的备注应当能保存', (t) async {
    final store = await start(t);
    final note = '𠮷' * 1001;
    for (final step in ['3', '备注']) {
      await t.tap(find.text(step).hitTestable().last);
      await t.pumpAndSettle();
    }
    await t.enterText(find.byKey(const ValueKey('entry-note')), note);
    await t.pumpAndSettle();
    expect(find.text('1001/2000'), findsOneWidget);
    for (final step in ['完成', '保存']) {
      await t.tap(find.text(step).hitTestable().last);
      await t.pumpAndSettle();
    }
    final rejected = find.text('账单金额、日期、备注或编号无效').evaluate().isNotEmpty;
    await t.pump(const Duration(seconds: 2));
    expect(store.book.rows.map((e) => e.note == note), [
      true,
    ], reason: '输入框计数未超限，保存却被拒绝=$rejected');
  });
}
