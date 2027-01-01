import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/presentation/analytics/analytics_charts.dart';
import 'package:shunshou_ledger/presentation/analytics/analytics_page.dart';
import 'package:shunshou_ledger/presentation/bills/bills_page.dart';
import 'package:shunshou_ledger/presentation/shared/studio.dart';
import 'package:shunshou_ledger/presentation/shared/ui.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/domain/filter.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/domain/report.dart';

final today = day(DateTime.now());

Tx entry(String id, String name, int cents, {DateTime? date}) {
  final category = Catalog.defaults.firstWhere(
    (c) => !c.primary && c.name == name,
  );
  return Tx(
    id: id,
    categoryId: category.id,
    income: category.income,
    cents: cents,
    date: date ?? today,
  );
}

Future<void> showAnalytics(
  WidgetTester tester,
  Book book,
  ValueChanged<BillsQuery> onBills, {
  int lens = 0,
  int period = 2,
  double width = 320,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: AnalyticsPage(
          book: book,
          onBills: onBills,
          initialLens: lens,
          initialPeriod: period,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, String label) async {
  final target = find.text(label);
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      250,
      scrollable: find.byType(Scrollable).first,
    );
  }
  if (target.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> reveal(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      300,
      scrollable: find.byType(Scrollable).first,
    );
  }
  if (target.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(
    () async =>
        Catalog.load(await rootBundle.loadString('assets/categories.json')),
  );

  testWidgets('多笔大额收入的储蓄提示不溢出', (tester) async {
    final source = entry('0', '工资收入', maxCents);
    final b = Book.empty('年结').copyWith(
      rows: [
        for (int i = 0; i < 9300; i++)
          Tx(
            id: '$i',
            categoryId: source.categoryId,
            income: true,
            cents: maxCents,
            date: today,
          ),
      ],
    );
    await showAnalytics(tester, b, (_) {}, lens: 1);
    expect(find.textContaining('能存下 ¥100.00'), findsOneWidget);
  });

  testWidgets('本年只统计选中账本年初至今天的支出，按性质进入相符的明细', (tester) async {
    final book = Book.empty('测试').copyWith(
      rows: [
        entry('meal', '早餐', 1250, date: DateTime(today.year)),
        entry(
          'hospital',
          '住院费',
          7500,
          date: DateTime(today.year, today.month, today.day, 23, 59),
        ),
        entry('leisure', '电影', 1250),
        entry('salary', '工资收入', 100000),
        entry('old', '住院费', 5500, date: DateTime(today.year, 1, 0)),
      ],
    );
    late BillsQuery query;
    await showAnalytics(tester, book, (q) => query = q);
    expect(find.text('统计分析'), findsOneWidget);
    expect(find.text('¥100.00'), findsWidgets);
    expect(find.text('75%'), findsWidgets);
    await tap(tester, '阶段专项');
    expect(query.range!.start, DateTime(today.year));
    expect(query.range!.end, today);
    expect(query.apply(book).single.id, 'hospital');
    await tap(tester, '期间总支出');
    expect(
      query.apply(book).map((t) => t.id),
      unorderedEquals(['meal', 'hospital', 'leisure']),
    );
  });

  testWidgets('按总额排序，展开前三子类和一键收起，二级按父类筛选并跳转', (tester) async {
    final book = Book.empty('测试').copyWith(
      rows: [
        entry('snack', '零食', 500),
        entry('lunch', '中餐', 1000),
        entry('supper', '晚餐', 800),
        entry('morning', '早餐', 200),
        entry('repeat', '早餐', 400),
        entry('night', '宵夜', 100),
        entry('old', '早餐', 1000, date: DateTime(today.year, today.month, 0)),
      ],
    );
    late BillsQuery query;
    await showAnalytics(tester, book, (q) => query = q, period: 0);
    expect(find.text('¥30.00'), findsWidgets);
    expect(find.text('¥25.00'), findsOneWidget);
    expect(find.text('早餐'), findsOneWidget);
    expect(find.text('宵夜'), findsNothing);
    await tap(tester, '看二级分析');
    expect(find.text('共 4 个子类'), findsOneWidget);
    expect(find.text('零食'), findsNothing);
    expect(find.text('看大类全部明细'), findsOneWidget);
    await tap(tester, '看大类全部明细');
    expect(query.apply(book), hasLength(5));
    expect(query.range!.start, DateTime(today.year, today.month));
    await tap(tester, '一级分类统计');
    await tap(tester, '一日三餐');
    expect(find.text('早餐'), findsNothing);
    await tap(tester, '全部展开');
    expect(find.text('零食'), findsOneWidget);
    await tap(tester, '全部收起');
    await tap(tester, '二级分类统计');
    await tap(tester, '全部二级');
    expect(find.text('共 5 个子类'), findsOneWidget);
    await tester.tap(find.text('一日三餐').first);
    await tester.pumpAndSettle();
    expect(find.text('共 4 个子类'), findsOneWidget);
    expect(find.text('零食'), findsNothing);
    expect(find.text('20%'), findsOneWidget); // 早餐 6 元，占全部支出 30 元的 20%。
    await tap(tester, '早餐');
    expect(query.income, false);
    expect(
      query.apply(book).map((t) => t.id),
      unorderedEquals(['morning', 'repeat']),
    );
  });

  testWidgets('320 宽空账本可直接切换四个视角和五个时段，取消自定义保留季度', (tester) async {
    final book = Book.empty('空账本');
    await showAnalytics(tester, book, (_) {});
    for (final (lens, state) in [
      ('消费洞察', '这段时间还没有支出'),
      ('收入来源', '这段时间还没有收入'),
      ('收支结余', '这段时间还没有收支记录'),
      ('支出结构', '这段时间还没有支出'),
    ]) {
      await tester.tap(find.text(lens));
      await tester.pumpAndSettle();
      expect(find.text(state), findsOneWidget);
    }
    for (final label in ['本月', '本年', '历年', '季度', '自定义']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(find.text('自定义统计范围'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    final quarter = DateTime(today.year, [1, 4, 7, 10][(today.month - 1) ~/ 3]);
    expect(
      find.textContaining('${isoDay(quarter)} 至 ${isoDay(today)}'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('按月选择收支柱，比较区间金额和储蓄率，明细只含选中月份', (tester) async {
    final jan = DateTime(today.year, 1, 8);
    final book = Book.empty('现金流').copyWith(
      rows: [
        entry('before', '早餐', 50000, date: DateTime(today.year, 1, 0)),
        entry('pay', '工资收入', 100000, date: jan),
        entry('meal', '早餐', 10000, date: jan),
        entry('shop', '超市购物', 20000, date: DateTime(today.year, 2, 20)),
        entry('after', '工资收入', 40000, date: DateTime(today.year, 3)),
      ],
    );
    late BillsQuery query;
    await showAnalytics(tester, book, (q) => query = q);
    await tap(tester, '自定义');
    await tap(tester, '1月');
    await tap(tester, '2月');
    await tap(tester, '确认范围');
    await tap(tester, '收支结余');
    expect(find.text('+¥700.00'), findsOneWidget);
    expect(find.text('储蓄率 70%'), findsOneWidget);
    expect(find.text('月度支出'), findsOneWidget);
    expect(find.text('月度收入'), findsOneWidget);
    expect(find.text('33.3%'), findsNWidgets(2));
    await tap(tester, '1月');
    expect(find.text('¥100.00'), findsOneWidget);
    await tap(tester, '查看明细');
    expect(query.range!.start, DateTime(today.year));
    expect(query.range!.end, DateTime(today.year, 1, 31));
    expect(
      query.apply(book).map((t) => t.id),
      unorderedEquals(['meal', 'pay']),
    );
    await tap(tester, '2月');
    expect(find.text('¥200.00'), findsOneWidget);
    await tap(tester, '月度支出');
    expect(query.apply(book).single.id, 'shop');
    await tap(tester, '期间总收入');
    expect(query.apply(book).single.id, 'pay');
    expect(query.range!.end, DateTime(today.year, 3, 0));
  });

  testWidgets('收入按来源和年份汇总，明细限制到选中日期，跨年不串账', (tester) async {
    final year = today.year;
    final book = Book.empty('收入').copyWith(
      rows: [
        entry('before', '工资收入', 100000, date: DateTime(year - 1, 3, 15)),
        entry('old', '所收红包', 25000, date: DateTime(year - 1, 9, 15)),
        entry('salary', '工资收入', 75000, date: DateTime(year, 1, 2, 23, 59)),
        entry('meal', '早餐', 77000, date: DateTime(year, 1, 1)),
        entry('later', '工资收入', 99000, date: DateTime(year, 1, 3)),
      ],
    );
    late BillsQuery query;
    await showAnalytics(tester, book, (q) => query = q, lens: 2, period: 3);
    expect(find.text('+¥2,990.00'), findsOneWidget);
    await tap(tester, '自定义');
    await tap(tester, '按日期范围');
    for (var month = today.month; month > 1; month--) {
      await tester.tap(find.byTooltip('上个月'));
      await tester.pumpAndSettle();
    }
    await tap(tester, '2');
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byTooltip('上个月'));
      await tester.pumpAndSettle();
    }
    await tap(tester, '15');
    await tap(tester, '确认范围');
    expect(find.text('+¥1,000.00'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    await tap(tester, '工资收入');
    expect(query.apply(book).single.id, 'salary');
    expect(query.range!.end, DateTime(year, 1, 2));
    await tap(tester, '${year - 1}年');
    expect(query.range!.start, DateTime(year - 1, 9, 15));
    expect(query.range!.end, DateTime(year - 1, 12, 31));
    expect(query.apply(book).single.id, 'old');
    await tap(tester, '支出结构');
    await tap(tester, '期间总支出');
    expect(query.apply(book).single.id, 'meal');
    expect(query.range!.end, DateTime(year, 1, 2));
  });

  testWidgets('消费次数、峰值和大额支出来自实际账单，依次下钻子类、月份和当天', (tester) async {
    final year = today.year;
    final book = Book.empty('消费').copyWith(
      rows: [
        entry('a', '早餐', 600, date: DateTime(year, 1, 1)),
        entry('b', '早餐', 900, date: DateTime(year, 1, 2)),
        entry('c', '早餐', 601, date: DateTime(year, 2, 1)),
        entry('d', '房租', 100000, date: DateTime(year, 2, 9)),
        entry('e', '房租', 55000, date: DateTime(year, 1, 2)),
        entry('f', '电影', 4000, date: DateTime(year, 2, 12)),
        entry('g', '工资收入', 800000, date: DateTime(year, 1, 2)),
      ],
    );
    late BillsQuery query;
    await showAnalytics(tester, book, (q) => query = q, lens: 3, period: 3);
    expect(find.text('3 笔 · 笔均 ¥7.00'), findsOneWidget);
    expect(find.text('¥1,046.01'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('一日三餐 · 早餐')).dy,
      lessThan(tester.getTopLeft(find.text('家庭支出 · 房租')).dy),
    );
    await tap(tester, '一日三餐 · 早餐');
    expect(
      query.apply(book).map((t) => t.id),
      unorderedEquals(['a', 'b', 'c']),
    );
    await tap(tester, '单月支出峰值');
    expect(
      query.apply(book).map((t) => t.id),
      unorderedEquals(['c', 'd', 'f']),
    );
    expect(query.range!.start, DateTime(year, 2));
    await tap(tester, '¥1,000.00');
    expect(query.apply(book).single.id, 'd');
    expect(query.range!.days, 1);
    expect(query.range!.start, DateTime(year, 2, 9));
  });

  testWidgets('320 像素下极小支出、超大金额和长分类名均不溢出，柱图可切换到表格', (tester) async {
    final original = Book.empty('大额');
    final book = original.copyWith(
      categories: [
        for (final category in original.categories)
          if (['group0', 'group0.0', 'group16.0'].contains(category.id))
            Category(
              id: category.id,
              name: '长分类名称' * 8,
              icon: category.icon,
              parentId: category.parentId,
              income: category.income,
            )
          else
            category,
      ],
      rows: [
        entry('a', '早餐', maxCents),
        entry('b', '早餐', maxCents),
        entry('c', '工资收入', 1),
        entry('d', '电影', 1),
      ],
    );
    late BillsQuery query;
    await showAnalytics(tester, book, (q) => query = q, period: 0);
    expect(find.text('¥1,999,999,999.99'), findsWidgets);
    expect(find.text('<0.1%'), findsWidgets);
    expect(find.text('>99.9%'), findsWidgets);
    await tap(tester, '二级分类统计');
    await tap(tester, '收支结余');
    expect(find.text('-¥1,999,999,999.98'), findsOneWidget);
    await tester.tap(find.byTooltip('查看收支表'));
    await tester.pumpAndSettle();
    await tap(tester, '${today.month}月${today.day}日');
    expect(query.range!.start, today);
    expect(query.range!.end, today);
    expect(query.apply(book), hasLength(4));
    await tester.tap(find.byTooltip('查看柱状图'));
    await tester.pumpAndSettle();
    await tap(tester, '收入来源');
    expect(find.text('+¥0.01'), findsWidgets);
    await tap(tester, '消费洞察');
    await tester.drag(find.byType(ListView), const Offset(0, -650));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('账本更新不保留旧金额，切换账本清除子类筛选，没有收入时不推算储蓄率', (tester) async {
    final original = Book.empty('第一本')
        .copyWith(rows: [entry('a', '早餐', 12345)]);
    final next = Book.empty('第二本').copyWith(rows: [entry('b', '电影', 2500)]);
    late BillsQuery query;
    Future<void> render(Book book) =>
        showAnalytics(tester, book, (q) => query = q, width: 520);
    await render(original);
    await tap(tester, '二级分类统计');
    await tap(tester, '一日三餐');
    await render(original.copyWith(rows: [entry('updated', '早餐', 78900)]));
    expect(find.text('¥123.45'), findsNothing);
    expect(find.text('¥789.00'), findsWidgets);
    await render(next);
    expect(find.text('全部二级'), findsNothing);
    expect(find.text('¥789.00'), findsNothing);
    await tap(tester, '收支结余');
    expect(find.text('储蓄率 —'), findsOneWidget);
    expect(find.textContaining('没有收入'), findsOneWidget);
    expect(find.text('-¥25.00'), findsOneWidget);
    await tap(tester, '期间总支出');
    expect(query.apply(next).single.id, 'b');
  });

  testWidgets('二级标签柱图支持指标切换、表格下钻，单子类展示简洁卡片', (tester) async {
    final book = Book.empty('二级柱图').copyWith(
      rows: [
        entry('a', '中餐', 1200),
        entry('b', '早餐', 300),
        entry('c', '早餐', 300),
        entry('d', '电影', 2500),
      ],
    );
    late BillsQuery query;
    await showAnalytics(tester, book, (q) => query = q, period: 0);
    await tap(tester, '全部展开');
    await tap(tester, '休闲娱乐'); // 收起
    await tap(tester, '休闲娱乐'); // 重新展开
    await tester.tap(find.text('看二级分析').first);
    await tester.pumpAndSettle();
    expect(find.text('仅 1 个二级分类，无需绘制单柱图'), findsOneWidget);
    await tap(tester, '仅 1 个二级分类，无需绘制单柱图');
    expect(query.apply(book).single.id, 'd');

    await tester.tap(find.text('一日三餐').first);
    await tester.pumpAndSettle();
    expect(find.text('一日三餐标签分析'), findsOneWidget);
    await tap(tester, '按笔数');
    expect(find.bySemanticsLabel(RegExp('早餐，2 笔.*查看明细')), findsOneWidget);
    await tap(tester, '按笔均');
    await tester.tap(find.byTooltip('查看二级表'));
    await tester.pumpAndSettle();
    expect(find.text('二级标签'), findsOneWidget);
    expect(find.text('笔均'), findsOneWidget);
    expect(find.text('¥3.00'), findsWidgets); // 早餐两笔 3 元，按笔均应显示 ¥3.00
    await tester.tap(find.text('早餐').first);
    await tester.pumpAndSettle();
    expect(query.apply(book).map((t) => t.id), unorderedEquals(['b', 'c']));
  });

  testWidgets('四项二级标签柱图在 320px 与 360px 均不触发横向滚动裁切均值标签', (tester) async {
    final book = Book.empty('四项三餐').copyWith(
      rows: [
        entry('a', '晚餐', 8800),
        entry('b', '中餐', 5200),
        entry('c', '早餐', 3300),
        entry('d', '宵夜', 2700),
      ],
    );
    for (final width in [320.0, 360.0]) {
      await showAnalytics(tester, book, (_) {}, period: 0, width: width);
      await tap(tester, '二级分类统计');
      await reveal(tester, find.text('二级标签柱状图'));
      final chartScrolls = find.descendant(
        of: find.byType(SecondaryBarChart),
        matching: find.byType(Scrollable),
      );
      final pos = tester.stateList<ScrollableState>(chartScrolls).last.position;
      expect(
        pos.maxScrollExtent,
        0,
        reason: 'width=$width 时四根柱子应完整显示，不应横向滚动裁切均值标签',
      );
    }
  });

  testWidgets('排除大额支出开关更新汇总与下钻，全被排除时保留恢复入口且切账本重置', (tester) async {
    final onlyBig = Book.empty('大额账本').copyWith(
      rows: [entry('rent', '房租', 300000), entry('pay', '工资收入', 800000)],
    );
    final mixed = Book.empty('混合账本').copyWith(
      rows: [
        entry('rent', '房租', 300000),
        entry('meal', '早餐', 1500),
        entry('pay', '工资收入', 800000),
      ],
    );
    late BillsQuery query;
    await showAnalytics(tester, mixed, (q) => query = q, period: 0);
    await tap(tester, '排除≥¥1,000');
    expect(find.text('已排除 1 笔大额支出'), findsOneWidget);
    expect(find.text('¥15.00'), findsWidgets);
    await tap(tester, '期间总支出');
    expect(query.maxExpenseCents, largeExpenseThresholdCents);
    expect(query.apply(mixed).single.id, 'meal');

    await tap(tester, '收入来源');
    await tap(tester, '期间总收入');
    expect(query.income, true);
    expect(query.maxExpenseCents, isNull);
    expect(query.apply(mixed).single.id, 'pay');

    // 全部支出均被排除时仍保留恢复入口，不会卡在空态。
    await showAnalytics(tester, onlyBig, (q) => query = q, period: 0);
    await tap(tester, '排除≥¥1,000');
    expect(find.text('排除单笔 ≥ ¥1,000 后暂无支出'), findsOneWidget);
    await tap(tester, '恢复全部支出');
    expect(find.text('¥3,000.00'), findsWidgets);

    // 切换账本后清除排除状态；无大额支出账本不显示开关。
    await tap(tester, '排除≥¥1,000');
    await showAnalytics(
      tester,
      Book.empty('小额').copyWith(rows: [entry('m', '早餐', 800)]),
      (_) {},
      period: 0,
    );
    expect(find.text('排除≥¥1,000'), findsNothing);
  });

  testWidgets('预算消耗节奏卡支持超支与日常口径提示、表格切换，非整月或未设预算不展示', (tester) async {
    final monthStart = DateTime(today.year, today.month);
    final book = Book.empty('预算测试').copyWith(
      budget: 100000, // ¥1,000
      rows: [
        entry('big', '房租', 120000, date: monthStart),
        entry('m', '早餐', 2000, date: today),
      ],
    );
    await showAnalytics(tester, book, (_) {}, period: 0);
    expect(find.text('预算消耗节奏与预测（${today.month}月）'), findsOneWidget);
    await tester.ensureVisible(find.textContaining('已超预算'));
    expect(find.textContaining('超支 ¥220.00'), findsWidgets);
    await tap(tester, '排除≥¥1,000');
    await tester.ensureVisible(find.textContaining('日常口径'));
    expect(find.textContaining('余 ¥980.00'), findsOneWidget);
    await tester.tap(find.byTooltip('查看预算表'));
    await tester.pumpAndSettle();
    expect(find.text('1日'), findsOneWidget);

    // 多月范围不展示预算节奏卡。
    await tap(tester, '本年');
    expect(find.text('预算消耗节奏与预测（${today.month}月）'), findsNothing);

    // 未设预算不展示预算节奏卡。
    await showAnalytics(tester, book.copyWith(budget: 0), (_) {}, period: 0);
    expect(find.text('预算消耗节奏与预测（${today.month}月）'), findsNothing);
  });

  testWidgets('消费洞察支持热力图切月、星期、金额分档和二八集中度下钻', (tester) async {
    final year = today.year;
    final janDay = DateTime(year, 1, 5);
    final febDay = DateTime(year, 2, 10);
    final book = Book.empty('洞察').copyWith(
      rows: [
        entry('a', '早餐', 1500, date: janDay),
        entry('b', '中餐', 3500, date: febDay),
        entry('c', '电影', 12000, date: febDay),
        entry('d', '房租', 150000, date: febDay),
      ],
    );
    late BillsQuery query;
    await showAnalytics(tester, book, (q) => query = q, lens: 3, period: 3);

    Finder heatmapMonth(String label) => find.descendant(
      of: find.byType(DailyHeatmapCard),
      matching: find.text(label),
    );
    await reveal(tester, find.text('每日消费热力图'));
    expect(heatmapMonth('$year年2月'), findsOneWidget);
    await reveal(tester, find.byTooltip('上个月'));
    await tester.tap(find.byTooltip('上个月'));
    await tester.pumpAndSettle();
    expect(heatmapMonth('$year年1月'), findsOneWidget);
    await reveal(tester, find.byTooltip('查看日历表'));
    await tester.tap(find.byTooltip('查看日历表'));
    await tester.pumpAndSettle();
    await tap(tester, '1月5日 · 1 笔');
    expect(query.range!.start, janDay);
    expect(query.range!.end, janDay);
    expect(query.apply(book).single.id, 'a');

    await reveal(tester, find.text('星期分布（工作日 vs 周末）'));
    await tap(tester, '总额');
    await tap(tester, '笔数');
    await reveal(tester, find.byTooltip('查看星期表'));
    await tester.tap(find.byTooltip('查看星期表'));
    await tester.pumpAndSettle();
    const wk = ['一', '二', '三', '四', '五', '六', '日'];
    await tap(tester, '周${wk[janDay.weekday - 1]}');
    expect(query.weekdays, {janDay.weekday});
    expect(query.apply(book).map((t) => t.id), contains('a'));

    await reveal(tester, find.text('金额分档分布'));
    await tap(tester, '按金额');
    await reveal(tester, find.byTooltip('查看分档表'));
    await tester.tap(find.byTooltip('查看分档表'));
    await tester.pumpAndSettle();
    await tap(tester, '¥20–50');
    expect(query.minExpenseCents, 2000);
    expect(query.maxExpenseCents, 5000);
    expect(query.apply(book).single.id, 'b');

    await reveal(tester, find.text('二八集中度'));
    expect(find.textContaining('前 1 个二级分类'), findsOneWidget);
    final paretoRent = find.bySemanticsLabel(RegExp('^房租，¥1,500.00'));
    await reveal(tester, paretoRent);
    await tester.tap(paretoRent);
    await tester.pumpAndSettle();
    expect(query.apply(book).single.id, 'd');
  });

  test('小额刻度保留有效小数且不会重复取整为相同标签', () {
    final sub = chartTicks(0.50, targetCount: 3);
    expect(sub.ticks.map((v) => formatAxisTick(v)).toList(), [
      '0',
      '0.2',
      '0.4',
      '0.6',
    ]);
    final penny = chartTicks(0.01, targetCount: 3);
    expect(
      penny.ticks.map((v) => formatAxisTick(v)).toSet().length,
      penny.ticks.length,
    );
    final avg = chartTicks(1.50, targetCount: 3);
    expect(
      avg.ticks.map((v) => formatAxisTick(v)).toSet().length,
      avg.ticks.length,
    );
  });

  testWidgets('热力图跨期间切月不串月，二八集中度超过12项可展开至80%节点', (tester) async {
    final children = Catalog.defaults
        .where((c) => !c.primary && !c.income)
        .take(16)
        .toList();
    final y = today.year;
    final book = Book.empty('多分类').copyWith(
      rows: [
        for (final (i, c) in children.indexed)
          Tx(
            id: 'c$i',
            categoryId: c.id,
            income: false,
            cents: 1000,
            date: DateTime(y, 1, 1),
          ),
        entry('old', '早餐', 500, date: DateTime(y - 1, 11, 5)),
      ],
    );
    Finder heatmapMonth(String label) => find.descendant(
      of: find.byType(DailyHeatmapCard),
      matching: find.text(label),
    );
    await showAnalytics(tester, book, (_) {}, lens: 3, period: 3);
    await reveal(tester, find.text('每日消费热力图'));
    expect(heatmapMonth('$y年1月'), findsOneWidget);
    await reveal(tester, find.byTooltip('上个月'));
    await tester.tap(find.byTooltip('上个月'));
    await tester.pumpAndSettle();
    expect(heatmapMonth('${y - 1}年12月'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('本月'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tap(tester, '本月');
    await reveal(tester, find.text('每日消费热力图'));
    expect(heatmapMonth('$y年1月'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('历年'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tap(tester, '历年');
    await reveal(tester, find.text('每日消费热力图'));
    expect(heatmapMonth('$y年1月'), findsOneWidget);

    await reveal(tester, find.text('二八集中度'));
    expect(find.textContaining('前 13 个二级分类（共 16 个）'), findsOneWidget);
    await tap(tester, '展开至 80% 节点（其余 1 项）');
    expect(find.bySemanticsLabel(RegExp('跨过80%')), findsOneWidget);
  });

  testWidgets('全部七套主题在 320px 下渲染全部六项新图表无溢出，隐藏金额时遮蔽图表与筛选差额', (tester) async {
    final monthStart = DateTime(today.year, today.month);
    final book = Book.empty('多主题').copyWith(
      budget: 200000,
      rows: [
        entry('r', '房租', 150000, date: monthStart),
        entry('m', '早餐', 1200, date: today),
        entry('l', '中餐', 3500, date: today),
        entry('d', '晚餐', 4500, date: today),
        entry('v', '电影', 6000, date: today),
      ],
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final p in [
      porcelain,
      night,
      cartoon,
      mintSpace,
      midnightBeat,
      blueCoast,
      weekendReceipt,
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [p]),
          home: Scaffold(
            body: AnalyticsPage(
              key: ValueKey(p),
              book: book,
              onBills: (_) {},
              initialPeriod: 0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('二级分类统计'),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tap(tester, '二级分类统计');
      await reveal(tester, find.text('二级标签柱状图'));
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('消费洞察'),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tap(tester, '消费洞察');
      await reveal(tester, find.text('每日消费热力图'));
      if (p.brightness == Brightness.dark) {
        expect(find.textContaining('颜色越亮支出越高'), findsOneWidget);
      }
      await reveal(tester, find.text('二八集中度'));
      expect(tester.takeException(), isNull);
    }

    // 交互主题开启隐藏金额时，排除大额开关、全部新图表与排除差额笔数均不可见。
    await tester.pumpWidget(
      AmountPrivacy(
        child: MaterialApp(
          theme: ThemeData(extensions: const [mintSpace]),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Column(
                children: [
                  TextButton(
                    onPressed: ctx.toggleAmounts,
                    child: const Text('切隐私'),
                  ),
                  Expanded(
                    child: AnalyticsPage(
                      book: book,
                      onBills: (_) {},
                      initialPeriod: 0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, '排除≥¥1,000');
    expect(find.textContaining('4 笔'), findsOneWidget);
    await tester.tap(find.text('切隐私'));
    await tester.pumpAndSettle();
    expect(find.text('显示金额和图表'), findsOneWidget);
    expect(find.textContaining('5 笔'), findsOneWidget);
    expect(find.text('排除≥¥1,000'), findsNothing);
    expect(find.textContaining('预算消耗节奏'), findsNothing);
  });

  testWidgets('明细页显示金额与星期筛选胶囊，支持移除且切收入清除金额区间', (tester) async {
    final targetDate = DateTime(today.year, today.month, 2);
    const wk = ['一', '二', '三', '四', '五', '六', '日'];
    final wkLabel = '周${wk[targetDate.weekday - 1]}';
    final store = LedgerStore.memory();
    await store.save(entry('a', '早餐', 1500, date: targetDate));
    await store.save(entry('b', '中餐', 3500, date: targetDate));
    await store.save(entry('c', '工资收入', 50000, date: targetDate));
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Future<void> pumpBills(BillsQuery initial) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BillsPage(
              key: UniqueKey(),
              store: store,
              clock: () => today,
              initial: initial,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpBills(
      BillsQuery(
        income: false,
        minExpenseCents: 2000,
        maxExpenseCents: 5000,
        weekdays: {targetDate.weekday},
      ),
    );
    expect(find.text('支出 ¥20–50'), findsOneWidget);
    expect(find.text(wkLabel), findsOneWidget);
    expect(find.text('¥35.00'), findsNWidgets(2)); // 汇总与明细行各一处
    expect(find.text('¥15.00'), findsNothing);

    await tester.tap(find.text('支出 ¥20–50'));
    await tester.pumpAndSettle();
    expect(find.text('支出 ¥20–50'), findsNothing);
    expect(find.text('¥15.00'), findsOneWidget);

    await tester.tap(find.text(wkLabel));
    await tester.pumpAndSettle();
    expect(find.text(wkLabel), findsNothing);

    await pumpBills(
      const BillsQuery(
        income: false,
        minExpenseCents: 2000,
        maxExpenseCents: 5000,
      ),
    );
    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    expect(find.text('支出 ¥20–50'), findsNothing);
    await tester.tap(find.text('支出'));
    await tester.pumpAndSettle();
    expect(find.text('¥15.00'), findsOneWidget);

    await pumpBills(const BillsQuery(weekdays: {}));
    expect(find.text('无匹配星期'), findsOneWidget);
    await tester.tap(find.text('无匹配星期'));
    await tester.pumpAndSettle();
    expect(find.text('无匹配星期'), findsNothing);
    expect(find.text('¥15.00'), findsOneWidget);
  });
}
