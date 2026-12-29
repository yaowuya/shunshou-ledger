import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/presentation/analytics/analytics_page.dart';
import 'package:shunshou_ledger/domain/filter.dart';
import 'package:shunshou_ledger/domain/ledger.dart';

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
  if (target.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(target);
  }
  await tester.tap(target);
  await tester.pumpAndSettle();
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
    await tap(tester, '看大类明细');
    expect(query.apply(book), hasLength(5));
    expect(query.range!.start, DateTime(today.year, today.month));
    await tap(tester, '一日三餐');
    expect(find.text('早餐'), findsNothing);
    await tap(tester, '全部展开');
    expect(find.text('零食'), findsOneWidget);
    await tap(tester, '全部收起');
    await tap(tester, '二级分类统计');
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
}
