import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/presentation/settings/book_controls.dart';
import 'package:shunshou_ledger/presentation/settings/settings_page.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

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

    expect(find.text('重置本地演示数据'), findsNothing);
    await tap('家庭账本');
    expect(find.textContaining('示例账本'), findsNothing);
    await t.enterText(find.byType(TextField).last, '项目收支');
    await tap('新建');
    expect(store.book.name, '项目收支');
    expect(store.book.rows, isEmpty);
    await tap('月度支出预算');
    await t.enterText(find.byType(TextField).last, '99');
    await tap('保存预算');
    expect(store.book.budget, 0);
    expect(find.textContaining('至少'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '1280.55');
    await tap('保存预算');
    expect(store.book.budget, 128055);
    await store.save(
      Tx(
        id: 'test',
        categoryId: store.book.leaves.first.id,
        income: false,
        cents: 144,
        date: DateTime(DateTime.now().year - 1, 12, 25),
      ),
    );
    await t.pumpAndSettle();
    await tap('生成本地备份');
    await tap('CSV 账单明细');
    expect(find.textContaining('.csv'), findsOneWidget);
    await tap('仅 ${DateTime.now().year} 年（0 笔）');
    expect(find.textContaining('没有流水'), findsOneWidget);
    expect(find.textContaining('.csv'), findsNothing);
    await tap('取消');
    expect(find.textContaining('重置本地演示数据'), findsNothing);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('预算写入期间输入和快捷金额都不能改掉本次提交值', (t) async {
    final temp = Directory.systemTemp.createTempSync('budget-submit-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final store = (await t.runAsync(() => LedgerStore.open(temp)))!;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(store: store, onHome: () {}),
        ),
      ),
    );
    await t.tap(find.text('月度支出预算'));
    await t.pumpAndSettle();
    final field = find.byType(TextField);
    await t.enterText(field, '8000');
    await t.tap(find.text('保存预算'));
    await t.pump();
    await t.tap(find.text('¥10,000'));
    await t.pump();
    final pending = t.widget<TextField>(field);
    final value = pending.controller!.text;
    final locked = pending.readOnly || pending.enabled == false;
    for (var i = 0; store.book.budget == 0 && i < 100; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(store.book.budget, 800000);
    expect((value, locked), ('8000', true));
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('预算弹窗退场时第二次点击不会触发下层操作', (t) async {
    final store = LedgerStore.memory();
    var pageTaps = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => pageTaps++,
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    showBudget(t.element(find.byType(Scaffold)), store);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '8000');
    final point = t.getCenter(find.text('保存预算'));
    await t.tapAt(point);
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(store.book.budget, 800000);
    expect(find.byType(Dialog), findsOneWidget);
    await t.tapAt(point);
    await t.pumpAndSettle();
    expect(pageTaps, 0, reason: '弹窗淡出时不能点到下面的导入按钮');
    expect(find.byType(Dialog), findsNothing);
    await t.tapAt(point);
    expect(pageTaps, 1, reason: '退场结束后恢复操作');
  });

  testWidgets('预算写入返回前手动关闭弹窗，完成时不再退出原页', (t) async {
    final store = LedgerStore.memory();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(store: store, onHome: () {}),
        ),
      ),
    );
    await t.tap(find.text('月度支出预算'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '6000');
    final editor = t.state<EditableTextState>(find.byType(EditableText));
    editor.performAction(TextInputAction.done);
    Navigator.pop(editor.context);
    await t.pumpAndSettle();
    expect(store.book.budget, 600000);
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('账本与设置'), findsOneWidget);
  });

  testWidgets('预算键盘完成与保存同时触发时只提交一次并留在设置页', (t) async {
    final store = LedgerStore.memory();
    var writes = 0;
    store.addListener(() => writes++);
    await t.pumpWidget(
      MaterialApp(
        home: const SizedBox.shrink(),
        initialRoute: '/settings',
        routes: {
          '/settings': (_) => Scaffold(
            body: SettingsPage(store: store, onHome: () {}),
          ),
        },
      ),
    );
    final settings = ModalRoute.of(t.element(find.byType(SettingsPage)))!;
    await t.tap(find.text('月度支出预算'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '8000');

    // 按住保存，键盘完成后立即松手，让两次提交都赶在内存账本发布变更前。
    final save = await t.startGesture(t.getCenter(find.text('保存预算')));
    t
        .state<EditableTextState>(find.byType(EditableText))
        .performAction(TextInputAction.done);
    expect(writes, 0);
    await save.up();
    await t.pumpAndSettle();

    expect(store.book.budget, 800000);
    expect(find.byType(Dialog), findsNothing);
    expect(
      (writes: writes, onSettings: settings.isCurrent),
      (writes: 1, onSettings: true),
    );
  });
}
