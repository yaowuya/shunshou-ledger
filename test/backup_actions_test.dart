import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/application/backup_actions.dart';
import 'package:shunshou_ledger/application/backup_controller.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/domain/ledger.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  late Directory root;
  late LedgerStore store;
  late BackupActions actions;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('snapshot-actions-');
    store = await LedgerStore.open(root);
    await store.setBudget(20000);
    actions = BackupActions(store);
  });
  tearDown(() async {
    store.dispose();
    await root.delete(recursive: true);
  });

  test('自动记录可恢复；先保护完整旧版，重开后两个版本都可读', () async {
    final controller = BackupController(root);
    addTearDown(controller.dispose);
    await controller.onOpen(store.books, DateTime(2026, 10, 8));
    final daily = controller.snapshots(store.book).single;
    await store.setBudget(30000);
    final plan = await actions.preview(daily);
    expect(plan.expected, same(store.book));
    expect(plan.plan.replaced.budget, 20000);
    await actions.apply(plan, replace: true);
    final reopened = await LedgerStore.open(root);
    addTearDown(reopened.dispose);
    expect(reopened.book.budget, 20000);
    final protected = (await actions.history()).single;
    expect((await actions.preview(protected)).plan.replaced.budget, 30000);
    expect((await actions.preview(daily)).plan.replaced.budget, 20000);
  });

  test('切换账本后不能保存旧导出草稿或应用过期预览', () async {
    final draft = BackupDraft(store.book, csv: false);
    final saved = await actions.save(draft: draft);
    final plan = await actions.preview(saved);
    await store.create('另一本');
    await expectLater(actions.save(draft: draft), throwsFormatException);
    for (final replace in [false, true]) {
      await expectLater(
        actions.apply(plan, replace: replace),
        throwsFormatException,
      );
    }
    expect(store.book.budget, 0);
    expect(await actions.history(), isEmpty);
  });

  test('拿到旧账本的本地快照引用后切换账本，禁止跨账本读取', () async {
    final saved = await actions.save();
    await store.create('另一本');
    await expectLater(actions.preview(saved), throwsFormatException);
    expect(store.book.budget, 0);
  });
}
