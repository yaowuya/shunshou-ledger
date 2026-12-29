import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

// 只记录编码所在的 isolate，仍然走真实的序列化、文件替换和重启读取。
class _ObservedTx extends Tx {
  _ObservedTx(this.events)
    : super(
        id: 'observed',
        categoryId: 'group0.0',
        income: false,
        date: DateTime(2026, 1, 2),
        cents: 30,
        note: '记录',
      );
  final SendPort events;

  @override
  Json toJson() {
    events.send(Isolate.current.controlPort);
    return super.toJson();
  }
}

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  test('大账本在后台编码，串行替换保留所有账本，写失败不发布', () async {
    final directory = await Directory.systemTemp.createTemp('ledger-large-');
    addTearDown(() => directory.delete(recursive: true));
    final store = await LedgerStore.open(directory);
    final events = ReceivePort();
    addTearDown(events.close);
    final encodedBy = events.first;
    final original = store.book;
    final items = <Tx>[
      _ObservedTx(events.sendPort),
      for (var n = 0; n < 4000; n++)
        Tx(
          id: 'row$n',
          categoryId: 'group0.1',
          income: false,
          date: DateTime(2026, 1, 1, 0, n),
          cents: n + 1,
        ),
    ];
    await store.replace(original.copyWith(rows: items), expected: original);
    expect(await encodedBy, isNot(Isolate.current.controlPort));
    // 强制生成只读索引，防止存储路径意外带上派生字段。
    expect(store.book.rowsByTime, hasLength(items.length));
    expect(store.book.usageCount('group0'), items.length);
    final previous = store.book;
    final blocker = await Directory('${directory.path}/ledger.json.new')
        .create();
    await expectLater(
      store.delete('observed'),
      throwsA(isA<FileSystemException>()),
    );
    expect(store.book, same(previous));
    await blocker.delete();
    await Future.wait([store.setBudget(10000), store.create('第二本')]);
    final data = jsonDecode(
      await File('${directory.path}/ledger.json').readAsString(),
    );
    expect(data['version'], 2);
    expect(data['books'][0], previous.copyWith(budget: 10000).toJson());
    final reopened = await LedgerStore.open(directory);
    expect(reopened.book.name, '第二本');
    expect(reopened.books.first.rows.first.note, '记录');
    expect(reopened.books.first.rows, hasLength(items.length));
  });
}
