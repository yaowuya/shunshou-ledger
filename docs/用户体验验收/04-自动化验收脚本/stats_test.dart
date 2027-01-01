// 在 Flutter 测试窗口操作真实页面。除文件重开场景用临时目录外，每个场景使用独立内存账本。
// DateTime.now 读取宿主日期。模拟前后台、鼠标、按键和语义不代表真机体验。
import 'dart:io';
import 'dart:ui' show PointerDeviceKind, SemanticsAction, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bill_checks.dart';
import 'navigation.dart';

import 'package:shunshou_ledger/presentation/analytics/analytics_page.dart';
import 'package:shunshou_ledger/presentation/bills/bills_page.dart';
import 'package:shunshou_ledger/presentation/bills/studio_bills.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/presentation/shared/ui.dart';

final today = day(DateTime.now());
final year = today.year;
DateTime date(int month, [int d = 1]) => DateTime(year, month, d);
DateTime offset(int n) => date(today.month, today.day + n);
final monthStart = date(today.month);
final lastMonth = date(today.month, 0);
final yearStart = date(1);
final lastYear = date(1, 0);
final quarterStart = date([1, 4, 7, 10][(today.month - 1) ~/ 3]);
String shortDay(DateTime d) => '${two(d.month)}/${two(d.day)}';

typedef ReportItem = ({String category, int cents, DateTime when});
ReportItem item(String category, num yuan, [DateTime? when]) =>
    (category: category, cents: (yuan * 100).round(), when: when ?? today);
ReportItem meal(num yuan, [DateTime? when]) => item('早餐', yuan, when);
ReportItem pay(num yuan, [DateTime? when]) => item('工资收入', yuan, when);
ReportItem movie(num yuan, [DateTime? when]) => item('电影', yuan, when);

Finder inside(Finder root, Finder f) => find.descendant(of: root, matching: f);
Finder nearest(Finder f, Type type) =>
    find.ancestor(of: f, matching: find.byType(type)).first;
Finder labeled(String text) => nearest(find.text(text), InkWell);
Finder pill(String text) =>
    find.byWidgetPredicate((w) => w is Pill && w.label == text);
Finder get sheetRoot => find.byType(BottomSheet);
Finder inSheet(String text) => inside(sheetRoot, find.text(text));
Finder gridText(String text) => inside(find.byType(GridView), find.text(text));
void present(String text) => expect(find.text(text), findsOneWidget);
void absent(String text) => expect(find.text(text), findsNothing);
void contents(Finder root, List<String> texts) {
  expect(root, findsOneWidget);
  for (final text in texts) {
    expect(inside(root, find.text(text)), findsWidgets, reason: text);
  }
}

void stat(String label, String value) => contents(labeled(label), [value]);
void selected(Finder text) {
  expect(text, findsOneWidget);
  expect(
    find.ancestor(
      of: text,
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.selected == true,
      ),
    ),
    findsOneWidget,
    reason: '应选中 $text',
  );
}

void active(String label) => selected(
  pill(label).evaluate().isEmpty
      ? find.text(label)
      : inside(pill(label), find.text(label)),
);
void ordered(List<String> labels, {Finder? within}) {
  final rows = inside(
    within ?? find.byType(AnalyticsPage),
    find.byWidgetPredicate((w) => w is Text && labels.contains(w.data)),
  );
  expect(rows.evaluate().map((e) => (e.widget as Text).data), labels);
}

class ReportScreen {
  ReportScreen(this.t);
  final WidgetTester t;
  final store = LedgerStore.memory();

  // 序号与输入顺序一一对应，核对明细时同日、同名、同金额也能区分。
  Future<void> open(
    List<ReportItem> items, {
    String? via = '统计',
    String? customChild,
    Size size = const Size(410, 1060),
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    if (customChild != null) {
      await store.setCategories([
        ...store.book.categories,
        if (customChild != '工资收入')
          const Category(
            id: 'hobby',
            name: '爱好',
            icon: 'group0.0',
            income: false,
          ),
        Category(
          id: 'extra',
          name: customChild,
          icon: 'group0.0',
          income: customChild == '工资收入',
          parentId: customChild == '工资收入' ? 'group18' : 'hobby',
        ),
      ]);
    }
    for (final (i, row) in items.indexed) {
      final c = i == 0 && customChild != null
          ? store.book.cat('extra')
          : Catalog.defaults.singleWhere(
              (c) => !c.primary && c.name == row.category,
            );
      expect(c.name, row.category);
      await store.save(
        Tx(
          id: 'row$i',
          categoryId: c.id,
          income: c.income,
          cents: row.cents,
          date: row.when,
        ),
      );
    }
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
    if (via != null) await tap(via);
  }

  Future<void> tap(Object target) async {
    final f = target is String
        ? (sheetRoot.evaluate().isEmpty ? find.text(target) : inSheet(target))
        : target as Finder;
    expect(f, findsOneWidget);
    if (f.hitTestable().evaluate().isEmpty) {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
    }
    expect(f.hitTestable(), findsOneWidget, reason: '$target 不可点击');
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> go(List<Object> steps) async {
    for (final step in steps) {
      await tap(step);
    }
  }

  Future<void> back() async {
    await systemBack();
    await t.pumpAndSettle();
  }

  Future<void> resume() async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.paused,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
      await t.pump();
    }
    await t.pumpAndSettle();
  }

  void report(
    DateTime start,
    DateTime end,
    int count, {
    String? expense,
    String lens = '支出结构',
    String period = '自定义',
  }) {
    present('统计分析');
    selected(find.text(lens));
    selected(find.text(period));
    present('${isoDay(start)} 至 ${isoDay(end)} · $count 笔');
    if (expense != null) stat('期间总支出', expense);
  }

  void bills(
    List<int> ids,
    String total, {
    DateTime? from,
    DateTime? to,
    String type = '支出',
    String? category,
  }) {
    final a = from ?? monthStart, b = to ?? today;
    final range = a == b ? isoDay(a) : '${isoDay(a)} 至 ${isoDay(b)}';
    present('账单明细');
    selected(inside(find.byType(StudioBillFilters), find.text(type)));
    final tag = find.byTooltip('移除分类筛选');
    if (category == null) {
      expect(tag, findsNothing);
    } else {
      selected(inside(tag, find.text(category)));
    }
    expectBillPeriod(range, ids.length);
    expectBillSummary('共 ${ids.length} 笔 · $total');
    final actual = t.widget<BillList>(find.byType(BillList)).rows;
    expect(actual.map((r) => r.id), unorderedEquals(ids.map((i) => 'row$i')));
    if (ids.isEmpty) {
      present('没有符合条件的账单');
      present('重置筛选');
    }
  }

  // 通过可见的年月标题计算翻页次数，不访问日历私有状态。
  Future<void> turnTo(DateTime target) async {
    final title = inside(
      sheetRoot,
      find.textContaining(RegExp(r'^\d{4}年( \d+月)?$')),
    );
    final parts = RegExp(r'\d+')
        .allMatches(t.widget<Text>(title).data!)
        .map((m) => int.parse(m[0]!))
        .toList();
    final byYear = parts.length == 1;
    final n = byYear
        ? target.year - parts.first
        : (target.year - parts.first) * 12 + target.month - parts.last;
    final arrow = find.byTooltip('${n < 0 ? '上' : '下'}${byYear ? '一年' : '个月'}');
    for (var i = 0; i < n.abs(); i++) {
      await t.tap(arrow);
      await t.pump(const Duration(milliseconds: 32));
    }
    await t.pumpAndSettle();
    expect(
      inSheet('${target.year}年${byYear ? '' : ' ${target.month}月'}'),
      findsOneWidget,
    );
  }

  Future<void> choose(DateTime a, DateTime? b, {required bool months}) async {
    await tap('自定义');
    await tap(months ? '按月份范围' : '按日期范围');
    for (final d in [a, ?b]) {
      await turnTo(d);
      await tap(months ? '${d.month}月' : '${d.day}');
    }
    await tap('确认范围');
    absent('自定义统计范围');
  }

  Future<void> days(DateTime a, [DateTime? b]) => choose(a, b, months: false);
  Future<void> months(DateTime a, [DateTime? b]) => choose(a, b, months: true);

  void preview(String a, String b, {bool months = false}) {
    final unit = months ? '月份' : '日期';
    for (final (side, value) in [('开始', a), ('结束', b)]) {
      contents(nearest(inSheet('$side$unit'), Column), [value]);
    }
    final button = t.widget<FilledButton>(
      nearest(inSheet('确认范围'), FilledButton),
    );
    expect(button.onPressed != null, a != '请选择');
  }

  void cell(String label, Color? background, {Color? foreground}) {
    final text = inSheet(label);
    final box = t.widget<Container>(nearest(text, Container));
    expect((box.decoration as BoxDecoration).color, background, reason: label);
    if (foreground != null) {
      expect(t.widget<Text>(text).style!.color, foreground);
    }
    if (background == ink) selected(text);
  }

  Future<void> save() async {
    await tap('保存');
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
  }
}

void scenario(String title, Future<void> Function(ReportScreen) body) {
  testWidgets(title, (t) async {
    await body(ReportScreen(t));
    expect(t.takeException(), isNull);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(
    () async =>
        Catalog.load(await rootBundle.loadString('assets/categories.json')),
  );
  _periods();
  _calendar();
  _entryDates();
  _structure();
  _cash();
  _chart();
  _income();
  _habits();
  _returnTrips();
}

void _periods() {
  for (final (name, via, rows, period, count, amount) in [
    (
      'D01 底栏默认本月支出',
      '统计',
      [
        meal(8, monthStart),
        pay(500),
        movie(30, lastYear),
        meal(6, lastMonth),
        meal(7, offset(1)),
      ],
      '本月',
      2,
      '¥8.00',
    ),
    (
      'D02 环图中央查看本月支出',
      '${today.month}月',
      [meal(8), meal(6, lastMonth)],
      '本月',
      1,
      '¥8.00',
    ),
    (
      'D03 年度支出卡排除去年',
      '$year年支出 ›',
      [meal(20, yearStart), movie(30, lastYear)],
      '本年',
      1,
      '¥20.00',
    ),
  ]) {
    scenario(name, (s) async {
      await s.open(rows, via: via);
      s.report(
        period == '本月' ? monthStart : yearStart,
        today,
        count,
        period: period,
        expense: amount,
      );
    });
  }
  scenario('D04 从概览查本月收入', (s) async {
    await s.open([pay(500), pay(600, lastMonth)], via: '本月收入 ›');
    s.report(monthStart, today, 1, period: '本月', lens: '收入来源');
    stat('期间总收入', '+¥500.00');
  });
  for (final (name, lens, rows, missing, hidden) in [
    ('D10 只有收入时隐藏消费洞察', '消费洞察', [pay(500)], '支出', ['高频消费排行', '单月支出峰值', '大额支出']),
    (
      'D11 只有收入时隐藏支出分类和占比',
      '支出结构',
      [pay(500)],
      '支出',
      ['一级分类统计', '二级分类统计', '刚性必要', '阶段专项', '弹性可调'],
    ),
    (
      'D12 只有支出时隐藏收入构成和年度记录',
      '收入来源',
      [movie(25)],
      '收入',
      ['期间总收入', '收入构成', '年度收入记录'],
    ),
  ]) {
    scenario(name, (s) async {
      await s.open(rows);
      await s.tap('本月');
      if (lens == '消费洞察') await s.tap('收入来源');
      await s.tap(lens);
      s.report(monthStart, today, 1, period: '本月', lens: lens);
      present('这段时间还没有$missing');
      hidden.forEach(absent);
      await s.tap('季度');
      s.report(quarterStart, today, 1, period: '季度', lens: lens);
    });
  }
  scenario('D13 D14 本年无记录后切历年找回旧账', (s) async {
    await s.open([meal(8, lastYear)]);
    await s.tap('本年');
    s.report(yearStart, today, 0, period: '本年');
    present('换个时间范围，或记一笔再来看看。');
    for (final x in ['¥8.00', '一日三餐', '早餐']) {
      absent(x);
    }
    await s.tap('历年');
    absent('换个时间范围，或记一笔再来看看。');
    absent('这段时间还没有支出');
    s.report(lastYear, today, 1, period: '历年', expense: '¥8.00');
  });
  scenario('D15 空统计新增第一笔工资保留本月收入视角', (s) async {
    await s.open([]);
    await s.go(['本月', '收入来源']);
    present('这段时间还没有收入');
    await s.go(['记一笔', '收入', gridText('工资收入'), '5', '0', '0']);
    await s.save();
    await s.tap('返回');
    s.report(monthStart, today, 1, period: '本月', lens: '收入来源');
    absent('这段时间还没有收入');
    contents(labeled('期间总收入'), ['1 笔收入', '+¥500.00']);
    expect(s.store.book.rows.single.cents, 50000);
  });
  for (final (label, start) in [('本月', monthStart), ('季度', quarterStart)]) {
    scenario('宿主日期下$label包含首日和今天全天，排除前一天和明天', (s) async {
      await s.open([
        meal(1, DateTime(start.year, start.month, 0, 23, 59)),
        meal(1, start),
        meal(1, DateTime(year, today.month, today.day, 23, 59, 59, 999)),
        meal(1, offset(1)),
      ]);
      await s.tap(label);
      s.report(start, today, 2, period: label, expense: '¥2.00');
      await s.tap('期间总支出');
      s.bills([1, 2], '支出 ¥2.00', from: start);
    });
  }
  scenario('D19 历年旧账止于今天', (s) async {
    final first = DateTime(year - 1, 12, 20);
    await s.open([meal(10, first)]);
    await s.tap('历年');
    s.report(first, today, 1, period: '历年', expense: '¥10.00');
  });
  scenario('D20 仅未来流水的历年从今天开始', (s) async {
    await s.open([meal(10, offset(1)), meal(10, offset(2))]);
    await s.tap('历年');
    s.report(today, offset(2), 2, period: '历年', expense: '¥20.00');
  });
  scenario('D21 历年跨越过去和未来的收支结余', (s) async {
    final first = DateTime(year - 1);
    await s.open([pay(100, first), meal(20, offset(1))]);
    await s.go(['历年', '收支结余']);
    s.report(first, offset(1), 2, period: '历年', lens: '收支结余');
    stat('净结余（收入减支出）', '+¥80.00');
  });
  scenario('D22 空账本历年两端是今天', (s) async {
    await s.open([]);
    await s.tap('历年');
    s.report(today, today, 0, period: '历年');
  });
  scenario('D23 四视角沿用同一自选日期且不计次日早餐', (s) async {
    await s.open([
      pay(100, date(4, 8)),
      movie(20, date(4, 9)),
      meal(6, date(4, 10)),
    ]);
    await s.days(date(4, 8), date(4, 9));
    for (final (lens, label, amount) in [
      ('支出结构', '期间总支出', '¥20.00'),
      ('收支结余', '净结余（收入减支出）', '+¥80.00'),
      ('收入来源', '期间总收入', '+¥100.00'),
      ('消费洞察', '休闲娱乐 · 电影', '¥20.00'),
    ]) {
      await s.tap(lens);
      s.report(date(4, 8), date(4, 9), 2, lens: lens);
      stat(label, amount);
      expect(find.textContaining('早餐'), findsNothing);
    }
  });
  scenario('宿主日期下恢复前台仍只查自选的今天', (s) async {
    await s.open([meal(8), movie(25, offset(1))]);
    await s.days(today);
    s.report(today, today, 1, expense: '¥8.00');
    await s.resume();
    s.report(today, today, 1, expense: '¥8.00');
  });
}

void _calendar() {
  scenario('D30 首次自选默认当年十二个月且禁止空确认', (s) async {
    await s.open([]);
    await s.tap('自定义');
    present('自定义统计范围');
    active('按月份范围');
    present('$year年');
    for (var m = 1; m <= 12; m++) {
      expect(inSheet('$m月').hitTestable(), findsOneWidget);
    }
    s.preview('请选择', '请选择', months: true);
  });
  scenario('D31 单选闰年二月包含闰日且不串入邻月', (s) async {
    await s.open([
      for (final d in [0, 1, 29, 30]) meal(1, DateTime(2024, 2, d)),
    ]);
    await s.months(DateTime(2024, 2));
    s.report(DateTime(2024, 2), DateTime(2024, 2, 29), 2, expense: '¥2.00');
    await s.tap('期间总支出');
    s.bills(
      [1, 2],
      '支出 ¥2.00',
      from: DateTime(2024, 2),
      to: DateTime(2024, 2, 29),
    );
  });
  for (final (name, a, b, first, last) in [
    (
      'D32 跨年顺选整月',
      DateTime(2025, 11),
      DateTime(2026, 2),
      DateTime(2025, 11),
      DateTime(2026, 2, 28),
    ),
    (
      'D33 跨年倒选整月',
      DateTime(2026, 1),
      DateTime(2025, 11),
      DateTime(2025, 11),
      DateTime(2026, 1, 31),
    ),
    ('D34 两次选择四月只取整月', date(4), date(4), date(4), date(4, 30)),
  ]) {
    scenario(name, (s) async {
      await s.open([
        meal(2, first),
        meal(3, last),
        meal(4, DateTime(last.year, last.month, last.day + 1)),
      ]);
      await s.months(a, b);
      s.report(first, last, 2, expense: '¥5.00');
    });
  }
  scenario('D35 月份第三次点击从五月重新开始', (s) async {
    await s.open([meal(1, date(1)), meal(3, date(3)), meal(5, date(5, 31))]);
    await s.go(['自定义', '1月', '3月', '5月']);
    s.preview('$year年5月', '$year年5月', months: true);
    await s.tap('确认范围');
    s.report(date(5), date(5, 31), 1, expense: '¥5.00');
  });
  scenario('D36 翻年往返保留区间底色与深色端点', (s) async {
    await s.open([]);
    await s.go(['自定义', '3月', '6月']);
    void check() {
      s.preview('$year年3月', '$year年6月', months: true);
      for (final i in [3, 6]) {
        s.cell('$i月', ink, foreground: white);
      }
      for (final i in [4, 5]) {
        s.cell('$i月', mist, foreground: blue);
      }
    }

    check();
    await s.tap(find.byTooltip('下一年'));
    present('${year + 1}年');
    await s.tap(find.byTooltip('上一年'));
    check();
  });
  scenario('宿主当月自选包含月末，预设截止今天', (s) async {
    final end = date(today.month + 1, 0);
    await s.open([meal(8), meal(8, end)]);
    await s.tap('本月');
    final last = today == end;
    s.report(
      monthStart,
      today,
      last ? 2 : 1,
      period: '本月',
      expense: last ? '¥16.00' : '¥8.00',
    );
    await s.months(today);
    s.report(monthStart, end, 2, expense: '¥16.00');
  });
  scenario('D38 重开月份面板定位到跨年范围首年', (s) async {
    await s.open([]);
    await s.months(date(-1), date(2));
    await s.tap('自定义');
    active('按月份范围');
    present('${year - 1}年');
    s.preview('${year - 1}年11月', '$year年2月', months: true);
  });
  scenario('D39 切到本年后重开仍为原日范围', (s) async {
    await s.open([]);
    await s.days(date(4, 8), date(4, 10));
    await s.tap('本年');
    selected(find.text('本年'));
    await s.tap('自定义');
    active('按日期范围');
    s.preview('$year-04-08', '$year-04-10');
  });
  scenario('D42 一至三月细化为一月八至十二日', (s) async {
    await s.open([
      meal(1, date(1, 8)),
      movie(2, date(1, 12)),
      meal(4, date(3)),
    ]);
    await s.go(['自定义', '1月', '3月', '按日期范围', '8', '12', '确认范围']);
    s.report(date(1, 8), date(1, 12), 2, expense: '¥3.00');
  });
  scenario('D45 改成按月直接确认扩大到首尾整月', (s) async {
    await s.open([meal(1, date(4)), meal(2, date(5, 31)), movie(4, date(6))]);
    await s.days(date(4, 28), date(5, 2));
    s.report(date(4, 28), date(5, 2), 0);
    await s.go(['自定义', '按月份范围', '确认范围']);
    s.report(date(4), date(5, 31), 2, expense: '¥3.00');
  });
  scenario('D46 一次点选单日只含当天收支并按一天算日均', (s) async {
    await s.open([
      for (final d in [7, 8, 9]) meal(d, date(4, d)),
      pay(20, date(4, 8)),
    ]);
    await s.go(['自定义', '按日期范围']);
    await s.turnTo(date(4));
    await s.tap('8');
    s.preview('$year-04-08', '$year-04-08');
    await s.tap('确认范围');
    s.report(date(4, 8), date(4, 8), 2, expense: '¥8.00');
    stat('日均支出', '¥8.00');
  });
  scenario('D47 连点十五日不清空也不计次日', (s) async {
    await s.open([meal(15, date(4, 15)), meal(16, date(4, 16))]);
    await s.days(date(4, 15), date(4, 15));
    s.report(date(4, 15), date(4, 15), 1, expense: '¥15.00');
  });
  scenario('D48 跨月精确包含首日零点和末日深夜', (s) async {
    await s.open([
      meal(1, date(1, 30)),
      meal(1, date(1, 31)),
      meal(1, DateTime(year, 2, 1, 23, 59)),
      meal(1, date(2, 2)),
    ]);
    await s.days(date(1, 31), date(2));
    s.report(date(1, 31), date(2), 2, expense: '¥2.00');
    await s.tap('期间总支出');
    s.bills([1, 2], '支出 ¥2.00', from: date(1, 31), to: date(2));
  });
  scenario('D49 跨年倒选日期自动排序且计入两端', (s) async {
    final first = DateTime(year - 1, 9, 15);
    await s.open([pay(100, first), pay(50, date(1, 2))]);
    await s.days(date(1, 2), first);
    await s.tap('收入来源');
    s.report(first, date(1, 2), 2, lens: '收入来源');
    stat('期间总收入', '+¥150.00');
  });
  scenario('D50 重选日范围即时刷新两端和旧高亮', (s) async {
    await s.open([]);
    await s.go(['自定义', '按日期范围', '3', '6']);
    s.cell('3', ink);
    s.cell('4', mist);
    s.cell('6', ink);
    await s.tap('10');
    final start = isoDay(date(today.month, 10));
    s.preview(start, start);
    await s.tap('12');
    s.preview(start, isoDay(date(today.month, 12)));
    for (final d in [3, 4, 5, 6]) {
      s.cell('$d', today.day == d ? pale : null);
    }
    s.cell('10', ink);
    s.cell('11', mist);
    s.cell('12', ink);
  });
  scenario('宿主日历的今天提示和选中底色', (s) async {
    await s.open([]);
    await s.go(['自定义', '按日期范围']);
    final text = '${today.day}';
    s.cell(text, pale, foreground: blue);
    final a = offset(-2), b = offset(2);
    for (final d in [a, b, today]) {
      await s.turnTo(d);
      if (d == today) s.cell(text, mist, foreground: blue);
      await s.tap('${d.day}');
    }
    s.cell(text, ink, foreground: white);
    for (final d in [a, b]) {
      await s.turnTo(d);
      s.cell('${d.day}', null);
    }
  });
  scenario('D52 闰日位于星期四列且可选', (s) async {
    await s.open([meal(8, DateTime(2024, 2, 29))]);
    await s.tap('自定义');
    await s.turnTo(DateTime(2024));
    await s.go(['2月', '按日期范围']);
    ordered('日一二三四五六'.split(''), within: sheetRoot);
    expect(
      s.t.getCenter(inSheet('29')).dx,
      closeTo(s.t.getCenter(inSheet('四')).dx, 1),
    );
    await s.go(['29', '确认范围']);
    s.report(DateTime(2024, 2, 29), DateTime(2024, 2, 29), 1, expense: '¥8.00');
  });
  scenario('D53 平年二月没有二十九日且空格不可选', (s) async {
    await s.open([]);
    await s.go(['自定义', '按日期范围']);
    await s.turnTo(DateTime(2025, 2));
    present('28');
    for (final d in [29, 30, 31]) {
      absent('$d');
    }
    await s.t.tapAt(
      Offset(s.t.getCenter(inSheet('日')).dx, s.t.getCenter(inSheet('1')).dy),
    );
    await s.t.pumpAndSettle();
    s.preview('请选择', '请选择');
  });
  scenario('D54 清空后不可确认且停在原月', (s) async {
    await s.open([]);
    await s.days(date(3, 8), date(3, 10));
    await s.go(['自定义', '清空']);
    s.preview('请选择', '请选择');
    for (final d in [8, 9, 10]) {
      s.cell('$d', today == date(3, d) ? pale : null);
    }
    await s.t.tap(inSheet('确认范围'));
    await s.t.pumpAndSettle();
    present('自定义统计范围');
    present('$year年 3月');
    s.preview('请选择', '请选择');
  });
  scenario('D55 清空月份后新选六月可确认', (s) async {
    await s.open([meal(2, date(2)), meal(4, date(4)), meal(6, date(6))]);
    await s.go(['自定义', '2月', '4月', '清空', '6月']);
    s.preview('$year年6月', '$year年6月', months: true);
    await s.tap('确认范围');
    s.report(date(6), date(6, 30), 1, expense: '¥6.00');
  });
  scenario('D56 关闭清空后的面板恢复上次确认值', (s) async {
    await s.open([meal(8, date(3, 8)), meal(10, date(3, 10))]);
    await s.days(date(3, 8), date(3, 10));
    await s.go(['自定义', '清空', find.byTooltip('关闭')]);
    s.report(date(3, 8), date(3, 10), 2, expense: '¥18.00');
    await s.tap('自定义');
    s.preview('$year-03-08', '$year-03-10');
  });
  scenario('D57 点遮罩放弃临时月份保留本年', (s) async {
    await s.open([meal(8, yearStart)]);
    await s.tap('本年');
    s.report(yearStart, today, 1, period: '本年', expense: '¥8.00');
    await s.go(['自定义', '2月']);
    await s.t.tapAt(const Offset(10, 10));
    await s.t.pumpAndSettle();
    absent('自定义统计范围');
    s.report(yearStart, today, 1, period: '本年', expense: '¥8.00');
  });
  scenario('D58 系统返回丢弃日选择保留整月模式', (s) async {
    await s.open([meal(8, date(4))]);
    await s.months(date(4));
    await s.go(['自定义', '按日期范围', '5']);
    await s.back();
    absent('自定义统计范围');
    s.report(date(4), date(4, 30), 1, expense: '¥8.00');
    await s.tap('自定义');
    active('按月份范围');
    s.preview('$year年4月', '$year年4月', months: true);
  });
  scenario('D59 下拉拖动条放弃临时跨年月份', (s) async {
    await s.open([meal(8, lastYear), movie(10, offset(1))]);
    await s.tap('历年');
    s.report(lastYear, offset(1), 2, period: '历年', expense: '¥18.00');
    await s.go(['自定义', '2月', find.byTooltip('上一年'), '11月']);
    final handle = s.t.getRect(sheetRoot).topCenter + const Offset(0, 16);
    await s.t.dragFrom(handle, const Offset(0, 430));
    await s.t.pumpAndSettle();
    absent('自定义统计范围');
    s.report(lastYear, offset(1), 2, period: '历年', expense: '¥18.00');
  });
  scenario('D60 模拟后台恢复保留首选日', (s) async {
    await s.open([]);
    await s.go(['自定义', '按日期范围', '8']);
    await s.resume();
    final first = date(today.month, 8);
    s.preview(isoDay(first), isoDay(first));
    await s.go(['12', '确认范围']);
    s.report(first, date(today.month, 12), 0);
  });
  for (final (name, edge, arrow, monthArrow) in [
    ('D61 不早于一九零零年元旦', DateTime(1900), '上一年', '上个月'),
    ('D62 不晚于二一零零年末', DateTime(2100, 12, 31), '下一年', '下个月'),
  ]) {
    scenario(name, (s) async {
      await s.open([meal(9, edge)]);
      await s.tap('自定义');
      await s.turnTo(edge);
      await s.tap(find.byTooltip(arrow));
      present('${edge.year}年');
      await s.go(['${edge.month}月', '按日期范围', find.byTooltip(monthArrow)]);
      present('${edge.year}年 ${edge.month}月');
      await s.go(['${edge.day}', '确认范围']);
      s.report(edge, edge, 1, expense: '¥9.00');
    });
  }
  scenario('D63 模拟窄屏六行日历滑到末行和确认按钮', (s) async {
    final d = DateTime(2026, 5, 31);
    await s.open([meal(3, d)], size: const Size(320, 480));
    await s.go(['自定义', '按日期范围']);
    await s.turnTo(d);
    final grid = inside(sheetRoot, find.byType(GridView));
    await s.t.drag(grid, const Offset(0, -160));
    await s.t.pumpAndSettle();
    expect(inSheet('31').hitTestable(), findsOneWidget);
    await s.tap('31');
    await s.t.drag(grid, const Offset(0, -130));
    await s.t.pumpAndSettle();
    expect(inSheet('确认范围').hitTestable(), findsOneWidget);
    expect(
      s.t.getBottomLeft(nearest(inSheet('确认范围'), FilledButton)).dy,
      lessThanOrEqualTo(480),
    );
    await s.tap('确认范围');
    s.report(d, d, 1, expense: '¥3.00');
  });
}

void _entryDates() {
  final calendar = find.byIcon(Icons.calendar_month_outlined);
  scenario('D64 记账日历定位昨天且提供单日快捷项', (s) async {
    await s.open([], via: '记一笔');
    await s.go(['昨天', calendar]);
    final y = offset(-1);
    present('选择日期');
    present('${y.year}年 ${y.month}月');
    s.cell('${y.day}', ink, foreground: white);
    for (final label in ['今天', '昨天', '前天', '上周日']) {
      expect(inSheet(label), findsOneWidget);
    }
    selected(inSheet('昨天'));
    for (final label in ['开始日期', '结束日期', '确认范围']) {
      absent(label);
    }
  });
  scenario('D65 记账跨月选日保留分类和金额', (s) async {
    await s.open([], via: '记一笔');
    await s.go([
      gridText('早餐'),
      '1',
      '2',
      calendar,
      find.byTooltip('上个月'),
      '15',
    ]);
    absent('选择日期');
    present(shortDay(date(today.month - 1, 15)));
    selected(gridText('早餐'));
    expect(
      s.t
          .widget<TextField>(find.byKey(const ValueKey('entry-amount')))
          .controller!
          .text,
      '12',
    );
  });
  scenario('D66 从历史记录日历改为今天', (s) async {
    await s.open([], via: '记一笔');
    await s.go(['前天', calendar, '今天']);
    absent('选择日期');
    present(shortDay(today));
    selected(find.text('今天'));
  });
  for (final (label, d) in [
    ('昨天', offset(-1)),
    ('前天', offset(-2)),
    ('上周日', offset(-today.weekday)),
  ]) {
    scenario('记账日历按宿主日期补记$label并核对详情', (s) async {
      await s.open([], via: '记一笔');
      await s.go([gridText('早餐'), '8', calendar, label]);
      absent('选择日期');
      present(shortDay(d));
      await s.save();
      expect(day(s.store.book.rows.single.date), d);
      await s.go(['返回', '明细', '早餐']);
      present('账单详情');
      expect(find.textContaining('${isoDay(d)} '), findsOneWidget);
    });
  }
  scenario('D71 翻远后回到今天直接关闭日历', (s) async {
    await s.open([], via: '记一笔');
    await s.go(['昨天', calendar]);
    await s.turnTo(date(today.month - 5));
    await s.tap('回到今天');
    absent('选择日期');
    present(shortDay(today));
    selected(find.text('今天'));
  });
  scenario('D72 关闭记账日历保留前天及未保存的输入', (s) async {
    await s.open([], via: '记一笔');
    await s.go(['前天', '8', '备注']);
    await s.t.enterText(find.byKey(const ValueKey('entry-note')), '保留备注');
    await s.go(['完成', calendar, find.byTooltip('上个月'), find.byTooltip('关闭')]);
    absent('选择日期');
    present(shortDay(offset(-2)));
    selected(find.text('前天'));
    expect(
      s.t
          .widget<TextField>(find.byKey(const ValueKey('entry-amount')))
          .controller!
          .text,
      '8',
    );
    await s.tap('已备注');
    present('保留备注');
    expect(s.store.book.rows, isEmpty);
  });
  scenario('D74 连续补记去年末两笔再查当日统计', (s) async {
    await s.open([], via: '记一笔');
    await s.tap(calendar);
    await s.turnTo(lastYear);
    await s.go(['31', gridText('早餐'), '8']);
    await s.save();
    present('12/31');
    await s.go([gridText('中餐'), '2', '0']);
    await s.save();
    await s.go(['返回', '统计']);
    await s.days(lastYear);
    s.report(lastYear, lastYear, 2, expense: '¥28.00');
    stat('早餐', '¥8.00');
    stat('中餐', '¥20.00');
  });
  scenario('D75 编辑账单仅改日期保留原始时分和编号', (s) async {
    await s.open([
      meal(8, DateTime(year, today.month, today.day - 1, 8, 35)),
    ], via: '明细');
    await s.go(['早餐', '编辑这笔', '前天']);
    await s.save();
    await s.tap('返回');
    present('账单详情');
    present('${isoDay(offset(-2))} 08:35');
    expect(s.store.book.rows.single.id, 'row0');
    expect(
      s.store.book.rows.single.date,
      DateTime(year, today.month, today.day - 2, 8, 35),
    );
  });
  scenario('D76 复制上月房租按今天登记并保留旧账', (s) async {
    await s.open([item('房租', 800, lastMonth)], via: '明细');
    await s.go(['房租', '再记一笔']);
    present(shortDay(today));
    selected(find.text('今天'));
    await s.save();
    final rows = s.store.book.rows;
    expect(rows, hasLength(2));
    expect(day(rows.first.date), today);
    expect(rows.first.id, isNot('row0'));
    expect(rows.last.id, 'row0');
    expect(rows.last.date, lastMonth);
    expect(rows.map((r) => r.cents), everyElement(80000));
    expect(rows.first.categoryId, rows.last.categoryId);
  });
  scenario('D78 明细近七天带入纯日期面板', (s) async {
    await s.open([meal(8)], via: '明细');
    await chooseBillPeriod(s.t, '近 7 天');
    await chooseBillPeriod(s.t, '自定义日期');
    present('选择日期范围');
    absent('按月份范围');
    absent('按日期范围');
    s.preview(isoDay(offset(-6)), isoDay(today));
    expect(inside(sheetRoot, find.byType(GridView)), findsOneWidget);
  });
  scenario('D79 明细单日只保留昨天的三餐支出', (s) async {
    final y = offset(-1);
    await s.open([meal(8, y), movie(20, y), meal(6)], via: '明细');
    await s.tap('支出');
    await showBillFilters(s.t);
    await s.tap(pill('一日三餐'));
    await hideBillFilters(s.t);
    await chooseBillPeriod(s.t, '自定义日期');
    await s.turnTo(y);
    await s.go(['${y.day}', '确认范围']);
    s.bills([0], '支出 ¥8.00', from: y, to: y, category: '一日三餐');
    final prefix = y.year == today.year ? '' : '${y.year} 年 ';
    expect(
      inside(
        find.byTooltip('选择范围'),
        find.text('$prefix${y.month} 月 ${y.day} 日'),
      ),
      findsOneWidget,
    );
    present('早餐');
    absent('电影');
  });
  scenario('D80 明细清空未确认系统返回仍为本月收入', (s) async {
    await s.open([pay(500), pay(400, lastMonth), meal(8)], via: '明细');
    await s.tap('收入');
    await chooseBillPeriod(s.t, '本月');
    await chooseBillPeriod(s.t, '自定义日期');
    await s.tap('清空');
    s.preview('请选择', '请选择');
    await s.back();
    absent('选择日期范围');
    s.bills([0], '收入 +¥500.00', from: monthStart, type: '收入');
    await s.tap(find.byTooltip('选择范围'));
    selected(inside(find.byType(StudioRangeChoice), find.text('本月')));
  });
}

void _structure() {
  Finder segments() =>
      inside(nearest(find.text('期间总支出'), Panel), find.byType(ColoredBox));
  scenario('D81 三种支出性质的分段顺序颜色及宽度与占比一致', (s) async {
    await s.open([
      meal(12.5, yearStart),
      item('住院费', 75),
      movie(12.5),
      pay(1000),
    ]);
    await s.tap('本年');
    stat('刚性必要', '12.5%');
    stat('阶段专项', '75%');
    stat('弹性可调', '12.5%');
    final bars = segments();
    expect(s.t.widgetList<ColoredBox>(bars).map((w) => w.color), [
      blue,
      orange,
      green,
    ]);
    final widths = [for (var i = 0; i < 3; i++) s.t.getSize(bars.at(i)).width];
    expect(widths[1], closeTo(widths[0] * 6, 0.1));
    expect(widths[2], closeTo(widths[0], 0.1));
  });
  scenario('D83 支出结构日均下钻整段支出', (s) async {
    await s.open([
      meal(10, date(5)),
      pay(30, date(5, 3)),
      movie(8, date(5, 4)),
    ]);
    await s.days(date(5), date(5, 3));
    stat('日均支出', '¥3.33');
    await s.tap('日均支出');
    s.bills([0], '支出 ¥10.00', from: date(5), to: date(5, 3));
  });
  for (final (name, nature, include, exclude) in [
    (
      'D84 刚性包含七个大类',
      '刚性必要',
      ['早餐', '买菜', '地铁', '房租', '宝宝用品', '房贷', '手机话费'],
      [movie(1), pay(50)],
    ),
    (
      'D86 专项包含五个大类',
      '阶段专项',
      ['孕期费用', '住院费', '装修材料', '请客', '住宿费'],
      [item('房租', 1)],
    ),
    (
      'D87 弹性包含自建分类和其他支出',
      '弹性可调',
      ['画材', '超市购物', '电影', '消费', '其他支出'],
      [meal(1)],
    ),
  ]) {
    scenario(name, (s) async {
      await s.open([
        for (final c in include) item(c, 1),
        ...exclude,
      ], customChild: include.first == '画材' ? '画材' : null);
      await s.tap(nature);
      s.bills(
        [for (var i = 0; i < include.length; i++) i],
        '支出 ¥${include.length}.00',
        category: nature,
      );
    });
  }
  scenario('D88 空专项和弹性不可下钻且只有蓝段', (s) async {
    await s.open([meal(8)]);
    expect(s.t.widget<ColoredBox>(segments()).color, blue);
    for (final n in ['阶段专项', '弹性可调']) {
      stat(n, '0%');
      await s.tap(n);
      present('统计分析');
      absent('账单明细');
    }
  });
  scenario('D89 空刚性百分比不可下钻', (s) async {
    await s.open([movie(25)]);
    stat('刚性必要', '0%');
    await s.tap('刚性必要');
    present('统计分析');
    absent('账单明细');
  });
  scenario('D90 大类改名长按拖到末尾仍为刚性和餐饮', (s) async {
    await s.open([meal(8), movie(12)], via: '设置', size: const Size(520, 5200));
    await s.go(['分类与图标管理', '一日三餐']);
    await s.t.enterText(inside(sheetRoot, find.byType(TextField)), '每日用餐');
    await s.tap('保存');
    final g = await s.t.startGesture(s.t.getCenter(find.text('每日用餐')));
    await s.t.pump(const Duration(milliseconds: 650));
    await g.moveTo(s.t.getCenter(find.text('其他杂项')));
    await s.t.pump();
    await g.up();
    await s.t.pumpAndSettle();
    expect(s.store.book.groups(false).last.name, '每日用餐');
    await s.back();
    await s.tap('统计');
    contents(labeled('每日用餐'), ['刚性必要 · 1 笔', '¥8.00', '40%']);
    stat('刚性必要', '40%');
    await s.tap('收支结余');
    stat('餐饮占比', '40%');
  });
  scenario('D91 移动早餐到休闲娱乐同步更新旧账和餐饮口径', (s) async {
    await s.open(
      [meal(8), item('中餐', 12)],
      via: '设置',
      size: const Size(410, 1200),
    );
    await s.go(['分类与图标管理', '早餐', find.byType(DropdownButtonFormField<String>)]);
    await s.tap(find.text('休闲娱乐').hitTestable());
    await s.tap('保存');
    expect(s.store.book.cat('group0.0').parentId, 'group11');
    await s.back();
    await s.tap('统计');
    stat('一日三餐', '¥12.00');
    stat('休闲娱乐', '¥8.00');
    stat('弹性可调', '40%');
    await s.tap('收支结余');
    stat('餐饮占比', '60%');
  });
  scenario('D93 按总额排大类并只展开首行前三子类', (s) async {
    await s.open([
      item('零食', 5),
      item('中餐', 10),
      item('晚餐', 8),
      meal(2),
      meal(4),
      item('宵夜', 1),
    ]);
    ordered(['一日三餐', '中餐', '晚餐', '早餐', '生活开支']);
    contents(labeled('一日三餐'), ['刚性必要 · 5 笔', '¥25.00', '83.3%']);
    stat('中餐', '¥10.00');
    stat('晚餐', '¥8.00');
    stat('早餐', '¥6.00');
    present('看二级分析');
    absent('宵夜');
    absent('零食');
  });
  scenario('D95 大类明细包括排在第四的子类', (s) async {
    await s.open([
      for (final c in ['早餐', '中餐', '晚餐', '宵夜']) item(c, 1),
      item('零食', 5),
      meal(6, lastMonth),
    ]);
    await s.go(['本月', '一日三餐']);
    absent('宵夜');
    await s.tap(find.text('看二级分析').last);
    active('一日三餐');
    await s.tap('看大类全部明细');
    s.bills([0, 1, 2, 3], '支出 ¥4.00', category: '一日三餐', from: monthStart);
    present('宵夜');
  });
  scenario('D96 从早餐金额标签查本月两笔', (s) async {
    await s.open([meal(2), meal(4), item('中餐', 10), meal(6, lastMonth)]);
    await s.tap('本月');
    await s.tap(inside(labeled('早餐'), find.text('¥6.00')));
    s.bills([0, 1], '支出 ¥6.00', category: '早餐', from: monthStart);
  });
  scenario('D98 D99 D100 并排展开再全部展开和收起', (s) async {
    await s.open([meal(8), item('零食', 5), movie(3)]);
    await s.tap('生活开支');
    present('统计分析');
    present('早餐');
    present('零食');
    absent('电影');
    expect(find.text('看二级分析'), findsNWidgets(2));
    await s.tap('全部展开');
    present('全部收起');
    expect(find.text('看二级分析'), findsNWidgets(3));
    for (final x in ['早餐', '零食', '电影']) {
      present(x);
    }
    await s.tap('全部收起');
    present('全部展开');
    for (final x in ['早餐', '零食', '电影', '看二级分析']) {
      absent(x);
    }
    stat('一日三餐', '¥8.00');
    stat('生活开支', '¥5.00');
    stat('休闲娱乐', '¥3.00');
  });
  scenario('D101 唯一大类默认展开且可收起恢复', (s) async {
    await s.open([meal(8)]);
    present('早餐');
    present('看二级分析');
    await s.tap('全部收起');
    absent('早餐');
    absent('看二级分析');
    await s.tap('全部展开');
    present('早餐');
    present('看二级分析');
  });
  scenario('D104 D106 二级占比仍按全部支出计算，解除筛选恢复排序', (s) async {
    await s.open([meal(6), item('中餐', 14), movie(10)]);
    await s.go(['二级分类统计', '一日三餐']);
    active('一日三餐');
    ordered(['中餐', '早餐']);
    absent('电影');
    contents(labeled('早餐'), ['一日三餐 · 1 笔', '¥6.00', '20%']);
    await s.tap('全部二级');
    active('全部二级');
    present('共 3 个子类');
    ordered(['中餐', '电影', '早餐']);
  });
  scenario('D105 同名早餐按所属大类区分并精确下钻', (s) async {
    await s.open([meal(7), meal(8)], customChild: '早餐');
    await s.tap('二级分类统计');
    active('全部二级');
    expect(find.text('早餐'), findsNWidgets(2));
    contents(labeled('一日三餐 · 1 笔'), ['早餐', '¥8.00']);
    contents(labeled('爱好 · 1 笔'), ['早餐', '¥7.00']);
    await s.tap('爱好 · 1 笔');
    s.bills([0], '支出 ¥7.00', category: '早餐');
  });
  scenario('D107 改看历年清除二级筛选保留层级', (s) async {
    await s.open([meal(6), movie(10), item('零食', 5, lastMonth)]);
    await s.go(['本月', '二级分类统计', '一日三餐']);
    active('一日三餐');
    await s.tap('历年');
    active('二级分类统计');
    active('全部二级');
    present('共 3 个子类');
    ordered(['电影', '早餐', '零食']);
  });
  scenario('D108 自定义范围改变后重新展开金额最高的大类', (s) async {
    await s.open([meal(6, date(5)), movie(10, date(5)), meal(20, date(4))]);
    await s.months(date(5));
    await s.tap('全部展开');
    await s.tap('全部收起');
    absent('早餐');
    await s.months(date(4), date(5));
    ordered(['一日三餐', '早餐', '休闲娱乐']);
    stat('早餐', '¥26.00');
    absent('电影');
    present('看二级分析');
  });
  for (final (title, steps) in [
    ('D109 重复选择本月不重置二级筛选', <Object>['本月']),
    ('D231 取消自定义保留二级筛选', <Object>['自定义', '3月', find.byTooltip('关闭')]),
    ('D233 切换视角往返保留二级筛选', <Object>['消费洞察', '支出结构']),
  ]) {
    scenario(title, (s) async {
      final repeat = steps.first == '本月';
      await s.open([meal(repeat ? 6 : 8), movie(repeat ? 10 : 25)]);
      await s.go(['本月', '二级分类统计', '一日三餐']);
      active('一日三餐');
      await s.go(steps);
      selected(find.text('本月'));
      active('二级分类统计');
      active('一日三餐');
      present('共 1 个子类');
      present('早餐');
      absent('电影');
    });
  }
  scenario('D110 一级展开和二级筛选各自保留', (s) async {
    await s.open([meal(8), item('零食', 5)]);
    await s.go(['全部展开', '二级分类统计', '生活开支', '一级分类统计']);
    present('全部收起');
    present('早餐');
    present('零食');
    await s.tap('二级分类统计');
    active('生活开支');
    present('共 1 个子类');
    present('零食');
    absent('早餐');
  });
  scenario('D111 模拟窄屏横滑末尾大类并查看金额和箭头', (s) async {
    await s.open([
      meal(8),
      item('零食', 7),
      item('地铁', 6),
      item('房租', 5),
      item('宝宝用品', 4),
      movie(3),
    ], size: const Size(320, 900));
    await s.tap('二级分类统计');
    expect(find.text('休闲娱乐').hitTestable(), findsNothing);
    await s.t.drag(find.byType(Strip), const Offset(-450, 0));
    await s.t.pumpAndSettle();
    expect(find.text('休闲娱乐').hitTestable(), findsOneWidget);
    await s.tap('休闲娱乐');
    active('休闲娱乐');
    present('共 1 个子类');
    for (final f in [
      find.text('电影'),
      find.text('¥3.00'),
      find.byIcon(Icons.chevron_right_rounded),
    ]) {
      expect(inside(labeled('电影'), f).hitTestable(), findsOneWidget);
    }
  });
  scenario('D221 一级同额按分类顺序并默认展开一日三餐', (s) async {
    await s.open([item('买菜', 10), meal(10)]);
    ordered(['一日三餐', '生活开支']);
    stat('一日三餐', '50%');
    stat('生活开支', '50%');
    present('早餐');
    absent('买菜');
  });
  scenario('D222 同频同额的两个前三都按同一分类顺序', (s) async {
    await s.open([
      for (final x in ['宵夜', '晚餐', '中餐', '早餐']) item(x, 10),
    ]);
    stat('期间总支出', '¥40.00');
    contents(labeled('一日三餐'), ['¥40.00', '刚性必要 · 4 笔']);
    ordered(['早餐', '中餐', '晚餐']);
    absent('宵夜');
    await s.tap('消费洞察');
    ordered(['一日三餐 · 早餐', '一日三餐 · 中餐', '一日三餐 · 晚餐']);
    absent('一日三餐 · 宵夜');
  });
}

void _cash() {
  for (final (name, income, expense, net, rate, tip) in [
    (
      'D113 每百元储蓄金额与比例各自取整',
      300,
      100,
      '+¥200.00',
      '66.7%',
      '每收入 100 元，能存下 ¥66.67',
    ),
    ('D114 收支相抵时净额与储蓄率为零', 100, 100, '¥0.00', '0%', '这段时间收支相抵。'),
    ('D115 超支显示负储蓄率和缺口', 100, 250, '-¥150.00', '-150%', '支出比收入多 ¥150.00'),
    ('D119 一分钱缺口显示极小负值', 1000, 1000.01, '-¥0.01', '>-0.1%', '支出比收入多 ¥0.01'),
  ]) {
    scenario(name, (s) async {
      await s.open([pay(income), meal(expense)]);
      await s.tap('收支结余');
      contents(labeled(expense > income ? '收支缺口' : '净结余（收入减支出）'), [
        net,
        '储蓄率 $rate',
      ]);
      expect(find.textContaining(tip), findsOneWidget);
    });
  }
  scenario('D117 仅收入的储蓄率和无分母占比', (s) async {
    await s.open([pay(100)]);
    await s.tap('收支结余');
    contents(labeled('净结余（收入减支出）'), ['+¥100.00', '储蓄率 100%']);
    stat('日均支出', '¥0.00');
    stat('餐饮占比', '—');
    stat('刚性占比', '—');
  });
  scenario('D120 餐饮与弹性恰在千分之一边界', (s) async {
    await s.open([meal(1), movie(999)]);
    await s.tap('收支结余');
    stat('餐饮占比', '0.1%');
    await s.tap('支出结构');
    stat('弹性可调', '99.9%');
  });
  scenario('D121 空白日也计入日均分母并按分四舍五入', (s) async {
    await s.open([meal(1.01, date(2))]);
    await s.days(date(2), date(2, 2));
    await s.tap('收支结余');
    stat('日均支出', '¥0.51');
    expect(find.textContaining('日均支出按 2 天计算'), findsOneWidget);
  });
  scenario('D122 外出美食计刚性但不计餐饮', (s) async {
    await s.open([meal(10), item('外出美食', 20), item('房租', 30), movie(40)]);
    await s.tap('收支结余');
    stat('餐饮占比', '10%');
    stat('刚性占比', '60%');
    expect(find.textContaining('餐饮占比按一日三餐估算'), findsOneWidget);
  });
  scenario('D123 净结余金额下钻整个日范围', (s) async {
    await s.open([
      pay(100, date(1)),
      meal(10, date(1, 2)),
      movie(20, date(1, 3)),
    ]);
    await s.days(date(1), date(1, 2));
    await s.go(['收支结余', '+¥90.00']);
    s.bills(
      [0, 1],
      '支出 ¥10.00 · 收入 +¥100.00',
      type: '全部',
      from: date(1),
      to: date(1, 2),
    );
  });
  for (final (name, button, rows, total) in [
    (
      'D124 缺口下钻包含收入',
      '收支缺口',
      [pay(50), item('房租', 100)],
      '支出 ¥100.00 · 收入 +¥50.00',
    ),
    (
      'D125 零储蓄率下钻收支两笔',
      '储蓄率 0%',
      [pay(50), movie(50)],
      '支出 ¥50.00 · 收入 +¥50.00',
    ),
  ]) {
    scenario(name, (s) async {
      await s.open(rows);
      await s.go(['收支结余', button]);
      s.bills([0, 1], total, type: '全部');
    });
  }
  scenario('D126 期间总支出仅包含本季度支出', (s) async {
    await s.open([
      meal(8),
      item('买菜', 22),
      pay(500),
      movie(25, date(quarterStart.month, 0)),
    ]);
    await s.go(['季度', '收支结余', '期间总支出']);
    s.bills([0, 1], '支出 ¥30.00', from: quarterStart);
  });
  scenario('D128 选中收入柱后日均仍下钻整段支出', (s) async {
    await s.open([
      meal(10, date(1)),
      movie(20, date(1, 2)),
      pay(500, date(1, 3)),
    ]);
    await s.days(date(1), date(1, 3));
    await s.go(['收支结余', '3日', '日均支出']);
    s.bills([0, 1], '支出 ¥30.00', from: date(1), to: date(1, 3));
  });
  for (final (name, button, rows, total, category) in [
    (
      'D129 餐饮下钻只查三餐',
      '餐饮占比',
      [meal(8), item('中餐', 12), item('外出美食', 20), pay(50)],
      '支出 ¥20.00',
      '一日三餐',
    ),
    (
      'D130 刚性下钻只查刚性必要支出',
      '刚性占比',
      [meal(8), item('房租', 800), movie(25), pay(1000)],
      '支出 ¥808.00',
      '刚性必要',
    ),
  ]) {
    scenario(name, (s) async {
      await s.open(rows);
      await s.go(['收支结余', button]);
      s.bills([0, 1], total, category: category);
    });
  }
  scenario('D131 无餐饮和刚性支出时点零占比停留原页', (s) async {
    await s.open([movie(25)]);
    await s.tap('收支结余');
    for (final x in ['餐饮占比', '刚性占比']) {
      stat(x, '0%');
      await s.tap(x);
      present('统计分析');
      absent('账单明细');
    }
  });
  for (final (name, link) in [
    ('D132 零收入仍可下钻重置', '期间总收入'),
    ('D133 零支出仍可下钻', '期间总支出'),
    ('D134 零日均可下钻重置', '日均支出'),
  ]) {
    scenario(name, (s) async {
      final income = link == '期间总收入';
      await s.open([income ? movie(25) : pay(100)]);
      await s.go(['收支结余', link]);
      s.bills(
        [],
        income ? '收入 +¥0.00' : '支出 ¥0.00',
        type: income ? '收入' : '支出',
      );
      await s.tap('重置筛选');
      active('全部');
      present(income ? '电影' : '工资收入');
    });
  }
  scenario('D229 年初到今天不计明天的支出', (s) async {
    await s.open([meal(8, yearStart), pay(20), movie(10, offset(1))]);
    await s.go(['本年', '收支结余']);
    s.report(yearStart, today, 2, lens: '收支结余', period: '本年');
    stat('净结余（收入减支出）', '+¥12.00');
    await s.tap('净结余（收入减支出）');
    s.bills([0, 1], '支出 ¥8.00 · 收入 +¥20.00', type: '全部', from: yearStart);
    await s.back();
    s.report(yearStart, today, 2, lens: '收支结余', period: '本年');
    stat('净结余（收入减支出）', '+¥12.00');
  });
  scenario('宿主时区三月七至九日按三个自然日计日均', (s) async {
    await s.open([meal(30, DateTime(2026, 3, 8))]);
    await s.days(DateTime(2026, 3, 7), DateTime(2026, 3, 9));
    await s.tap('收支结余');
    stat('日均支出', '¥10.00');
    expect(find.textContaining('日均支出按 3 天计算'), findsOneWidget);
    await s.tap('8日');
    stat('每日支出', '¥30.00');
  });
  scenario('D234 连续确认两次按日自定义只保留第二次', (s) async {
    await s.open([meal(8, date(4, 8)), movie(20, date(4, 12))]);
    await s.days(date(4, 8), date(4, 10));
    s.report(date(4, 8), date(4, 10), 1, expense: '¥8.00');
    await s.go(['自定义', '12', '13', '确认范围']);
    s.report(date(4, 12), date(4, 13), 1, expense: '¥20.00');
    await s.tap('自定义');
    active('按日期范围');
    s.preview('$year-04-12', '$year-04-13');
  });
}

Finder get bars => find.byWidgetPredicate(
  (w) =>
      w is Semantics &&
      w.properties.button == true &&
      (w.properties.label?.contains('，支出') ?? false),
);
Finder bar(String label) => find.byWidgetPredicate(
  (w) =>
      w is Semantics && (w.properties.label?.startsWith('$label，支出') ?? false),
);
void currentBar(
  ReportScreen s,
  String title,
  String scale,
  String expense,
  String income,
) {
  expect(s.t.widget<Semantics>(bar(title)).properties.selected, isTrue);
  expect(
    s.t.widgetList<Semantics>(bars).where((w) => w.properties.selected == true),
    hasLength(1),
  );
  contents(nearest(find.text('查看明细'), Panel), [title, '$scale收支对比']);
  stat('$scale支出', expense);
  stat('$scale收入', income);
}

Finder get table => nearest(find.byTooltip('查看柱状图'), Panel);
void tableRows(List<String> expected) {
  final cells = inside(
    table,
    find.byType(Text),
  ).evaluate().map((e) => (e.widget as Text).data);
  expect(cells.skip(1), ['时间', '支出', '收入', ...expected]);
}

Future<void> firstMayBar(ReportScreen s) async {
  await s.months(date(5));
  await s.tap('收支结余');
  expect(bar('5月31日').hitTestable(), findsOneWidget);
  expect(bar('5月1日').hitTestable(), findsNothing);
  final chart = nearest(bar('5月31日'), SingleChildScrollView);
  for (var i = 0; i < 6 && bar('5月1日').hitTestable().evaluate().isEmpty; i++) {
    await s.t.drag(chart, const Offset(210, 0));
    await s.t.pumpAndSettle();
  }
  expect(bar('5月1日').hitTestable(), findsOneWidget);
  await s.tap(bar('5月1日'));
  currentBar(s, '5月1日', '每日', '¥8.00', '¥0.00');
}

void _chart() {
  scenario('D135 空白日保留柱位且蓝绿柱按同尺度呈现', (s) async {
    await s.open([meal(10, date(5)), pay(20, date(5))]);
    await s.days(date(5), date(5, 3));
    await s.tap('收支结余');
    ordered(['1日', '2日', '3日']);
    expect(bars, findsNWidgets(3));
    currentBar(s, '5月3日', '每日', '¥0.00', '¥0.00');
    double height(Color color) => s.t
        .getSize(
          inside(
            bar('5月1日'),
            find.byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).color == color,
            ),
          ),
        )
        .height;
    expect(height(green), greaterThan(0));
    expect(height(blue), closeTo(height(green) / 2, .1));
  });
  scenario('D136 两天跨月切为月度图且默认末月', (s) async {
    await s.open([meal(8, date(1, 31)), pay(20, date(2))]);
    await s.days(date(1, 31), date(2));
    await s.tap('收支结余');
    expect(bars, findsNWidgets(2));
    ordered(['1月', '2月']);
    currentBar(s, '$year年2月', '月度', '¥0.00', '+¥20.00');
  });
  scenario('D137 十二个月的表格倒序并保留十个空月', (s) async {
    final start = DateTime(2025, 2), end = DateTime(2026);
    await s.open([meal(10, start), pay(20, end)]);
    await s.months(start, end);
    await s.go(['收支结余', find.byTooltip('查看收支表')]);
    present('月度收支对比');
    tableRows([
      '2026年1月',
      '¥0.00',
      '+¥20.00',
      for (var m = 12; m >= 3; m--) ...['2025年$m月', '¥0.00', '¥0.00'],
      '2025年2月',
      '¥10.00',
      '¥0.00',
    ]);
  });
  scenario('D138 十三个月改为按年比较', (s) async {
    await s.open([meal(20, DateTime(2025, 12)), pay(50, DateTime(2026))]);
    await s.months(DateTime(2025), DateTime(2026));
    await s.tap('收支结余');
    expect(bars, findsNWidgets(2));
    expect(bar('2025年'), findsOneWidget);
    currentBar(s, '2026年', '年度', '¥0.00', '+¥50.00');
  });
  scenario('D139 空年份仍可选并进入全年空明细', (s) async {
    await s.open([meal(1, DateTime(2023)), meal(1, DateTime(2025))]);
    await s.months(DateTime(2023), DateTime(2025, 12));
    await s.go(['收支结余', bar('2024年')]);
    currentBar(s, '2024年', '年度', '¥0.00', '¥0.00');
    await s.tap('查看明细');
    s.bills(
      [],
      '支出 ¥0.00',
      type: '全部',
      from: DateTime(2024),
      to: DateTime(2024, 12, 31),
    );
  });
  scenario('D143 月度收入裁剪首月开始日期', (s) async {
    await s.open([
      pay(100, date(1, 5)),
      pay(100, date(1, 20)),
      meal(8, date(1, 20)),
      pay(50, date(2)),
    ]);
    await s.days(date(1, 15), date(2, 2));
    await s.go(['收支结余', '1月', '月度收入']);
    s.bills([1], '收入 +¥100.00', type: '收入', from: date(1, 15), to: date(1, 31));
  });
  scenario('D144 末月查看明细只到所选末日', (s) async {
    await s.open([
      meal(1, date(1, 31)),
      pay(20, date(2)),
      meal(2, date(2, 2)),
      meal(3, date(2, 3)),
    ]);
    await s.days(date(1, 31), date(2, 2));
    await s.go(['收支结余', '2月', '查看明细']);
    s.bills(
      [1, 2],
      '支出 ¥2.00 · 收入 +¥20.00',
      type: '全部',
      from: date(2),
      to: date(2, 2),
    );
  });
  for (final (name, link, type, ids, total) in [
    ('D145 每日查看明细包含两个方向', '查看明细', '全部', [0, 1], '支出 ¥8.00 · 收入 +¥100.00'),
    ('D146 每日支出不含收入', '每日支出', '支出', [1], '支出 ¥8.00'),
    ('D147 每日收入不含支出', '每日收入', '收入', [0], '收入 +¥100.00'),
  ]) {
    scenario(name, (s) async {
      await s.open([
        pay(100, date(1)),
        meal(8, date(1)),
        type == '收入' ? pay(20, date(1, 2)) : meal(20, date(1, 2)),
      ]);
      await s.days(date(1), date(1, 2));
      await s.go(['收支结余', '1日', link]);
      s.bills(ids, total, type: type, from: date(1), to: date(1));
    });
  }
  final june24 = DateTime(2024, 6),
      june25 = DateTime(2025, 6),
      jan25 = DateTime(2025),
      july25 = DateTime(2025, 7);
  scenario('D148 年度查看明细裁剪首年', (s) async {
    await s.open([
      pay(50, DateTime(2024, 5)),
      pay(100, june24),
      meal(8, DateTime(2024, 7)),
      pay(20, jan25),
    ]);
    await s.months(june24, june25);
    await s.go(['收支结余', bar('2024年'), '查看明细']);
    s.bills(
      [1, 2],
      '支出 ¥8.00 · 收入 +¥100.00',
      type: '全部',
      from: june24,
      to: DateTime(2024, 12, 31),
    );
  });
  for (final (name, type, rows, total) in [
    (
      'D149 末年年度支出只查上半年',
      '支出',
      [meal(10, june24), meal(20, jan25), pay(100, jan25), meal(30, july25)],
      '支出 ¥20.00',
    ),
    (
      'D150 末年年度收入只查上半年',
      '收入',
      [pay(10, june24), pay(20, jan25), meal(8, jan25), pay(30, july25)],
      '收入 +¥20.00',
    ),
  ]) {
    scenario(name, (s) async {
      await s.open(rows);
      await s.months(june24, june25);
      await s.go(['收支结余', bar('2025年'), '年度$type']);
      s.bills([1], total, type: type, from: jan25, to: DateTime(2025, 6, 30));
    });
  }
  for (final (name, m, type, total) in [
    ('D151 选中一月查零收入', 1, '收入', '收入 +¥0.00'),
    ('D227 选中二月查零支出', 2, '支出', '支出 ¥0.00'),
  ]) {
    scenario(name, (s) async {
      await s.open([meal(10, date(1)), pay(50, date(2))]);
      await s.months(date(1), date(2));
      await s.go(['收支结余', '$m月', '月度$type']);
      s.bills([], total, type: type, from: date(m), to: date(m + 1, 0));
    });
  }
  scenario('D152 点空白日柱并下钻当天', (s) async {
    await s.open([meal(10, date(1)), pay(50, date(1, 3))]);
    await s.days(date(1), date(1, 3));
    await s.go(['收支结余', bar('1月2日')]);
    currentBar(s, '1月2日', '每日', '¥0.00', '¥0.00');
    await s.tap('查看明细');
    s.bills([], '支出 ¥0.00', type: '全部', from: date(1, 2), to: date(1, 2));
  });
  scenario('D153 重复选择同一柱不改变金额或跳转', (s) async {
    await s.open([meal(10, date(1)), pay(50, date(1, 2))]);
    await s.days(date(1), date(1, 2));
    await s.tap('收支结余');
    for (var i = 0; i < 2; i++) {
      await s.tap('1日');
      currentBar(s, '1月1日', '每日', '¥10.00', '¥0.00');
      absent('账单明细');
    }
  });
  scenario('D154 日表倒序含空日且切回保留柱', (s) async {
    await s.open([meal(10, date(1)), pay(50, date(1, 3))]);
    await s.days(date(1), date(1, 3));
    await s.go(['收支结余', '1日', find.byTooltip('查看收支表')]);
    tableRows([
      '1月3日',
      '¥0.00',
      '+¥50.00',
      '1月2日',
      '¥0.00',
      '¥0.00',
      '1月1日',
      '¥10.00',
      '¥0.00',
    ]);
    await s.tap(find.byTooltip('查看柱状图'));
    currentBar(s, '1月1日', '每日', '¥10.00', '¥0.00');
  });
  scenario('D156 点击月表收入金额查首月整行收支', (s) async {
    await s.open([
      meal(2, date(3)),
      pay(50, date(3, 15)),
      meal(3, date(3, 16)),
      meal(4, date(4)),
    ]);
    await s.days(date(3, 15), date(4, 2));
    await s.go([
      '收支结余',
      find.byTooltip('查看收支表'),
      inside(table, find.text('+¥50.00')),
    ]);
    s.bills(
      [1, 2],
      '支出 ¥3.00 · 收入 +¥50.00',
      type: '全部',
      from: date(3, 15),
      to: date(3, 31),
    );
  });
  scenario('D157 点年度表末年只查所选两月', (s) async {
    await s.open([
      pay(100, jan25),
      meal(8, DateTime(2025, 2)),
      meal(10, DateTime(2025, 3)),
    ]);
    await s.months(DateTime(2024), DateTime(2025, 2));
    await s.go(['收支结余', find.byTooltip('查看收支表'), '2025年']);
    s.bills(
      [0, 1],
      '支出 ¥8.00 · 收入 +¥100.00',
      type: '全部',
      from: jan25,
      to: DateTime(2025, 2, 28),
    );
  });
  scenario('D158 点空日表行只查当日', (s) async {
    await s.open([pay(40, date(1)), meal(20, date(1, 3))]);
    await s.days(date(1), date(1, 3));
    await s.go(['收支结余', find.byTooltip('查看收支表'), '1月2日']);
    s.bills([], '支出 ¥0.00', type: '全部', from: date(1, 2), to: date(1, 2));
  });
  scenario('D159 改选区间切回每日柱图并选中末日', (s) async {
    await s.open([meal(8, date(1)), movie(25, date(2))]);
    await s.months(date(1), date(2));
    await s.go(['收支结余', find.byTooltip('查看收支表')]);
    present('月度收支对比');
    await s.days(date(1), date(1, 31));
    absent('月度收支对比');
    expect(find.byTooltip('查看柱状图'), findsNothing);
    expect(find.byTooltip('查看收支表'), findsOneWidget);
    expect(bars, findsNWidgets(31));
    currentBar(s, '1月31日', '每日', '¥0.00', '¥0.00');
  });
  scenario('D160 模拟窄屏横滑至月初后继续纵向滚动', (s) async {
    await s.open([
      meal(8, date(5)),
      movie(12, date(5, 31)),
    ], size: const Size(320, 760));
    await firstMayBar(s);
    final before = s.t.getTopLeft(find.text('每日收支对比')).dy;
    await s.t.drag(bar('5月1日'), const Offset(0, -140));
    await s.t.pumpAndSettle();
    expect(s.t.getTopLeft(find.text('每日收支对比')).dy, lessThan(before));
  });
  Future<void> twoDays(ReportScreen s) async {
    await s.open([meal(8, date(5)), pay(50, date(5)), movie(12, date(5, 2))]);
    await s.days(date(5), date(5, 2));
    await s.tap('收支结余');
    currentBar(s, '5月2日', '每日', '¥12.00', '¥0.00');
  }

  scenario('D161 模拟鼠标悬停切换柱，不点击也刷新金额', (s) async {
    await twoDays(s);
    final mouse = await s.t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(s.t.getCenter(bar('5月1日')));
    await s.t.pumpAndSettle();
    currentBar(s, '5月1日', '每日', '¥8.00', '+¥50.00');
    absent('账单明细');
    await mouse.removePointer();
  });
  scenario('D162 模拟制表键聚焦另一组柱并更新收支', (s) async {
    await twoDays(s);
    for (var i = 0; i < 30; i++) {
      await s.t.sendKeyEvent(LogicalKeyboardKey.tab);
      await s.t.pumpAndSettle();
      if (s.t.widget<Semantics>(bar('5月1日')).properties.selected == true) break;
    }
    final focus = FocusManager.instance.primaryFocus!.context!;
    expect(
      find.ancestor(
        of: find.byElementPredicate((e) => e == focus),
        matching: bar('5月1日'),
      ),
      findsOneWidget,
    );
    currentBar(s, '5月1日', '每日', '¥8.00', '+¥50.00');
  });
  scenario('语义树提供日柱收支和按钮状态，模拟语义点击切换选择', (s) async {
    await twoDays(s);
    const label = '5月1日，支出¥8.00，收入¥50.00';
    final target = find.semantics.byLabel(label);
    final node = target.evaluate().single;
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(node.flagsCollection.isButton, isTrue);
    s.t.semantics.tap(target);
    await s.t.pumpAndSettle();
    currentBar(s, '5月1日', '每日', '¥8.00', '+¥50.00');
    expect(
      target.evaluate().single.flagsCollection.isSelected,
      Tristate.isTrue,
    );
  });
  scenario('D232 重复点结余视角仍保留本月收支表', (s) async {
    await s.open([pay(100)]);
    await s.go(['本月', '收支结余', find.byTooltip('查看收支表'), '收支结余']);
    selected(find.text('本月'));
    present('每日收支对比');
    contents(table, ['时间', '支出', '收入']);
    absent('查看明细');
  });
}

void _income() {
  scenario('D164 单来源汇总只计收入笔数', (s) async {
    await s.open([pay(300), pay(200), meal(8)]);
    await s.tap('收入来源');
    s.report(monthStart, today, 3, period: '本月', lens: '收入来源');
    contents(labeled('期间总收入'), ['2 笔收入', '+¥500.00', '收入全部来自「工资收入」。']);
    present('1 个来源');
    stat('工资收入', '100%');
  });
  scenario('D165 收入构成分开同大类的来源并按金额排序', (s) async {
    await s.open([
      pay(200),
      pay(400),
      item('奖金收入', 300),
      item('所收红包', 100),
      movie(20),
    ]);
    await s.tap('收入来源');
    contents(labeled('期间总收入'), [
      '4 笔收入',
      '+¥1,000.00',
      '主要来源是「工资收入」，占本期收入的 60%。',
    ]);
    present('3 个来源');
    ordered(['工资收入', '奖金收入', '所收红包']);
    contents(labeled('工资收入'), ['职业收入 · 2 笔', '+¥600.00', '60%']);
    stat('奖金收入', '30%');
    stat('所收红包', '10%');
  });
  scenario('D166 总收入下钻仅查一月全部收入', (s) async {
    await s.open([
      pay(600, date(1)),
      item('所收红包', 100, date(1)),
      meal(8, date(1)),
      item('奖金收入', 200, date(2)),
    ]);
    await s.months(date(1));
    await s.go(['收入来源', '期间总收入']);
    s.bills([0, 1], '收入 +¥700.00', type: '收入', from: date(1), to: date(1, 31));
    await showBillFilters(s.t);
    active('全部分类');
  });
  scenario('D169 点进度条查跨年工资排除奖金', (s) async {
    await s.open([pay(300, lastYear), pay(400), item('奖金收入', 100)]);
    await s.go([
      '收入来源',
      '历年',
      inside(labeled('工资收入'), find.byType(LinearProgressIndicator)),
    ]);
    s.bills(
      [0, 1],
      '收入 +¥700.00',
      type: '收入',
      from: lastYear,
      category: '工资收入',
    );
  });
  scenario('D170 年度收入倒序跳过无收入的年', (s) async {
    await s.open([
      pay(100, DateTime(2023)),
      meal(8, DateTime(2024)),
      pay(200, DateTime(2025)),
      item('奖金收入', 50, DateTime(2025)),
    ]);
    await s.months(DateTime(2022), DateTime(2025, 12));
    await s.tap('收入来源');
    ordered(['年度收入记录', '2025年', '2023年']);
    absent('2022年');
    absent('2024年');
    contents(labeled('2025年'), ['2 笔收入', '+¥250.00']);
    contents(labeled('2023年'), ['1 笔收入', '+¥100.00']);
  });
  scenario('D172 年度收入裁剪末年日期并排除支出', (s) async {
    await s.open([
      pay(100, date(0)),
      meal(20, date(1)),
      pay(50, date(1, 2)),
      pay(70, date(1, 3)),
    ]);
    await s.days(date(0), date(1, 2));
    await s.go(['收入来源', '$year年']);
    s.bills([2], '收入 +¥50.00', type: '收入', from: date(1), to: date(1, 2));
  });
  scenario('D174 同名工资收入按所属大类分别下钻', (s) async {
    await s.open([pay(100), pay(200)], customChild: '工资收入');
    await s.tap('收入来源');
    expect(find.text('工资收入'), findsNWidgets(2));
    contents(labeled('其他收入 · 1 笔'), ['工资收入', '+¥100.00']);
    contents(labeled('职业收入 · 1 笔'), ['工资收入', '+¥200.00']);
    await s.tap('其他收入 · 1 笔');
    s.bills([0], '收入 +¥100.00', type: '收入', category: '工资收入');
  });
  scenario('D223 同额来源优先显示工资收入', (s) async {
    await s.open([item('奖金收入', 100), pay(100)]);
    await s.tap('收入来源');
    ordered(['工资收入', '奖金收入']);
    stat('工资收入', '50%');
    stat('奖金收入', '50%');
    present('主要来源是「工资收入」，占本期收入的 50%。');
  });
}

Finder get largeItems => nearest(find.text('大额支出'), ListView);
Finder get largeRows => inside(
  largeItems,
  find.textContaining(RegExp(r'^\d{4}-\d\d-\d\d  \d\d:\d\d$')),
);
Finder get ranking => nearest(find.text('高频消费排行'), Panel);
void _habits() {
  scenario('D176 只有一类消费仍准确显示排行和笔均', (s) async {
    await s.open([meal(5), meal(6)]);
    await s.tap('消费洞察');
    present('按笔数 · 前 1 名');
    contents(labeled('一日三餐 · 早餐'), ['2 笔 · 笔均 ¥5.50', '¥11.00']);
    expect(inside(ranking, find.textContaining('笔均')), findsOneWidget);
  });
  scenario('D177 高频排行同频按金额且仅取前三', (s) async {
    await s.open([
      meal(5),
      meal(6),
      movie(20),
      movie(30),
      item('房租', 800),
      item('地铁', 2),
      pay(2000),
    ]);
    await s.tap('消费洞察');
    present('按笔数 · 前 3 名');
    ordered(['休闲娱乐 · 电影', '一日三餐 · 早餐', '家庭支出 · 房租'], within: ranking);
    expect(inside(ranking, find.textContaining('笔均')), findsNWidgets(3));
    expect(inside(ranking, find.textContaining(RegExp('地铁|工资'))), findsNothing);
  });
  scenario('D179 高频消费点击后包含两月全部早餐', (s) async {
    await s.open([
      meal(6, date(1)),
      meal(7, date(2)),
      meal(8, date(2)),
      item('中餐', 20, date(2)),
      meal(9, date(3)),
    ]);
    await s.months(date(1), date(2));
    await s.go(['消费洞察', '一日三餐 · 早餐']);
    s.bills(
      [0, 1, 2],
      '支出 ¥21.00',
      category: '早餐',
      from: date(1),
      to: date(3, 0),
    );
  });
  for (final (name, rows, a, b, months, peak, first, last, ids, amount, share)
      in [
        (
          'D182 同额峰值取最近月份',
          [meal(100, date(1)), pay(500, date(2)), meal(100, date(3))],
          date(1),
          date(3),
          true,
          3,
          date(3),
          date(3, 31),
          [2],
          '¥100.00',
          '50%',
        ),
        (
          'D183 首月峰值只算所选部分',
          [
            meal(300, date(1)),
            meal(80, date(1, 20)),
            pay(100, date(1, 21)),
            meal(20, date(2)),
          ],
          date(1, 15),
          date(2, 10),
          false,
          1,
          date(1, 15),
          date(1, 31),
          [1],
          '¥80.00',
          '80%',
        ),
        (
          'D184 末月峰值截到选定末日',
          [meal(10, date(1, 31)), meal(30, date(2)), meal(100, date(2, 3))],
          date(1, 31),
          date(2, 2),
          false,
          2,
          date(2),
          date(2, 2),
          [1],
          '¥30.00',
          '75%',
        ),
        (
          'D185 单日峰值仅含当天两笔支出',
          [
            meal(8, date(5, 8)),
            item('晚餐', 12, date(5, 8)),
            movie(30, date(5, 9)),
          ],
          date(5, 8),
          null,
          false,
          5,
          date(5, 8),
          date(5, 8),
          [0, 1],
          '¥20.00',
          '100%',
        ),
      ]) {
    scenario(name, (s) async {
      await s.open(rows);
      await s.choose(a, b, months: months);
      await s.tap('消费洞察');
      contents(labeled('单月支出峰值'), ['$year年$peak月', amount, '占本期支出的 $share']);
      await s.tap('单月支出峰值');
      s.bills(ids, '支出 $amount', from: first, to: last);
    });
  }
  scenario('D186 大额前三逐笔排序同金额不合并', (s) async {
    DateTime at(int h) => DateTime(year, today.month, today.day, h, 20);
    await s.open([
      meal(6),
      item('房租', 500, at(10)),
      item('房租', 500, at(12)),
      movie(40, at(14)),
      pay(8000),
    ]);
    await s.tap('消费洞察');
    await Scrollable.ensureVisible(
      s.t.element(find.text('大额支出')),
      alignment: 0.05,
    );
    await s.t.pumpAndSettle();
    expect(largeRows, findsNWidgets(3));
    for (final (i, (category, value, time)) in [
      ('房租', '¥500.00', '12:20'),
      ('房租', '¥500.00', '10:20'),
      ('电影', '¥40.00', '14:20'),
    ].indexed) {
      contents(nearest(largeRows.at(i), InkWell), [
        category,
        value,
        '${isoDay(today)}  $time',
      ]);
    }
  });
  scenario('D187 大额同价按日期和时刻倒序', (s) async {
    await s.open([
      meal(20, DateTime(year, today.month, today.day, 8)),
      item('中餐', 20, DateTime(year, today.month, today.day, 12)),
      movie(20, offset(-1)),
    ]);
    await s.go(['历年', '消费洞察']);
    ordered(['中餐', '早餐', '电影']);
    expect(largeRows, findsNWidgets(3));
  });
  scenario('D188 只有一分钱支出也显示同类提示', (s) async {
    await s.open([meal(0.01), pay(100)]);
    await s.tap('消费洞察');
    expect(largeRows, findsOneWidget);
    stat('早餐', '¥0.01');
    present('点一笔支出，查看当天的同类明细。');
  });
  scenario('D190 大额项目下钻当天同类含未上榜的流水', (s) async {
    final d = date(2, 9);
    await s.open([
      item('房租', 1000, d),
      item('房租', 5, d),
      item('物业费', 30, d),
      pay(3000, d),
      item('房租', 100, date(2, 10)),
    ]);
    await s.months(d);
    await s.go(['消费洞察', '¥1,000.00']);
    s.bills([0, 1], '支出 ¥1,005.00', from: d, to: d, category: '房租');
  });
}

void _returnTrips() {
  final backButton = find.byType(RoundBack);
  final calendar = find.byIcon(Icons.calendar_month_outlined);
  final may8 = date(5, 8), may9 = date(5, 9), may10 = date(5, 10);
  Future<void> changeAmount(
    ReportScreen s,
    String category,
    String amount,
  ) async {
    await s.go([category, '编辑这笔']);
    await s.t.enterText(find.byKey(const ValueKey('entry-amount')), amount);
    await s.t.pumpAndSettle();
    await s.save();
    await s.tap('返回');
    present('账单详情');
    await s.back();
    present('账单明细');
    await s.back();
  }

  Future<void> movieEntry(ReportScreen s, {DateTime? when}) async {
    await s.go([
      '记一笔',
      find.textContaining('休闲娱乐 · '),
      gridText('电影'),
      '2',
      '0',
    ]);
    if (when != null) {
      await s.tap(calendar);
      await s.turnTo(when);
      await s.tap('${when.day}');
    }
    await s.save();
    await s.tap('返回');
    final saved = s.store.book.rows.first;
    expect(day(saved.date), when ?? today);
    expect(saved.cents, 2000);
    expect(s.store.book.cat(saved.categoryId).name, '电影');
  }

  scenario('D192 模拟窄屏长分类末字完整且两层金额箭头互不重叠', (s) async {
    final root = '大' * 40, a = '同' * 39 + '甲', b = '同' * 39 + '乙';
    final renamed = {'group0': root, 'group0.0': a, 'group0.1': b};
    await s.store.setCategories([
      for (final c in s.store.book.categories)
        if (renamed.containsKey(c.id))
          Category(
            id: c.id,
            name: renamed[c.id]!,
            icon: c.icon,
            parentId: c.parentId,
            income: c.income,
          )
        else
          c,
    ]);
    await s.open([
      meal(999999999.99),
      item('中餐', 888888888.88),
    ], size: const Size(320, 568));
    Rect bounds(Finder f) {
      final box = s.t.renderObject<RenderBox>(f);
      return Rect.fromPoints(
        box.localToGlobal(Offset.zero),
        box.localToGlobal(box.size.bottomRight(Offset.zero)),
      );
    }

    Future<void> checkRow(String child, String amount) async {
      final label = find.text(child), row = labeled(child);
      await Scrollable.ensureVisible(s.t.element(row), alignment: 0.5);
      await s.t.pumpAndSettle();
      final text = s.t.renderObject<RenderParagraph>(label);
      expect(text.didExceedMaxLines, isFalse);
      expect(
        text.getBoxesForSelection(
          const TextSelection(baseOffset: 39, extentOffset: 40),
        ),
        isNotEmpty,
      );
      final nameRect = bounds(label),
          amountRect = bounds(inside(row, find.text(amount))),
          arrowRect = bounds(
            inside(row, find.byIcon(Icons.chevron_right_rounded)),
          );
      expect(nameRect.right, lessThanOrEqualTo(amountRect.left));
      expect(amountRect.right, lessThanOrEqualTo(arrowRect.left));
      for (final r in [nameRect, amountRect, arrowRect]) {
        expect(r.left, greaterThanOrEqualTo(0));
        expect(r.right, lessThanOrEqualTo(320));
        expect(r.top, greaterThanOrEqualTo(0));
        expect(r.bottom, lessThanOrEqualTo(568 - 78));
      }
    }

    await s.tap(root);
    await s.tap(root);
    for (final secondLevel in [false, true]) {
      if (secondLevel) await s.tap('二级分类统计');
      await checkRow(a, '¥999,999,999.99');
      await checkRow(b, '¥888,888,888.88');
      await s.tap(b);
      s.bills([1], '支出 ¥888,888,888.88', category: b);
      await s.back();
    }
  });
  scenario('D195 左上返回保留自选日期和二级筛选', (s) async {
    await s.open([meal(8, may8), movie(20, may9)]);
    await s.days(may8, may10);
    await s.go(['二级分类统计', '一日三餐', '早餐']);
    s.bills([0], '支出 ¥8.00', category: '早餐', from: may8, to: may10);
    await s.tap(backButton);
    s.report(may8, may10, 2, expense: '¥28.00');
    active('二级分类统计');
    active('一日三餐');
    present('共 1 个子类');
    absent('电影');
  });
  scenario('D196 系统返回保留末行滚动位置和全部展开', (s) async {
    final names = ['早餐', '买菜', '地铁', '房租', '宝宝用品', '房贷', '手机话费', '电影'];
    await s.open([
      for (final (i, name) in names.indexed) item(name, 8 - i),
    ], size: const Size(390, 800));
    await s.tap('全部展开');
    final view = inside(find.byType(AnalyticsPage), find.byType(ListView));
    await s.t.drag(view, const Offset(0, -2300));
    await s.t.pumpAndSettle();
    expect(find.text('电影').hitTestable(), findsOneWidget);
    final before = s.t.getRect(find.text('休闲娱乐'));
    await s.tap('电影');
    s.bills([7], '支出 ¥1.00', category: '电影');
    await s.back();
    expect(s.t.getRect(find.text('休闲娱乐')), before);
    expect(find.text('电影').hitTestable(), findsOneWidget);
    await s.t.drag(view, const Offset(0, 2300));
    await s.t.pumpAndSettle();
    expect(find.text('全部收起').hitTestable(), findsOneWidget);
  });
  scenario('D197 底栏返回保留月初柱和横向滚动位置', (s) async {
    await s.open([
      meal(8, date(5)),
      movie(20, date(5, 31)),
    ], size: const Size(320, 900));
    await firstMayBar(s);
    final before = s.t.getRect(bar('5月1日'));
    await s.tap('查看明细');
    s.bills([0], '支出 ¥8.00', type: '全部', from: date(5), to: date(5));
    await s.tap('统计');
    s.report(date(5), date(5, 31), 2, lens: '收支结余');
    currentBar(s, '5月1日', '每日', '¥8.00', '¥0.00');
    expect(s.t.getRect(bar('5月1日')), before);
  });
  scenario('D198 左上返回保留三个月的收支表', (s) async {
    await s.open([
      for (final m in [1, 2, 3]) meal(m, date(m)),
    ]);
    await s.months(date(1), date(3));
    await s.go(['收支结余', find.byTooltip('查看收支表'), '$year年2月']);
    s.bills([1], '支出 ¥2.00', from: date(2), to: date(3, 0), type: '全部');
    await s.tap(backButton);
    s.report(date(1), date(3, 31), 3, lens: '收支结余');
    expect(find.byTooltip('查看柱状图'), findsOneWidget);
    tableRows([
      for (final m in [3, 2, 1]) ...['$year年$m月', '¥$m.00', '¥0.00'],
    ]);
  });
  scenario('D199 底栏返回概览带入的本月收入来源', (s) async {
    await s.open([pay(500), meal(8)], via: '本月收入 ›');
    await s.tap('期间总收入');
    s.bills([0], '收入 +¥500.00', type: '收入', from: monthStart);
    await s.tap('统计');
    s.report(monthStart, today, 2, period: '本月', lens: '收入来源');
    stat('工资收入', '+¥500.00');
  });
  scenario('D200 大额项目进入详情后两次系统返回逐层恢复', (s) async {
    await s.open([movie(25)]);
    await s.go(['消费洞察', '电影', find.byKey(const ValueKey('row0'))]);
    present('账单详情');
    await s.back();
    s.bills([0], '支出 ¥25.00', from: today, category: '电影');
    await s.back();
    s.report(monthStart, today, 1, lens: '消费洞察', period: '本月');
    stat('电影', '¥25.00');
  });
  scenario('D201 无遮盖系统返回概览与当前账本', (s) async {
    await s.open([meal(8)]);
    present('统计分析');
    await s.back();
    active('概览');
    present(s.store.book.name);
    absent('统计分析');
  });
  for (final (title, viaReset) in [
    ('D202 底栏明细进入无来源的全部流水', false),
    ('D203 重置明细不重置统计范围', true),
  ]) {
    scenario(title, (s) async {
      await s.open([meal(8), movie(20, lastMonth)]);
      await s.go(['本月', viaReset ? '早餐' : '期间总支出']);
      s.bills(
        [0],
        '支出 ¥8.00',
        from: monthStart,
        category: viaReset ? '早餐' : null,
      );
      await s.tap(viaReset ? '重置筛选' : '明细');
      present('账单明细');
      active('全部');
      expectBillPeriod('全部日期', 2);
      present('早餐');
      present('电影');
      expectBillSummary('共 2 笔 · 支出 ¥28.00');
      await showBillFilters(s.t);
      active('全部分类');
      if (viaReset) {
        await s.tap(backButton);
        s.report(monthStart, today, 1, period: '本月', expense: '¥8.00');
        present('早餐');
        absent('电影');
      } else {
        expect(backButton, findsNothing);
      }
    });
  }
  scenario('D204 从空支出明细返回仍为本月收支结余', (s) async {
    await s.open([pay(500)]);
    await s.go(['本月', '收支结余', '期间总支出']);
    s.bills([], '支出 ¥0.00', from: monthStart);
    await s.back();
    s.report(
      monthStart,
      today,
      1,
      lens: '收支结余',
      period: '本月',
      expense: '¥0.00',
    );
    stat('期间总收入', '+¥500.00');
  });
  scenario('D205 修改下钻日期不污染原统计日期', (s) async {
    await s.open([meal(8, may8), movie(20, may9)]);
    await s.days(may8, may10);
    await s.tap('期间总支出');
    await chooseBillPeriod(s.t, '自定义日期');
    s.preview(isoDay(may8), isoDay(may10));
    await s.go(['9', '确认范围']);
    s.bills([1], '支出 ¥20.00', from: may9, to: may9);
    await s.back();
    s.report(may8, may10, 2, expense: '¥28.00');
  });
  scenario('D206 从设置重进统计恢复本月支出结构', (s) async {
    final march = DateTime(year - 1, 3);
    await s.open([meal(8, march), movie(25), meal(12, lastMonth)]);
    await s.months(march);
    await s.tap('消费洞察');
    s.report(march, DateTime(year - 1, 3, 31), 1, lens: '消费洞察');
    await s.go(['设置', '统计']);
    s.report(monthStart, today, 1, period: '本月', expense: '¥25.00');
  });
  scenario('D207 取消记账保留季度金额和所选柱', (s) async {
    await s.open([meal(8, quarterStart), pay(100)]);
    await s.go(['季度', '收支结余']);
    final daily = quarterStart.month == today.month;
    final title = daily ? '${today.month}月1日' : '$year年${quarterStart.month}月';
    await s.tap(bar(title));
    void check() {
      s.report(
        quarterStart,
        today,
        2,
        period: '季度',
        lens: '收支结余',
        expense: '¥8.00',
      );
      stat('期间总收入', '+¥100.00');
      currentBar(
        s,
        title,
        daily ? '每日' : '月度',
        '¥8.00',
        today == quarterStart ? '+¥100.00' : '¥0.00',
      );
    }

    check();
    await s.go(['记一笔', '1', '2']);
    await s.back();
    check();
    expect(s.store.book.rows, hasLength(2));
  });
  scenario('D208 从统计记电影立即更新本月金额与大类', (s) async {
    await s.open([meal(8)]);
    await s.tap('本月');
    await movieEntry(s);
    s.report(monthStart, today, 2, period: '本月', expense: '¥28.00');
    stat('休闲娱乐', '¥20.00');
    stat('一日三餐', '¥8.00');
  });
  scenario('D209 五月统计不纳入补记的四月末电影', (s) async {
    await s.open([meal(8, may8)]);
    await s.months(date(5));
    await movieEntry(s, when: date(4, 30));
    s.report(date(5), date(5, 31), 1, expense: '¥8.00');
    absent('电影');
    absent('休闲娱乐');
    await s.months(date(4));
    s.report(date(4), date(4, 30), 1, expense: '¥20.00');
    stat('电影', '¥20.00');
  });
  scenario('D211 明细修改金额同步更新净额储蓄率和当日柱', (s) async {
    await s.open([pay(100), movie(30)]);
    await s.go(['本月', '收支结余', '期间总支出']);
    await changeAmount(s, '电影', '60');
    s.report(
      monthStart,
      today,
      2,
      lens: '收支结余',
      period: '本月',
      expense: '¥60.00',
    );
    contents(labeled('净结余（收入减支出）'), ['+¥40.00', '储蓄率 40%']);
    currentBar(s, '${today.month}月${today.day}日', '每日', '¥60.00', '+¥100.00');
  });
  scenario('D212 将唯一早餐移到次日后明细和原统计都清空', (s) async {
    await s.open([meal(8, may8)]);
    await s.days(may8);
    await s.go(['期间总支出', '早餐', '编辑这笔', calendar, '9']);
    await s.save();
    await s.tap('返回');
    await s.back();
    s.bills([], '支出 ¥0.00', from: may8, to: may8);
    await s.back();
    s.report(may8, may8, 0);
    present('这段时间还没有支出');
    await s.days(may9);
    s.report(may9, may9, 1, expense: '¥8.00');
    stat('早餐', '¥8.00');
    expect(s.store.book.rows.single.id, 'row0');
  });
  scenario('D213 取消删除后消费洞察电影和峰值不变', (s) async {
    await s.open([movie(25)]);
    await s.go([
      '消费洞察',
      '电影',
      find.byKey(const ValueKey('row0')),
      '删除账单',
      '取消',
    ]);
    present('账单详情');
    await s.back();
    await s.back();
    s.report(monthStart, today, 1, lens: '消费洞察', period: '本月');
    stat('电影', '¥25.00');
    stat('单月支出峰值', '¥25.00');
    expect(s.store.book.rows.single.id, 'row0');
  });
  for (final (title, income) in [
    ('D214 删除最后支出只剩工资', false),
    ('D215 删除最后收入清空收支', true),
  ]) {
    scenario(title, (s) async {
      await s.open([pay(100), if (!income) meal(8)]);
      if (income) await s.tap('收入来源');
      final type = income ? '收入' : '支出';
      await s.go(['期间总$type', income ? '工资收入' : '早餐', '删除账单', '确认删除']);
      present('没有符合条件的账单');
      await s.back();
      s.report(
        monthStart,
        today,
        income ? 0 : 1,
        lens: income ? '收入来源' : '支出结构',
        period: '本月',
      );
      present('这段时间还没有$type');
      await s.tap('收支结余');
      if (income) {
        present('这段时间还没有收支记录');
        expect(s.store.book.rows, isEmpty);
      } else {
        stat('净结余（收入减支出）', '+¥100.00');
        expect(s.store.book.rows.single.id, 'row0');
      }
    });
  }
  const switcher = '当前账本 · 点击切换或新建 ›';
  scenario('D218 通过设置切换账本不继承上本日期或分类', (s) async {
    final first = s.store.book.id;
    await s.store.create('乙账本');
    final film = Catalog.defaults.singleWhere((c) => c.name == '电影');
    await s.store.save(
      Tx(
        id: 'row1',
        income: false,
        categoryId: film.id,
        cents: 2500,
        date: monthStart,
      ),
    );
    await s.store.select(first);
    await s.open([meal(789)]);
    await s.go(['本年', '二级分类统计', '一日三餐']);
    selected(find.text('本年'));
    active('一日三餐');
    await s.go(['设置', switcher, '乙账本', '统计']);
    s.report(monthStart, today, 1, period: '本月', expense: '¥25.00');
    active('一级分类统计');
    stat('电影', '¥25.00');
    absent('一日三餐');
    absent('¥789.00');
    await s.tap('期间总支出');
    s.bills([1], '支出 ¥25.00');
    present('电影');
  });
  scenario('D219 切空账本再切回只恢复原收入', (s) async {
    final first = s.store.book;
    await s.store.create('乙账本');
    await s.store.select(first.id);
    await s.open([pay(500)]);
    await s.tap('收入来源');
    stat('工资收入', '+¥500.00');
    await s.go(['设置', switcher, '乙账本', '统计', '收入来源']);
    s.report(monthStart, today, 0, period: '本月', lens: '收入来源');
    present('这段时间还没有收入');
    absent('工资收入');
    await s.go(['设置', switcher, first.name, '统计', '收入来源']);
    s.report(monthStart, today, 1, period: '本月', lens: '收入来源');
    stat('工资收入', '+¥500.00');
    stat('期间总收入', '+¥500.00');
  });
  scenario('D220 模拟关闭页面并重新打开临时文件账本不重复累计', (s) async {
    final dir = (await s.t.runAsync(
      () => Directory.systemTemp.createTemp('ledger-stats-'),
    ))!;
    addTearDown(() => dir.delete(recursive: true));
    final store = (await s.t.runAsync(() async {
      final db = await LedgerStore.open(dir);
      for (final (id, cents, income) in [
        ('group0.0', 800, false),
        ('group16.0', 10000, true),
      ]) {
        await db.save(
          Tx(id: id, categoryId: id, cents: cents, income: income, date: today),
        );
      }
      return db;
    }))!;
    s.t.view.devicePixelRatio = 1;
    s.t.view.physicalSize = const Size(390, 980);
    addTearDown(s.t.view.reset);
    await s.t.pumpWidget(LedgerApp(store: store));
    await s.t.pumpAndSettle();
    await s.go(['统计', '本年']);
    s.report(yearStart, today, 2, period: '本年', expense: '¥8.00');
    await s.t.pumpWidget(const SizedBox.shrink());
    store.dispose();
    final reopened = (await s.t.runAsync(() => LedgerStore.open(dir)))!;
    await s.t.pumpWidget(LedgerApp(store: reopened));
    await s.t.pumpAndSettle();
    await s.tap('统计');
    s.report(monthStart, today, 2, period: '本月', expense: '¥8.00');
    await s.tap('收支结余');
    s.report(
      monthStart,
      today,
      2,
      period: '本月',
      lens: '收支结余',
      expense: '¥8.00',
    );
    stat('期间总收入', '+¥100.00');
    stat('净结余（收入减支出）', '+¥92.00');
  });
  scenario('D225 明细改掉最后的早餐后恢复全部二级', (s) async {
    await s.open([meal(8), movie(20)]);
    await s.go([
      '本月',
      '二级分类统计',
      '一日三餐',
      '早餐',
      find.byKey(const ValueKey('row0')),
      '编辑这笔',
      find.textContaining('休闲娱乐 · '),
      gridText('电影'),
    ]);
    await s.save();
    await s.tap('返回');
    await s.back();
    s.bills([], '支出 ¥0.00', from: monthStart, category: '早餐');
    await s.back();
    active('全部二级');
    present('共 1 个子类');
    absent('早餐');
    absent('一日三餐');
    contents(labeled('电影'), ['休闲娱乐 · 2 笔', '¥28.00']);
  });
  scenario('D226 选中柱改账保留区间并刷新结余和新柱值', (s) async {
    await s.open([meal(8, date(1)), pay(100, date(1, 3))]);
    await s.days(date(1), date(1, 3));
    await s.go(['收支结余', '1日', '查看明细']);
    await changeAmount(s, '早餐', '20');
    s.report(date(1), date(1, 3), 2, lens: '收支结余');
    stat('净结余（收入减支出）', '+¥80.00');
    await s.tap('1日');
    currentBar(s, '1月1日', '每日', '¥20.00', '¥0.00');
  });
  scenario('D235 取消子类限制后仍限本月支出', (s) async {
    await s.open([meal(8), movie(25), pay(100), movie(20, lastMonth)]);
    await s.go(['本月', '一日三餐', '早餐']);
    s.bills([0], '支出 ¥8.00', category: '早餐', from: monthStart);
    await s.tap(pill('早餐'));
    s.bills([0, 1], '支出 ¥33.00', from: monthStart);
    await showBillFilters(s.t);
    active('全部分类');
    final categories = s.t.getRect(nearest(pill('全部分类'), Strip));
    final sort = s.t.getRect(pill('按时间 ↓'));
    final summary = s.t.getRect(find.byType(StudioBillSummary));
    expect(sort.top - categories.bottom, closeTo(10, .01));
    expect(summary.top - sort.bottom, closeTo(10, .01));
    expect(sort.right, closeTo(summary.right, .01));
    expect(s.t.getRect(find.text('重置筛选')).right, lessThan(sort.left));
  });
  scenario('D236 模拟窄屏跨年下钻短日期和笔数完整且左上返回可点', (s) async {
    await s.open([
      meal(8, lastYear),
      pay(50, date(1)),
    ], size: const Size(320, 568));
    await s.days(lastYear, date(1, 2));
    await s.go(['收支结余', '查看明细']);
    s.bills(
      [1],
      '支出 ¥0.00 · 收入 +¥50.00',
      type: '全部',
      from: date(1),
      to: date(1, 2),
    );
    final dateButton = find.byTooltip('选择范围');
    expect(dateButton.hitTestable(), findsOneWidget);
    final semantics = s.t.ensureSemantics();
    try {
      await s.t.pump();
      expect(
        s.t.getSemantics(dateButton),
        isSemantics(
          isButton: true,
          hasTapAction: true,
          value: DateSpan(date(1), date(1, 2)).label,
        ),
      );
    } finally {
      semantics.dispose();
    }
    for (final label in [
      inside(dateButton, find.text('1月1日 – 2日')),
      inside(find.byType(StudioBillSummary), find.text('共 1 笔')),
    ]) {
      expect(label, findsOneWidget);
      expect(
        s.t.renderObject<RenderParagraph>(label).didExceedMaxLines,
        isFalse,
      );
      final rect = s.t.getRect(label);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(568 - 78));
    }
    final filters = s.t.getRect(find.byType(StudioBillFilters));
    expect(s.t.getRect(backButton).overlaps(filters), isFalse);
    expect(backButton.hitTestable(), findsOneWidget);
    await s.tap(backButton);
    s.report(lastYear, date(1, 2), 2, lens: '收支结余');
    present('月度收支对比');
  });
}
