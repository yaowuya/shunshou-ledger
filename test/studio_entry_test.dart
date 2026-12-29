import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/application/appearance.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/presentation/entry/entry_page.dart';
import 'package:shunshou_ledger/presentation/shared/studio.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  late LedgerStore store;

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.tap(target.hitTestable());
    await t.pumpAndSettle();
  }

  final amount = find.byKey(const ValueKey('entry-amount'));
  TextEditingController input(WidgetTester t) =>
      t.widget<TextField>(amount).controller!;

  Future<void> launch(WidgetTester t, Appearance theme, Size size) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    store = LedgerStore.memory();
    addTearDown(store.dispose);
    await store.appearance.select(theme);
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
  }

  testWidgets('薄荷留白从记一笔查看说明、定位早餐分组、计算保存并从回执再记一笔', (t) async {
    await launch(t, Appearance.mint, const Size(390, 792));
    await tap(t, find.text('记一笔'));
    expect(find.byTooltip('操作说明'), findsOneWidget);
    await tap(t, find.byTooltip('操作说明'));
    await tap(t, find.text('知道了'));
    expect(find.text('一日三餐 · 今天'), findsOneWidget);
    expect(find.text('地铁'), findsOneWidget);
    await tap(t, find.text('早餐').first);
    expect(find.text('地铁'), findsNothing);
    await tap(t, find.text('晚餐'));
    for (final key in ['1', '8', '+', '5', '=', '保存']) {
      await tap(t, find.text(key));
    }
    await t.pump(const Duration(seconds: 2));
    final saved = store.book.rows.single;
    expect(store.book.cat(saved.categoryId).name, '晚餐');
    expect(saved.cents, 2300);
    expect(find.text('本次已记 1 笔'), findsOneWidget);
    await tap(t, find.byTooltip('更多操作，晚餐'));
    await tap(t, find.text('再记一笔'));
    await tap(t, find.text('填入'));
    expect(store.book.rows, hasLength(1));
    await tap(t, find.text('保存'));
    await t.pump(const Duration(seconds: 2));
    expect(store.book.rows.map((row) => row.id).toSet(), hasLength(2));
    expect(store.book.rows.total(false), 4600);
    await tap(t, find.text('返回'));
    await tap(t, find.text('记一笔'));
    expect(find.text('本次已记 2 笔'), findsNothing);
    expect(find.text('早餐'), findsNWidgets(2));
  });

  testWidgets('午夜节拍在窄屏可连记，隐藏回执和合计，主动输入与修改仍可见', (t) async {
    await launch(t, Appearance.midnight, const Size(320, 568));
    await tap(t, find.byTooltip('隐藏金额'));
    await tap(t, find.text('记一笔'));
    final icons = find.descendant(
      of: find.byType(GridView),
      matching: find.byType(StudioCategoryIcon),
    );
    expect(icons.hitTestable(), findsNWidgets(12));
    await t.enterText(amount, '17.35');
    await t.pumpAndSettle();
    expect(find.text('17.35'), findsOneWidget);
    await tap(t, find.text('保存'));
    expect(find.textContaining('17.35'), findsNothing);
    await t.pump(const Duration(seconds: 2));
    expect(icons.hitTestable(), findsNWidgets(12));
    final recent = find.byKey(const ValueKey('entry-receipt'));
    expect(
      find.descendant(of: recent, matching: find.text('早餐')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: recent, matching: find.text('¥••••')),
      findsOneWidget,
    );
    await tap(t, find.text('本次已记 1 笔'));
    expect(find.text('支出 ¥••••'), findsOneWidget);
    expect(find.textContaining('17.35'), findsNothing);
    await tap(t, find.byTooltip('关闭'));
    await tap(t, find.text('修改'));
    expect(input(t).text, '17.35');
    await tap(t, find.text('取消修改'));
    expect(input(t).text, isEmpty);
    await tap(t, find.byTooltip('更多操作，早餐'));
    expect(find.textContaining('17.35'), findsNothing);
    await tap(t, find.text('删除这笔账单'));
    expect(find.textContaining('17.35'), findsNothing);
    await tap(t, find.text('取消'));
    expect(store.book.rows.single.cents, 1735);
    await tap(t, find.text('收入'));
    await tap(t, find.text('8'));
    await tap(t, find.text('保存'));
    await t.pump(const Duration(seconds: 2));
    expect(store.book.rows.total(true), 800);
    expect(
      find.descendant(of: recent, matching: find.text('工资收入')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: recent, matching: find.text('¥••••')),
      findsOneWidget,
    );
    expect(find.text('本次已记 2 笔'), findsOneWidget);
  });

  testWidgets('午夜节拍从空白日期补记后回到当天，再记一笔改为今天', (t) async {
    await launch(t, Appearance.midnight, const Size(390, 844));
    final today = day(DateTime.now());
    final past = DateTime(today.year, today.month, today.day - 3);
    await store.save(
      Tx(
        id: 'today',
        categoryId: 'group0.1',
        income: false,
        cents: 600,
        date: today,
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.byKey(ValueKey('bar-${isoDay(past)}')));
    await tap(t, find.text('记一笔 ›'));
    await tap(t, find.text('5'));
    await tap(t, find.text('保存'));
    await t.pump(const Duration(seconds: 2));
    final saved = store.book.rows.first;
    expect(day(saved.date), past);
    await tap(t, find.text('返回'));
    expect(find.text('早餐'), findsOneWidget);
    await tap(t, find.text('早餐'));
    await tap(t, find.text('再记一笔'));
    await tap(t, find.text('保存'));
    await t.pump(const Duration(seconds: 2));
    expect(store.book.rows.first.id, isNot(saved.id));
    expect(day(store.book.rows.first.date), today);
  });

  testWidgets('蓝调海岸补记选中日，跨组搜索后保存，编辑保留原日期与编号', (t) async {
    await launch(t, Appearance.coast, const Size(360, 740));
    final home = t.element(find.byType(Scaffold).first);
    openEntry(home, store, initialDate: DateTime(2024, 2, 29, 18));
    await t.pumpAndSettle();
    expect(find.text('02/29'), findsOneWidget);
    await tap(t, find.byTooltip('搜索分类'));
    await t.enterText(
      find.byKey(const ValueKey('entry-category-search')),
      '演唱会',
    );
    await t.pumpAndSettle();
    await tap(t, find.widgetWithText(ListTile, '演唱会'));
    await tap(t, find.text('8'));
    await tap(t, find.text('保存'));
    await t.pump(const Duration(seconds: 2));
    final original = store.book.rows.single;
    expect(day(original.date), DateTime(2024, 2, 29));
    expect(store.book.cat(original.categoryId).name, '演唱会');
    await tap(t, find.byTooltip('返回'));
    openEntry(home, store, edit: original, initialDate: DateTime(2023));
    await t.pumpAndSettle();
    expect(find.text('编辑这笔'), findsOneWidget);
    expect(find.text('修改后保存，不会新增一笔'), findsOneWidget);
    await tap(t, find.text('9'));
    await tap(t, find.text('保存'));
    await t.pump(const Duration(seconds: 2));
    final changed = store.book.rows.single;
    expect(changed.id, original.id);
    expect(changed.date, original.date);
    expect(changed.cents, 900);
    expect(find.byType(EntryPage), findsNothing);
  });

  testWidgets('周末小票长分类与双倍字号可编辑回执，取消时恢复待记金额和备注', (t) async {
    await launch(t, Appearance.receipt, const Size(320, 568));
    const longName = '工作日通勤早餐和咖啡';
    await store.setCategories([
      for (final c in store.book.categories)
        if (c.id == 'group0.0')
          Category(
            id: c.id,
            parentId: c.parentId,
            name: longName,
            icon: c.icon,
            income: c.income,
          )
        else
          c,
    ]);
    await t.pumpAndSettle();
    await tap(t, find.text('记一笔'));
    expect(find.text(longName), findsNWidgets(2));
    await tap(t, find.text('7'));
    await tap(t, find.text('保存'));
    await t.pump(const Duration(seconds: 2));
    final original = store.book.rows.single;
    await tap(t, find.text('备注'));
    await t.enterText(find.byKey(const ValueKey('entry-note')), '加班');
    await tap(t, find.text('完成'));
    await t.enterText(amount, '1234.56');
    input(t).selection = const TextSelection(baseOffset: 0, extentOffset: 2);
    final draft = input(t).value;
    t.view.padding = const FakeViewPadding(top: 24, bottom: 16);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpAndSettle();
    final receipt = find.byKey(const ValueKey('entry-receipt'));
    expect(
      find.descendant(of: receipt, matching: find.text('¥7.00')).hitTestable(),
      findsOneWidget,
    );
    await tap(t, find.text('修改'));
    expect(input(t).text, '7.00');
    await tap(t, find.text('取消修改'));
    expect(input(t).value, draft);
    expect(find.text('已备注'), findsOneWidget);
    expect(find.text('保存').hitTestable(), findsOneWidget);
    expect(find.text('0').hitTestable(), findsOneWidget);
    await tap(t, find.byTooltip('更多操作，$longName'));
    await tap(t, find.text('删除这笔账单'));
    await tap(t, find.text('确认删除'));
    await t.pump(const Duration(seconds: 2));
    expect(store.book.rows, isEmpty);
    await tap(t, find.text('撤销'));
    await t.pump(const Duration(seconds: 2));
    expect(store.book.rows.single.toJson(), original.toJson());
  });
}
