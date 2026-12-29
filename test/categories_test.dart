import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/presentation/categories/categories_page.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  testWidgets('分类管理支持上下排序、已用保护、切换收支与新增子类', (t) async {
    final store = LedgerStore.memory();
    final used = store.book.leaves.firstWhere((c) => c.name == '日常用品');
    await store.save(
      Tx(
        id: 'used',
        categoryId: used.id,
        income: false,
        cents: 200,
        date: DateTime.now(),
      ),
    );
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
    final cancel = t.widget<Text>(find.text('取消'));
    final save = t.widget<Text>(find.text('保存'));
    expect(cancel.style?.fontSize, 14);
    expect(save.style?.fontSize, 14);
    expect(t.getCenter(find.text('取消')).dy, t.getCenter(find.text('保存')).dy);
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
    await t.tap(find.text('出勤奖'));
    await t.pumpAndSettle();
    await t.tap(find.text('删除分类'));
    await t.pumpAndSettle();
    expect(find.text('删除后无法撤销。'), findsOneWidget);
    await t.tap(find.text('确认删除'));
    await t.pumpAndSettle();
    expect(store.book.leaves.any((e) => e.name == '出勤奖'), isFalse);
  });
}
