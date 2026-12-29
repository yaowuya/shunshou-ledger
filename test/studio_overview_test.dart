import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/application/appearance.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/domain/overview_summary.dart';
import 'package:shunshou_ledger/presentation/overview/studio_overview.dart';
import 'package:shunshou_ledger/presentation/overview/studio_week.dart';
import 'package:shunshou_ledger/presentation/overview/studio_receipt.dart';
import 'package:shunshou_ledger/presentation/shared/palette.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/presentation/bills/bills_page.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  late LedgerStore store;
  final now = day(DateTime.now());
  DateTime ago(int days) => DateTime(now.year, now.month, now.day - days, 12);
  Future<void> open(
    WidgetTester t,
    Appearance mode, {
    bool empty = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 640);
    t.view.padding = const FakeViewPadding(top: 24);
    addTearDown(t.view.reset);
    store = LedgerStore.memory();
    addTearDown(store.dispose);
    await store.appearance.select(mode);
    if (!empty) {
      final income = store.book.leaves.firstWhere((c) => c.income);
      for (final (id, offset, cents, note) in [
        ('meal', 0, 815, '豆浆油条'),
        ('salary', 0, 53125, '工资到账'),
        ('peak', 2, 26000, '聚餐'),
        ('old', 7, 3000, '上周同一天'),
      ]) {
        final positive = id == 'salary';
        await store.save(
          Tx(
            id: id,
            categoryId: positive ? income.id : 'group0.0',
            income: positive,
            cents: cents,
            date: ago(offset),
            note: note,
          ),
        );
      }
    }
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder button) async {
    if (button.hitTestable().evaluate().isEmpty) {
      await t.ensureVisible(button.first);
      await t.pumpAndSettle();
    }
    await t.tap(button.hitTestable().first);
    await t.pumpAndSettle();
  }

  testWidgets('薄荷将本月收支放在一起，点击收入按本月至今查账', (t) async {
    await open(t, Appearance.mint);
    expect(find.text('本月结余'), findsOneWidget);
    expect(find.text('¥531.25'), findsOneWidget);
    await tap(t, find.text('本月收入'));
    final query = t.widget<BillsPage>(find.byType(BillsPage)).initial;
    expect(query.currentMonth, isTrue);
    expect(query.income, isTrue);
    expect(find.text('共 1 笔'), findsOneWidget);
  });

  testWidgets('午夜七日柱不计收入和第八天，选日后下钻并返回仍是该日', (t) async {
    await open(t, Appearance.midnight);
    expect(find.text('近 7 天支出'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(StudioWeek),
        matching: find.text('¥268.15', findRichText: true),
      ),
      findsOneWidget,
    );
    await tap(t, find.byKey(ValueKey('bar-${isoDay(ago(2))}')));
    expect(find.textContaining('聚餐'), findsOneWidget);
    await tap(t, find.text('支出 ¥260.00'));
    final range = t.widget<BillsPage>(find.byType(BillsPage)).initial.range!;
    expect(range.start, day(ago(2)));
    expect(range.days, 1);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.textContaining('聚餐'), findsOneWidget);
    await tap(t, find.text('每日金额'));
    expect(find.text('近 7 天的支出'), findsOneWidget);
    await tap(
      t,
      find.text('${now.month} 月 ${now.day} 日 · 周${'一二三四五六日'[now.weekday - 1]}'),
    );
    expect(find.textContaining('豆浆油条'), findsOneWidget);
  });

  testWidgets('海岸按含今天的剩余天数算到分，未设预算或超支时单独提示', (t) async {
    await open(t, Appearance.coast);
    expect(find.text('还未设置预算'), findsOneWidget);
    await store.setBudget(500001);
    await t.pumpAndSettle();
    final remaining = DateTime(now.year, now.month + 1, 0).day - now.day + 1;
    final month = DateSpan(DateTime(now.year, now.month), now);
    final spent = store.book.rows
        .where((x) => month.contains(x.date))
        .total(false);
    expect(
      find.text(money((500001 - spent) ~/ remaining), findRichText: true),
      findsOneWidget,
    );
    await tap(t, find.text('平均每天还可用'));
    expect(find.textContaining('仅供参考'), findsOneWidget);
    await tap(t, find.text('调整月预算'));
    expect(find.text('保存预算'), findsOneWidget);
    await t.tap(find.byTooltip('关闭'));
    await t.pumpAndSettle();
    await store.save(
      Tx(
        id: 'over',
        categoryId: 'group0.0',
        income: false,
        cents: 500001,
        date: now,
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('本月已超出预算'), findsOneWidget);
    expect(find.text('平均每天还可用'), findsNothing);
  });

  testWidgets('周末小票只合计今天的支出和收入，点票面进入对应账单', (t) async {
    await open(t, Appearance.receipt);
    expect(find.text('今日小票'), findsOneWidget);
    expect(find.text('共 2 笔'), findsOneWidget);
    expect(find.text('−¥8.15'), findsOneWidget);
    expect(find.text('+¥531.25'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(StudioReceipt),
        matching: find.text('¥8.15', findRichText: true),
      ),
      findsOneWidget,
    );
    await tap(t, find.text('豆浆油条'));
    expect(find.text('账单详情'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, find.textContaining('查看本月'));
    expect(
      t.widget<BillsPage>(find.byType(BillsPage)).initial.currentMonth,
      isTrue,
    );
  });

  testWidgets('隐藏金额随页面切换，统计可回查生活开支，原版保持原来的概览', (t) async {
    await open(t, Appearance.mint);
    await tap(t, find.byTooltip('隐藏金额'));
    for (final tab in ['概览', '明细', '统计', '设置', '概览']) {
      await tap(t, find.text(tab));
      expect(
        find.textContaining(RegExp(r'¥[0-9]'), findRichText: true),
        findsNothing,
        reason: tab,
      );
    }
    await tap(t, find.text('统计'));
    await tap(t, find.byTooltip('显示金额'));
    expect(find.text('¥531.25'), findsOneWidget);
    await tap(t, find.text('一日三餐'));
    final query = t.widget<BillsPage>(find.byType(BillsPage)).initial;
    expect(query.parents, {'group0'});
    expect(query.income, isFalse);
    await tap(t, find.text('概览'));
    await store.appearance.select(Appearance.system);
    await t.pumpAndSettle();
    // 读屏节点还会合并环图中心的月份。
    final ring = find.bySemanticsLabel(RegExp('查看支出结构统计'));
    expect(ring, findsWidgets);
    expect(find.byTooltip('隐藏金额'), findsNothing);
    await tap(t, ring);
    expect(find.text('统计分析'), findsOneWidget);
  });

  testWidgets('午夜每日金额跨年后仍按点选的日历日期显示，不按旧下标漂移', (t) async {
    store = LedgerStore.memory();
    addTearDown(store.dispose);
    final past = DateTime(2026, 12, 30);
    await store.save(
      Tx(
        id: 'old',
        categoryId: 'group0.0',
        income: false,
        cents: 600,
        date: past,
        note: '跨年看同一天',
      ),
    );
    DateTime? opened;
    Future<void> refresh(DateTime date) async {
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [midnightBeat]),
          home: Scaffold(
            body: StudioOverview(
              summary: OverviewSummary(store.book, date),
              store: store,
              onSettings: () {},
              onStats: () {},
              onBudget: () {},
              onBills: (q) => opened = q.range?.start,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    await refresh(DateTime(2026, 12, 31));
    await tap(t, find.text('每日金额'));
    await refresh(DateTime(2027, 1, 1));
    await tap(t, find.text('12 月 30 日 · 周三'));
    expect(find.textContaining('跨年看同一天'), findsOneWidget);
    await refresh(DateTime(2027, 1, 2));
    await tap(t, find.text('支出 ¥6.00'));
    expect(opened, past);
    await refresh(DateTime(2027, 1, 6));
    expect(find.textContaining('跨年看同一天'), findsNothing);
    expect(find.text('今天'), findsOneWidget);
  });

  testWidgets('隐藏金额时，预算和分组占比不再向读屏报告进度为零', (t) async {
    await open(t, Appearance.mint);
    await store.setBudget(500000);
    await t.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tap(t, find.byTooltip('隐藏金额'));
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tap(t, find.text('统计'));
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tap(t, find.byTooltip('显示金额'));
    expect(find.byType(LinearProgressIndicator), findsWidgets);
  });

  testWidgets('午夜按近七日支出下钻，只有收入时不虚构峰值', (t) async {
    await open(t, Appearance.midnight);
    await tap(t, find.text('近 7 天支出'));
    final query = t.widget<BillsPage>(find.byType(BillsPage)).initial;
    expect(query.range!.days, 7);
    expect(query.range!.end, now);
    expect(query.apply(store.book).map((row) => row.id), ['meal', 'peak']);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await store.delete('meal');
    await store.delete('peak');
    await t.pumpAndSettle();
    expect(find.text('近一周暂无支出'), findsOneWidget);
    expect(find.textContaining('工资到账'), findsOneWidget);
    expect(find.textContaining('最高'), findsNothing);
  });

  testWidgets('详细统计仍能切换四视角，关闭金额不展示图表，返回统计总览', (t) async {
    await open(t, Appearance.coast);
    await tap(t, find.text('统计'));
    await t.scrollUntilVisible(
      find.text('详细统计'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(t, find.text('详细统计'));
    for (final view in ['收支结余', '收入来源', '消费洞察', '支出结构']) {
      await tap(t, find.text(view).first);
      expect(find.text('详细统计'), findsOneWidget);
    }
    await tap(t, find.byTooltip('隐藏金额'));
    expect(find.text('显示金额和图表'), findsOneWidget);
    expect(find.textContaining('531.25', findRichText: true), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('详细统计').hitTestable(), findsOneWidget);
    await t.drag(find.byType(ListView).first, const Offset(0, 600));
    await t.pumpAndSettle();
    expect(find.text('统计分析'), findsOneWidget);
    expect(find.byTooltip('显示金额'), findsOneWidget);
    await tap(t, find.byTooltip('显示金额'));
    expect(find.text('¥531.25'), findsOneWidget);
  });

  testWidgets('周末小票大量同日记录按需构建，末尾小计能查到全天明细', (t) async {
    await open(t, Appearance.receipt, empty: true);
    final book = store.book;
    await store.replace(
      book.copyWith(
        rows: [
          for (var i = 0; i < 100; i++)
            Tx(
              id: 'row$i',
              categoryId: 'group0.0',
              income: false,
              cents: 10,
              date: DateTime(now.year, now.month, now.day, 12, i),
              note: '合成账单$i',
            ),
        ],
      ),
      expected: book,
    );
    await t.pumpAndSettle();
    expect(find.text('共 100 笔'), findsOneWidget);
    expect(find.textContaining('合成账单').evaluate().length, lessThan(25));
    await t.scrollUntilVisible(
      find.text('支出合计'),
      380,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    final total = find
        .ancestor(of: find.text('支出合计'), matching: find.byType(Row))
        .first;
    expect(
      find.descendant(
        of: total,
        matching: find.text('¥10.00', findRichText: true),
      ),
      findsOneWidget,
    );
    await tap(t, find.text('支出合计'));
    final query = t.widget<BillsPage>(find.byType(BillsPage)).initial;
    expect(query.range!.days, 1);
    expect(query.apply(store.book).length, 100);
  });

  for (final mode in [
    Appearance.mint,
    Appearance.midnight,
    Appearance.coast,
    Appearance.receipt,
  ]) {
    testWidgets('${mode.label}空账本可从引导记入第一笔并刷新当前概览', (t) async {
      await open(t, mode, empty: true);
      expect(find.text('0 天 · 0 笔记录'), findsOneWidget);
      await tap(t, find.text('记录第一笔'));
      for (final text in ['8', '保存', '返回']) {
        await tap(t, find.text(text));
      }
      await t.pump(const Duration(seconds: 2));
      expect(store.book.rows.single.cents, 800);
      expect(find.text('0 天 · 0 笔记录'), findsNothing);
      expect(find.text('−¥8.00'), findsWidgets);
    });
  }
}
