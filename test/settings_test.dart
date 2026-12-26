import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/settings.dart';
import 'package:shunshou_ledger/ledger.dart';
import 'package:shunshou_ledger/store.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  testWidgets('新建账本和预算输入校验，备份格式与范围切换', (t) async {
    final store = LedgerStore.memory();
    t.view.physicalSize = const Size(390, 850);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: store,
            builder: (_, _) => SettingsPage(
              key: ValueKey(store.book.id),
              store: store,
              onHome: () {},
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String s) async {
      await t.tap(find.text(s).hitTestable().first);
      await t.pumpAndSettle();
    }

    await tap('家庭账本');
    await t.enterText(find.byType(TextField).last, '项目收支');
    await tap('新建');
    expect(store.book.name, '项目收支');
    expect(store.book.rows, isEmpty);
    await tap('月度支出预算');
    await t.enterText(find.byType(TextField).last, '99');
    await tap('保存预算');
    expect(store.book.budget, 1000000);
    expect(find.textContaining('至少'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '1280.55');
    await tap('保存预算');
    expect(store.book.budget, 128055);
    await tap('生成本地备份');
    await tap('CSV 账单明细');
    expect(find.textContaining('.csv'), findsOneWidget);
    await tap('取消');
    expect(find.textContaining('重置本地演示数据'), findsNothing);
    await t.pump(const Duration(seconds: 2));
  });
}
