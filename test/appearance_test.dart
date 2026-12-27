import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/application/appearance.dart';
import 'package:shunshou_ledger/domain/backup.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  late Directory temp;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ledger-appearance-');
    addTearDown(() => temp.delete(recursive: true));
  });

  test('主题跨账本保留，不改账本文件、备份和导入预览', () async {
    final store = await LedgerStore.open(temp);
    expect(store.appearance.value, Appearance.system);
    final first = store.book.id;
    await store.create('出差');
    await store.setBudget(66600);
    final current = store.book;
    final file = File('${temp.path}/ledger.json');
    final original = await file.readAsBytes();
    final backup = Backup.encode(current, csv: false);
    final plan = Backup.preview(current, backup);
    await store.appearance.select(Appearance.cartoon);
    expect(store.book, same(current));
    expect(await file.readAsBytes(), original);
    expect(Backup.encode(store.book, csv: false), backup);
    await store.replace(plan.replaced, expected: current);
    await store.select(first);
    final after = await LedgerStore.open(temp);
    expect(after.appearance.value, Appearance.cartoon);
    expect(after.book.id, first);
    expect(after.books.last.budget, 66600);
    await after.appearance.select(Appearance.system);
    expect((await LedgerStore.open(temp)).appearance.value, Appearance.system);
  });

  test('四款新配色以独立名称保存在本机，重新打开后恢复原选择', () async {
    final preference = await AppearancePreference.open(temp);
    final file = File('${temp.path}/appearance.txt');
    for (final name in ['mint', 'midnight', 'coast', 'receipt']) {
      expect(Appearance.values.map((mode) => mode.name), contains(name));
      final mode = Appearance.values.byName(name);
      await preference.select(mode);
      expect(await file.readAsString(), name);
      expect((await AppearancePreference.open(temp)).value, mode);
    }
  });

  test('主题文件异常不阻塞账本，失败不发布，连续请求按顺序保留最后的选择', () async {
    final store = await LedgerStore.open(temp);
    await store.setBudget(25000);
    final prefs = File('${temp.path}/appearance.txt');
    await prefs.writeAsBytes([0xff, 0xfe]);
    final opened = await LedgerStore.open(temp);
    expect(opened.appearance.value, Appearance.system);
    expect(opened.book.budget, 25000);
    final blocker = await Directory('${prefs.path}.new').create();
    await expectLater(
      opened.appearance.select(Appearance.cartoon),
      throwsA(isA<FileSystemException>()),
    );
    expect(opened.appearance.value, Appearance.system);
    await blocker.delete();
    await Future.wait([
      opened.appearance.select(Appearance.cartoon),
      opened.appearance.select(Appearance.system),
    ]);
    expect((await LedgerStore.open(temp)).appearance.value, Appearance.system);
    await prefs.writeAsString('unsupported');
    expect((await LedgerStore.open(temp)).appearance.value, Appearance.system);
  });
}
