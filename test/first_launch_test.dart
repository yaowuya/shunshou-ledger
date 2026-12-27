import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/backup.dart';
import 'package:shunshou_ledger/data/local/backup_files.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

import 'legacy_fixture.dart';

void main() {
  final now = DateTime(2027, 1, 1, 10, 30);
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  late Directory dir;
  late File file;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('shunshou-start-');
    file = File('${dir.path}/ledger.json');
    addTearDown(() => dir.delete(recursive: true));
  });
  Future<void> writeOld(List<Book> books) async {
    await file.writeAsString(
      jsonEncode({
        'version': 1,
        'active': books.last.id,
        'books': books.map((b) => b.toJson()).toList(),
      }),
    );
  }

  test('首次安装及重启只创建一个空账本，分类可用，未设置预算', () async {
    final store = await LedgerStore.open(dir, now: now);
    expect(store.books.single.name, '家庭账本');
    expect(store.book.id, isNot('demo'));
    expect(store.book.created, now);
    expect(store.book.rows, isEmpty);
    expect(store.book.budget, 0);
    expect(store.book.leaves.length, 144);
    expect(await file.readAsString(), isNot(contains('sample-')));
    final opened = await LedgerStore.open(dir);
    expect(opened.book.toJson(), store.book.toJson());
    await opened.create('旅行');
    expect(opened.book.rows, isEmpty);
    expect(opened.book.budget, 0);
  });
  test('旧版跨年安装的六笔默认流水升级后不再出现', () async {
    final old = legacyBook(now);
    await writeOld([old]);
    final store = await LedgerStore.open(dir);
    expect(store.book.rows, isEmpty);
    expect(store.book.id, old.id);
    expect(store.book.budget, old.budget);
    final backups = await BackupFiles.history(dir, store.book);
    expect(
      Backup.preview(
        store.book,
        await backups.single.readAsBytes(),
      ).replaced.toJson(),
      old.toJson(),
    );
    expect((await LedgerStore.open(dir)).book.rows, isEmpty);
    expect(await BackupFiles.history(dir, store.book), hasLength(1));
    // 升级后的显式恢复不能在下一次启动被再次清理。
    await store.replace(old, expected: store.book);
    expect((await LedgerStore.open(dir)).book.rows.length, 6);
  });
  test('升级保护混合账本的用户流水、改过的示例、分类顺序、预算和其他账本', () async {
    final old = legacyBook(now);
    final original = old.rows.first;
    final edited = Tx.fromJson({...original.toJson(), 'note': '换成了自己的记录'});
    final same = Tx.fromJson({...original.toJson(), 'id': 'my-id'});
    final changedDate = Tx.fromJson({
      ...old.rows[1].toJson(),
      'date': wallStamp(now),
    });
    final mixed = old.copyWith(
      categories: old.categories.reversed.toList(),
      budget: 480000,
      rows: [edited, same, changedDate, ...old.rows.skip(2)],
    );
    final other = Book(
      id: 'work',
      name: '出差',
      created: old.created,
      categories: old.categories,
      rows: [original],
      budget: 700000,
    );
    await writeOld([mixed, other]);
    final s = await LedgerStore.open(dir);
    expect(s.book.toJson(), other.toJson());
    await s.select(mixed.id);
    expect(
      s.book.toJson(),
      mixed.copyWith(rows: [edited, same, changedDate]).toJson(),
    );
    expect((await LedgerStore.open(dir)).book.toJson(), s.book.toJson());
  });
  test('旧版部分删除或编辑后只移除逐项匹配的原始流水', () async {
    final b = legacyBook(now);
    final rows = [
      Tx.fromJson({...b.rows[0].toJson(), 'cents': 42}),
      Tx.fromJson({...b.rows[1].toJson(), 'categoryId': b.rows[0].categoryId}),
      Tx.fromJson({...b.rows[2].toJson(), 'conflictOf': 'other'}),
      Tx.fromJson({...b.rows[3].toJson(), 'id': 'sample-user'}),
    ];
    await writeOld([
      b.copyWith(rows: [...rows, b.rows.last]),
    ]);
    final upgraded = await LedgerStore.open(dir);
    expect(upgraded.book.toJson(), b.copyWith(rows: rows).toJson());
  });
  test('升级快照无法写入时保持旧文件完整', () async {
    final old = legacyBook(now);
    await writeOld([old]);
    final before = await file.readAsBytes();
    final key = utf8
        .encode(old.id)
        .map((v) => v.toRadixString(16).padLeft(2, '0'))
        .join();
    await File('${dir.path}/backups-$key').writeAsString('occupied');
    await expectLater(
      LedgerStore.open(dir),
      throwsA(isA<FileSystemException>()),
    );
    expect(await file.readAsBytes(), before);
  });
  test('旧版未更改的数据清空后可记新账，再删到零笔并重启不会重添', () async {
    await writeOld([legacyBook(now)]);
    final s = await LedgerStore.open(dir);
    final tx = Tx(
      id: 'real',
      categoryId: s.book.leaves.first.id,
      income: false,
      cents: 1250,
      date: now,
    );
    await s.save(tx);
    await s.delete(tx.id);
    final reopened = await LedgerStore.open(dir);
    expect(reopened.book.rows, isEmpty);
    expect(await BackupFiles.history(dir, reopened.book), hasLength(1));
  });
  test('未识别的版本不能覆盖原账本', () async {
    const input = '{"version":99,"books":[]}';
    await file.writeAsString(input);
    await expectLater(LedgerStore.open(dir), throwsFormatException);
    expect(await file.readAsString(), input);
  });
}
