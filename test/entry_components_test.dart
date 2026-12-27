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
  late LedgerStore store;
  final amount = find.byKey(const ValueKey('entry-amount'));
  final search = find.byKey(const ValueKey('entry-category-search'));
  final receipt = find.byKey(const ValueKey('entry-receipt'));
  Finder grid(String text) =>
      find.descendant(of: find.byType(GridView), matching: find.text(text));
  TextEditingController input(WidgetTester t) =>
      t.widget<TextField>(amount).controller!;

  Future<void> open(WidgetTester t, {Size size = const Size(360, 616)}) async {
    store = LedgerStore.memory();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: EntryPage(store: store)));
    await t.pumpAndSettle();
  }

  Future<void> click(WidgetTester t, Finder target) async {
    expect(target.hitTestable(), findsOneWidget);
    await t.tap(target.hitTestable());
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String text) => click(t, find.text(text));
  Future<void> enter(WidgetTester t, String text) async {
    await t.enterText(amount, text);
    await t.pumpAndSettle();
  }

  Future<void> record(WidgetTester t, String text) async {
    await enter(t, text);
    await tap(t, '保存');
    await t.pump(const Duration(seconds: 2));
  }

  Future<void> more(WidgetTester t, String name) =>
      click(t, find.byTooltip('更多操作，$name'));
  Future<void> remove(WidgetTester t, String name) async {
    await more(t, name);
    await tap(t, '删除这笔账单');
    expect(find.textContaining('撤销最近一次删除'), findsOneWidget);
    await tap(t, '确认删除');
    await t.pump(const Duration(seconds: 2));
  }

  testWidgets('浏览分组和返回常用不会改选，保留算式和勾选', (t) async {
    await open(t);
    await click(t, grid('地铁'));
    await enter(t, '18+5');
    final group = find.text('一日三餐 · 4');
    await click(t, group);
    expect(find.text('地铁'), findsOneWidget);
    expect(grid('地铁'), findsNothing);
    await tap(t, '常用 · 12');
    expect(find.text('地铁'), findsNWidgets(2));
    expect(
      find.descendant(
        of: find.byType(GridView),
        matching: find.byIcon(Icons.check_rounded),
      ),
      findsOneWidget,
    );
    expect(input(t).text, '18+5');
    await tap(t, '=');
    await tap(t, '保存');
    expect(store.book.cat(store.book.rows.single.categoryId).name, '地铁');
    await t.pump(const Duration(seconds: 2));
  });
  testWidgets('跨组搜索可取消、无结果可恢复，分类按收支隔离', (t) async {
    await open(t, size: const Size(320, 568));
    await click(t, grid('早餐'));
    await enter(t, '18+5');
    await click(t, find.byTooltip('搜索分类'));
    t.view.viewInsets = const FakeViewPadding(bottom: 245);
    await t.enterText(search, '工资收入');
    await t.pumpAndSettle();
    expect(find.text('没有匹配的分类'), findsOneWidget);
    await click(t, find.byTooltip('清空搜索'));
    await t.enterText(search, '演');
    await t.pumpAndSettle();
    expect(find.text('休闲娱乐'), findsWidgets);
    await click(t, find.text('演唱会'));
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(input(t).text, '18+5');
    expect(find.text('演唱会'), findsNWidgets(2));
    await click(t, find.byTooltip('搜索分类'));
    await t.enterText(search, '一日三餐');
    await t.pumpAndSettle();
    expect(find.text('早餐'), findsWidgets);
    await click(t, find.byTooltip('关闭'));
    await tap(t, '=');
    await tap(t, '保存');
    expect(store.book.cat(store.book.rows.single.categoryId).name, '演唱会');
    await t.pump(const Duration(seconds: 2));
    await tap(t, '收入');
    await click(t, find.byTooltip('搜索分类'));
    await t.enterText(search, '演唱会');
    await t.pumpAndSettle();
    expect(find.text('没有匹配的分类'), findsOneWidget);
    await t.enterText(search, '奖金');
    await t.pumpAndSettle();
    await click(t, find.text('奖金收入'));
    await record(t, '20');
    expect(store.book.rows.total(true), 2000);
    expect(store.book.rows.total(false), 2300);
    expect(t.takeException(), isNull);
  });
  testWidgets('修改和取消后恢复未存金额、选区、分类、日期和备注', (t) async {
    await open(t);
    await click(t, grid('早餐'));
    await record(t, '23');
    final original = store.book.rows.single;
    await click(t, grid('地铁'));
    await tap(t, '昨天');
    await tap(t, '备注');
    await t.enterText(find.byKey(const ValueKey('entry-note')), '草稿');
    await tap(t, '完成');
    await enter(t, '18+5');
    input(t).selection = const TextSelection(baseOffset: 0, extentOffset: 2);
    final draft = input(t).value;
    for (final save in [false, true]) {
      await tap(t, '修改');
      expect(input(t).text, '23.00');
      await tap(t, '2');
      await tap(t, '1');
      await tap(t, save ? '保存' : '取消');
      await t.pump(const Duration(seconds: 2));
      expect(input(t).value, draft);
      expect(find.text('已备注'), findsOneWidget);
      expect(store.book.rows.single.id, original.id);
      expect(store.book.rows.single.cents, save ? 2100 : 2300);
      expect(store.book.rows.single.date, original.date);
    }
    await tap(t, '=');
    await tap(t, '保存');
    final saved = store.book.rows.first;
    expect(saved.note, '草稿');
    expect(store.book.cat(saved.categoryId).name, '地铁');
    expect(
      day(saved.date),
      day(DateTime.now().subtract(const Duration(days: 1))),
    );
    await t.pump(const Duration(seconds: 2));
  });
  testWidgets('查看全部按收支合计，更多里确认删除，撤销还原原始 ID 和内容', (t) async {
    await open(t);
    await click(t, grid('早餐'));
    await record(t, '23');
    final original = store.book.rows.single;
    await tap(t, '收入');
    await record(t, '80');
    await tap(t, '已记 2 笔');
    expect(find.text('本次已记'), findsOneWidget);
    expect(find.textContaining('支出 ¥23.00'), findsOneWidget);
    expect(find.textContaining('收入 +¥80.00'), findsOneWidget);
    await remove(t, '早餐');
    expect(store.book.rows.single.income, isTrue);
    await tap(t, '撤销');
    expect(
      store.book.rows.singleWhere((e) => !e.income).toJson(),
      original.toJson(),
    );
    expect(find.text('撤销'), findsNothing);
    expect(find.text('已记 2 笔'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
  });
  testWidgets('删除唯一一笔后可恢复，再记一笔不覆盖原 ID，支持小屏', (t) async {
    await open(t, size: const Size(320, 568));
    await click(t, grid('早餐'));
    await record(t, '12.30');
    final first = store.book.rows.single;
    await remove(t, '早餐');
    expect(receipt, findsNothing);
    await tap(t, '撤销');
    await t.pump(const Duration(seconds: 2));
    expect(store.book.rows.single.toJson(), first.toJson());
    await more(t, '早餐');
    await tap(t, '再记一笔');
    await tap(t, '填入');
    expect(input(t).text, '12.30');
    expect(store.book.rows, hasLength(1));
    await tap(t, '保存');
    expect(store.book.rows.map((e) => e.id).toSet(), hasLength(2));
    expect(store.book.rows.total(false), 2460);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 2));
  });
  testWidgets('快速双击回执的保存不能误存恢复的金额，稍后可正常保存', (t) async {
    await open(t);
    await record(t, '8');
    await enter(t, '7');
    await tap(t, '修改');
    await tap(t, '9');
    final save = find.text('保存');
    await t.tap(save);
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(input(t).text, '7');
    await t.tap(save);
    await t.pumpAndSettle();
    expect(store.book.rows.single.cents, 900);
    expect(input(t).text, '7');
    await t.pump(const Duration(milliseconds: 400));
    await tap(t, '保存');
    expect(store.book.rows.total(false), 1600);
    await t.pump(const Duration(seconds: 2));
  });
  testWidgets('输入法同帧修改并提交时按最新搜索词选中', (t) async {
    await open(t);
    await click(t, find.byTooltip('搜索分类'));
    await t.enterText(search, '演');
    await t.pumpAndSettle();
    t.testTextInput.enterText('地铁');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    await record(t, '5');
    expect(store.book.cat(store.book.rows.single.categoryId).name, '地铁');
  });
  testWidgets('软键盘退出后仍能点到搜索选中的最后一行', (t) async {
    await open(t, size: const Size(390, 760));
    await record(t, '5');
    await record(t, '6');
    await click(t, find.byTooltip('搜索分类'));
    t.view.viewInsets = const FakeViewPadding(bottom: 280);
    await t.enterText(search, '其他娱乐');
    await t.pumpAndSettle();
    await click(
      t,
      find.descendant(of: find.byType(ListTile), matching: find.text('其他娱乐')),
    );
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(grid('其他娱乐').hitTestable(), findsOneWidget);
  });
  testWidgets('小屏连续录入始终能直接点到常用末排的文字', (t) async {
    for (final size in [const Size(320, 568), const Size(360, 592)]) {
      await open(t, size: size);
      await record(t, '6');
      expect(grid('地铁').hitTestable(), findsOneWidget, reason: size.toString());
      expect(grid('手机话费').hitTestable(), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    }
  });
  testWidgets('窄屏双倍字号仍能打开回执和取消修改', (t) async {
    await open(t, size: const Size(320, 568));
    for (var i = 0; i < 10; i++) {
      await record(t, '12.34');
    }
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await tap(t, '修改');
    expect(t.takeException(), isNull);
    await tap(t, '取消修改');
    await tap(t, '已记 10 笔');
    expect(find.text('本次已记'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('过期回执编辑不能把已经删除的流水重新写入', (t) async {
    await open(t);
    await record(t, '8');
    await tap(t, '修改');
    await store.delete(store.book.rows.single.id);
    await record(t, '9');
    expect(store.book.rows, isEmpty);
    expect(input(t).text, '9');
  });
  testWidgets('撤销碰到同编号或切换账本时不得覆盖流水', (t) async {
    await open(t);
    await click(t, grid('地铁'));
    await record(t, '4');
    final tx = store.book.rows.single;
    await remove(t, '地铁');
    await store.save(
      Tx(
        id: tx.id,
        categoryId: tx.categoryId,
        income: false,
        cents: 990,
        date: tx.date,
      ),
    );
    await tap(t, '撤销');
    expect(store.book.rows.single.cents, 990);
    await store.delete(tx.id);
    await store.create('另一本');
    await tap(t, '撤销');
    expect(store.books.every((b) => b.rows.isEmpty), isTrue);
    await t.pump(const Duration(seconds: 2));
  });
}
