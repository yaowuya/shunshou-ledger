import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/ledger.dart';
import 'package:shunshou_ledger/categories.dart';
import 'package:shunshou_ledger/store.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  testWidgets('分类管理支持上下排序、已用保护、切换收支与新增子类', (t) async {
    final store = LedgerStore.memory();
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: CategoriesPage(store: store)));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('下移大类').first);
    await t.pumpAndSettle();
    expect(store.book.groups(false).first.name, '生活开支');
    await t.tap(find.text('日常用品'));
    await t.pumpAndSettle();
    expect(find.textContaining('无法删除'), findsOneWidget);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    await t.tap(find.text('收入'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('新增子类').first);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '出勤奖');
    await t.tap(find.text('保存'));
    await t.pumpAndSettle();
    expect(
      store.book.leaves.where((e) => e.income && e.name == '出勤奖'),
      hasLength(1),
    );
  });
}
