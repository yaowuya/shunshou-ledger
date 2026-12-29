import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/domain/filter.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/presentation/bills/bills_page.dart';
import 'package:shunshou_ledger/presentation/bills/studio_bills.dart';
import 'package:shunshou_ledger/presentation/shared/ui.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  final today = DateTime(2026, 12, 5);
  final search = find.byKey(const ValueKey('bills-search'));
  final editor = find.descendant(
    of: search,
    matching: find.byType(EditableText),
  );
  const date = '移除日期筛选', direction = '移除收支筛选', category = '移除分类筛选';

  Future<void> open(
    WidgetTester t, {
    BillsQuery initial = const BillsQuery(),
    VoidCallback? onBack,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.reset);
    final store = LedgerStore.memory(now: today);
    for (final (name, daysAgo, cents, note) in [
      ('中餐', 0, 1200, '牛肉饭'),
      ('早餐', 1, 800, '牛奶'),
      ('晚餐', 8, 2400, '蛋炒饭'),
      ('买菜', 2, 500, '饭团材料'),
      ('工资收入', 3, 5000, '饭补'),
    ]) {
      final c = store.book.leaves.firstWhere((c) => c.name == name);
      await store.save(
        Tx(
          id: name,
          categoryId: c.id,
          income: c.income,
          cents: cents,
          date: DateTime(today.year, today.month, today.day - daysAgo),
          note: note,
        ),
      );
    }
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BillsPage(
            store: store,
            initial: initial,
            clock: () => today,
            onBack: onBack,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder finder) async {
    expect(finder.hitTestable(), findsOneWidget);
    await t.tap(finder.hitTestable());
    await t.pumpAndSettle();
  }

  void expectVisibleTags(WidgetTester t) {
    final bounds = t.getRect(
      find.ancestor(of: find.byTooltip(category), matching: find.byType(Strip)),
    );
    for (final tooltip in [date, direction, category]) {
      final chip = find.byTooltip(tooltip);
      expect(chip.hitTestable(), findsOneWidget);
      expect(t.getRect(chip).left, greaterThanOrEqualTo(bounds.left));
      expect(t.getRect(chip).right, lessThanOrEqualTo(bounds.right));
      expect(
        find.descendant(of: chip, matching: find.byIcon(Icons.close_rounded)),
        findsOneWidget,
      );
    }
  }

  Iterable<String> rows(WidgetTester t) =>
      t.widget<BillList>(find.byType(BillList)).rows.map((r) => r.id);

  testWidgets('直接搜索，首次零结果仍可退格，清空搜索保留当前分类', (t) async {
    await open(t);
    expect(search.hitTestable(), findsOneWidget);
    final searchNode = t.getSemantics(editor);
    expect(searchNode.rect.height, lessThanOrEqualTo(56));
    expect(searchNode.label, isNot(contains('账单明细')));
    await tap(t, find.byTooltip('筛选'));
    await tap(t, find.text('一日三餐'));
    await tap(t, search);
    final focus = t.widget<EditableText>(editor).focusNode;
    t.testTextInput.enterText('饭店');
    await t.pumpAndSettle();
    expect(find.text('没有符合条件的账单'), findsOneWidget);
    expect(
      t.getSemantics(find.byType(StudioBillSummary)),
      isSemantics(isLiveRegion: true),
    );
    expect(find.text('重置筛选'), findsOneWidget);
    expect(find.text('共 0 笔'), findsOneWidget);
    expect(find.text('支出 ¥0.00'), findsOneWidget);
    expect(t.widget<EditableText>(editor).focusNode, same(focus));
    expect(focus.hasFocus, isTrue);
    expect(t.testTextInput.isVisible, isTrue);
    t.testTextInput.enterText('饭');
    await t.pumpAndSettle();
    expect(rows(t), ['中餐', '晚餐']);
    await tap(t, find.byTooltip('清空搜索'));
    expect(rows(t), ['中餐', '早餐', '晚餐']);
    expect(find.text('共 3 笔'), findsOneWidget);
    expect(find.text('支出 ¥44.00'), findsOneWidget);
    expect(find.byTooltip(category), findsOneWidget);
    expect(
      t.getSemantics(find.byType(StudioBillSummary)),
      isSemantics(isLiveRegion: true),
    );
  });

  testWidgets('收起后逐项移除日期、分类、收支，保留关键词和金额排序', (t) async {
    await open(t);
    await tap(t, find.text('支出'));
    await tap(t, find.byTooltip('筛选'));
    await tap(t, find.text('一日三餐'));
    await tap(t, find.byTooltip('选择范围'));
    await tap(t, find.text('近 7 天'));
    await tap(t, find.text('按时间 ↓'));
    await t.enterText(search, '饭');
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('收起'));
    expect(t.testTextInput.isVisible, isFalse);
    expect(rows(t), ['中餐']);
    expectVisibleTags(t);
    await tap(t, find.byTooltip(date));
    expect(rows(t), ['晚餐', '中餐']);
    expect(find.text('共 2 笔'), findsOneWidget);
    expect(find.text('支出 ¥36.00'), findsOneWidget);
    await tap(t, find.byTooltip(category));
    expect(rows(t), ['晚餐', '中餐', '买菜']);
    await tap(t, find.byTooltip(direction));
    expect(rows(t), ['工资收入', '晚餐', '中餐', '买菜']);
    expect(t.widget<EditableText>(editor).controller.text, '饭');
    expect(find.text('共 4 笔'), findsOneWidget);
    expect(find.text('支出 ¥41.00'), findsOneWidget);
    expect(find.text('收入 +¥50.00'), findsOneWidget);
    await tap(t, find.text('重置筛选'));
    expect(t.widget<EditableText>(editor).controller.text, isEmpty);
    expect(rows(t), ['中餐', '早餐', '买菜', '工资收入', '晚餐']);
    expect(find.text('重置筛选'), findsNothing);
  });

  testWidgets('横滑浏览其他分类后收起时间栏，已选条件回到可见处', (t) async {
    await open(t);
    await tap(t, find.text('支出'));
    await tap(t, find.byTooltip('筛选'));
    await tap(t, find.text('一日三餐'));
    await tap(t, find.byTooltip('选择范围'));
    await tap(t, find.text('今天'));
    await t.ensureVisible(find.text('其他杂项'));
    await t.pumpAndSettle();
    expect(find.byTooltip(date).hitTestable(), findsNothing);
    await tap(t, find.byTooltip('收起'));
    expectVisibleTags(t);
    expect(rows(t), ['中餐']);
  });

  testWidgets('自定义组合名与收支标签同名时可区分', (t) async {
    await open(
      t,
      initial: const BillsQuery(
        income: false,
        parents: {'group0', 'group1'},
        label: '仅支出',
      ),
    );
    expect(find.text('仅支出'), findsOneWidget);
    expect(find.text('分类 · 仅支出'), findsOneWidget);
    await tap(t, find.byTooltip(direction));
    expect(find.byTooltip(category), findsOneWidget);
  });

  testWidgets('窄屏横滑选末尾分类后，三项条件完整显示且能直接更换分类', (t) async {
    await open(t);
    await tap(t, find.text('支出'));
    await tap(t, find.byTooltip('选择范围'));
    await tap(t, find.text('本月'));
    await tap(t, find.byTooltip('筛选'));
    await t.ensureVisible(find.text('其他杂项'));
    await t.pumpAndSettle();
    await tap(t, find.text('其他杂项'));
    expect(find.text('其他杂项'), findsOneWidget);
    expectVisibleTags(t);
    await t.ensureVisible(find.text('一日三餐'));
    await t.pumpAndSettle();
    await tap(t, find.text('一日三餐'));
    expect(rows(t), ['中餐', '早餐']);
    expect(find.text('一日三餐'), findsOneWidget);
  });

  testWidgets('切换昨天与今天时日期标签可独立移除', (t) async {
    await open(t);
    await tap(t, find.byTooltip('选择范围'));
    expect(find.text('昨天').hitTestable(), findsOneWidget);
    await tap(t, find.text('昨天'));
    expect(rows(t), ['早餐']);
    expect(find.text('12 月 4 日'), findsOneWidget);
    expect(find.text('共 1 笔'), findsOneWidget);
    await tap(t, find.byTooltip('选择范围'));
    await tap(t, find.text('今天'));
    expect(rows(t), ['中餐']);
    await tap(t, find.byTooltip(date));
    expect(rows(t), hasLength(5));
  });

  testWidgets('统计子类先移除方向保留子类，再移除分类同时释放父类，仍可返回', (t) async {
    final meal = Catalog.defaults.singleWhere((c) => c.name == '中餐');
    var returned = false;
    await open(
      t,
      initial: BillsQuery(
        income: false,
        range: DateSpan(DateTime(2026, 12, 3), today),
        parents: {meal.parentId!},
        childId: meal.id,
        label: meal.name,
      ),
      onBack: () => returned = true,
    );
    expect(rows(t), ['中餐']);
    await tap(t, find.byTooltip(direction));
    expect(rows(t), ['中餐']);
    await tap(t, find.byTooltip(category));
    expect(rows(t), ['中餐', '早餐', '买菜']);
    await tap(t, find.byTooltip(date));
    expect(rows(t), hasLength(5));
    await tap(t, find.byType(BackButton));
    expect(returned, isTrue);
  });

  testWidgets('概览组合分类只有一个标签，移除后不丢本月范围，零结果可直接重置', (t) async {
    final groups = {
      for (final c in Catalog.defaults)
        if (['买菜', '超市购物'].contains(c.name)) c.parentId!,
    };
    await open(
      t,
      initial: BillsQuery(
        currentMonth: true,
        income: false,
        parents: groups,
        label: '生活＋购物',
      ),
    );
    expect(find.text('生活＋购物'), findsOneWidget);
    expect(rows(t), ['买菜']);
    await tap(t, find.byTooltip(category));
    expect(rows(t), ['中餐', '早餐', '买菜']);
    await t.enterText(search, '无匹配');
    await t.pumpAndSettle();
    await tap(t, find.text('重置筛选'));
    expect(rows(t), hasLength(5));
    expect(t.widget<EditableText>(editor).controller.text, isEmpty);
    expect(find.byTooltip(date), findsNothing);
    expect(find.byTooltip(direction), findsNothing);
  });
}
