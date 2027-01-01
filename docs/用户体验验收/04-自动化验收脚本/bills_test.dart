// Flutter Widget 验收。默认使用独立内存账本，写入异常用例使用系统临时目录。
// 窄屏、键盘边距和剪贴板由测试环境模拟，真机字体、输入法和跨日仍需实测。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bill_checks.dart';
import 'navigation.dart';

import 'package:shunshou_ledger/presentation/bills/bills_page.dart';
import 'package:shunshou_ledger/presentation/bills/studio_bills.dart';
import 'package:shunshou_ledger/presentation/entry/entry_page.dart';
import 'package:shunshou_ledger/domain/filter.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/presentation/shared/ui.dart';

const narrow = Size(320, 640);
const normal = Size(390, 844);
const none = '没有符合条件的账单';
const empty = '这个账本还没有记录';
const reset = '重置筛选';
const byTime = '按时间 ↓';
const byAmount = '按金额 ↓';
const allThree = '共 3 笔 · 支出 ¥30.00 · 收入 +¥500.00';
const expenseTwo = '共 2 笔 · 支出 ¥30.00';
const breakfastOnly = '共 1 笔 · 支出 ¥8.00';
const writeError = '操作失败，请检查文件和可用空间后重试';

DateTime get today => day(DateTime.now());
DateTime get lastMonth => DateTime(today.year, today.month, 0, 9);
DateTime when(int ago, [int hour = 0, int minute = 0]) =>
    DateTime(today.year, today.month, today.day - ago, hour, minute);
String get todayText => isoDay(today);
String get yesterdayText => isoDay(when(1));
String heading(DateTime d) =>
    '${d.year == today.year ? '' : '${d.year}年'}'
    '${d.month}月${d.day}日 · 周${'日一二三四五六'[d.weekday % 7]}';

Tx tx(String name, int cents, {String? id, DateTime? date, String note = ''}) {
  final cat = Catalog.defaults.singleWhere((c) => !c.primary && c.name == name);
  return Tx(
    id: id ?? name,
    categoryId: cat.id,
    income: cat.income,
    cents: cents,
    date: date ?? when(0, 8, 35),
    note: note,
  );
}

List<Tx> get three => [
  tx('早餐', 800, note: 'NightSnack'),
  tx('买菜', 2200, date: when(0, 7, 20)),
  tx('工资收入', 50000, date: when(0, 16, 45)),
];
List<Tx> get four => [...three, tx('地铁', 300, date: lastMonth)];

Finder inside(Finder parent, Finder child) =>
    find.descendant(of: parent, matching: child);
Finder row(String id) => find.byKey(ValueKey(id));
Finder body(String id) => inside(row(id), find.byType(AnimatedContainer));
Finder inRow(String id, String text) => inside(body(id), find.text(text));
Finder get dateButton => find.byTooltip('选择范围');
Finder get billSummary => find.byType(StudioBillSummary);
Finder get categoryStrip =>
    find.ancestor(of: find.text('全部分类'), matching: find.byType(Strip));
Finder get dateTag => find.byTooltip('移除日期筛选');
Finder get directionTag => find.byTooltip('移除收支筛选');
Finder get categoryTag => find.byTooltip('移除分类筛选');
Finder get receipt => find.byKey(const ValueKey('entry-receipt'));
Finder get selectedItems => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.selected == true,
);
Finder get dialog => find.byType(Dialog);
Finder get amount => find.byKey(const ValueKey('entry-amount'));
Finder get noteBox => find.byKey(const ValueKey('entry-note'));

void visible(List<String> texts, {Finder? within}) {
  for (final text in texts) {
    if (within == null && text.startsWith('共 ') && text.contains(' 笔 · ')) {
      expectBillSummary(text);
      continue;
    }
    final target = find.text(text);
    expect(
      within == null ? target : inside(within, target),
      findsOneWidget,
      reason: text,
    );
  }
}

void absent(List<String> texts) {
  for (final text in texts) {
    expect(find.text(text), findsNothing, reason: text);
  }
}

void selected(String label, [bool active = true]) {
  expect(
    find.byWidgetPredicate(
      (w) => w is Pill && w.label == label && w.active == active,
    ),
    findsOneWidget,
    reason: '$label 选中状态应为 $active',
  );
}

extension BillActions on WidgetTester {
  Future<LedgerStore> open({
    List<Tx>? rows,
    Size size = normal,
    bool overview = false,
    Map<String, String> rename = const {},
    List<Category> extra = const [],
    LedgerStore? disk,
  }) async {
    view.devicePixelRatio = 1;
    view.physicalSize = size;
    addTearDown(view.reset);
    final store = disk ?? LedgerStore.memory();
    if (disk == null) {
      final book = store.book;
      await store.replace(
        book.copyWith(
          rows: rows ?? three,
          categories: [
            for (final c in book.categories)
              if (!c.primary && rename.containsKey(c.name))
                Category.fromJson({...c.toJson(), 'name': rename[c.name]})
              else
                c,
            ...extra,
          ],
        ),
        expected: book,
      );
    }
    await pumpWidget(LedgerApp(store: store));
    await pumpAndSettle();
    if (!overview) await labelTap('明细');
    return store;
  }

  Future<void> click(Finder f) async {
    if (f.evaluate().isEmpty) {
      final vertical = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .hitTestable();
      if (vertical.evaluate().isNotEmpty) {
        await scrollUntilVisible(f, 250, scrollable: vertical.last);
        await pumpAndSettle();
      }
    }
    if (f.hitTestable().evaluate().isEmpty) {
      await ensureVisible(f);
      await pumpAndSettle();
    }
    expect(f.hitTestable(), findsOneWidget);
    await tap(f.hitTestable());
    await pumpAndSettle();
  }

  Future<void> labelTap(String text) => click(find.text(text));
  Future<void> steps(List<String> labels) async {
    for (final label in labels) {
      await labelTap(label);
    }
  }

  Future<void> back() async {
    await systemBack();
    await pumpAndSettle();
  }

  Future<void> query(String value) async {
    expect(billSearch.hitTestable(), findsOneWidget);
    await enterText(billSearch, value);
    await pumpAndSettle();
  }

  String get keyword => widget<TextField>(billSearch).controller!.text;
  String get digits => widget<TextField>(amount).controller!.text;

  // 根据实际渲染的图标和行坐标核对完整结果，避免金额、分类与页头文案重名。
  void rows(List<String> ids, {bool ordered = true}) {
    expect(
      inside(find.byType(BillList), find.byType(CatIcon)),
      findsNWidgets(ids.length),
    );
    var previous = double.negativeInfinity;
    for (final id in ids) {
      final icon = inside(body(id), find.byType(CatIcon));
      expect(icon, findsOneWidget, reason: '流水 $id');
      final top = getTopLeft(icon).dy;
      if (ordered) expect(top, greaterThan(previous), reason: '流水 $id 的位置');
      previous = top;
    }
  }

  // 日期、收支也在分类栏内，按移除按钮的用途区分，避免误排除同名分类。
  List<Pill> categoryPills(Finder strip) {
    final otherTags = {
      for (final tag in [dateTag, directionTag])
        ...widgetList<Pill>(inside(tag, find.byType(Pill))),
    };
    return widgetList<Pill>(inside(strip, find.byType(Pill)))
        .where((p) => !otherTags.contains(p))
        .toList();
  }

  List<Pill> get categories => categoryPills(categoryStrip);

  void onlyCategory(String name) {
    // 收起后仍从带叉号的分类标签定位所在栏，核对只有该分类高亮。
    final all = name == '全部分类';
    final strip = all
        ? categoryStrip
        : find.ancestor(of: categoryTag, matching: find.byType(Strip));
    expect(categoryPills(strip).where((p) => p.active).map((p) => p.label), [
      name,
    ]);
    if (all) {
      expect(categoryTag, findsNothing);
    } else {
      expect(categoryTag, findsOneWidget);
      visible([name], within: categoryTag);
    }
  }

  Future<Finder> scrollToCategory(String target) async {
    final choice = inside(categoryStrip, find.text(target)).hitTestable();
    for (var i = 0; i < 14 && choice.evaluate().isEmpty; i++) {
      await drag(categoryStrip.hitTestable(), const Offset(-155, 0));
      await pumpAndSettle();
    }
    expect(choice, findsOneWidget, reason: target);
    return choice;
  }

  Future<void> selectedPeriod(String title) async {
    await click(dateButton);
    final sheet = find.byType(StudioBillDialog);
    final choices = widgetList<StudioRangeChoice>(
      inside(sheet, find.byType(StudioRangeChoice)),
    );
    expect(choices.map((choice) => choice.title), [
      '今天',
      '近 7 天',
      '本月',
      '本年',
      '昨天',
      '全部日期',
      '自定义日期',
    ]);
    expect(
      choices.where((choice) => choice.selected).map((choice) => choice.title),
      [title],
    );
    await click(inside(sheet, find.byTooltip('关闭')));
  }

  Future<void> choose(DateTime start, [DateTime? end]) async {
    await chooseBillPeriod(this, '自定义日期');
    var cursor = today;
    for (final date in [start, ?end]) {
      final months = (date.year - cursor.year) * 12 + date.month - cursor.month;
      for (var i = 0; i < months.abs(); i++) {
        await click(find.byTooltip(months < 0 ? '上个月' : '下个月'));
      }
      await click(inside(find.byType(GridView), find.text('${date.day}')));
      cursor = date;
    }
  }

  Future<void> resetState(int count) async {
    selected('全部');
    onlyCategory('全部分类');
    expect(dateTag, findsNothing);
    expect(directionTag, findsNothing);
    expect(keyword, isEmpty);
    expect(
      inside(billSearch, find.byTooltip('收起')).hitTestable(),
      findsOneWidget,
    );
    visible([byTime]);
    absent([reset, byAmount]);
    expect(find.textContaining(RegExp(r' · \d+ 笔$')), findsNothing);
    expectBillPeriod('全部日期', count);
    await selectedPeriod('全部日期');
  }
}

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  filters();
  periods();
  searches();
  ordering();
  gestures();
  details();
  edits();
  repeats();
  deletions();
  persistence();
  navigation();
  returns();
  interruptions();
}

void filters() {
  testWidgets('C02 整本账按时间列出本月和上月收支', (t) async {
    await t.open(rows: four);
    visible(['账单明细', '共 4 笔 · 支出 ¥33.00 · 收入 +¥500.00']);
    expectBillPeriod('全部日期', 4);
    absent([byTime, '全部分类', reset]);
    expect(find.byType(RoundBack), findsNothing);
    selected('明细');
    selected('全部');
    t.rows(['工资收入', '早餐', '买菜', '地铁']);
    await showBillFilters(t);
    t.onlyCategory('全部分类');
    visible([byTime]);
  });

  testWidgets('C03 空账本展示零笔零支出及首笔引导', (t) async {
    await t.open(rows: []);
    visible(['共 0 笔 · 支出 ¥0.00', empty, '记录第一笔']);
    absent([none, reset]);
  });

  testWidgets('C05 放弃首笔后仍可再次进入记账', (t) async {
    final store = await t.open(rows: []);
    await t.steps(['记录第一笔', '8']);
    expect(t.digits, '8');
    await t.click(find.byType(RoundBack));
    visible(['账单明细', '共 0 笔 · 支出 ¥0.00']);
    expect(store.book.rows, isEmpty);
    await t.labelTap('记录第一笔');
    expect(t.digits, isEmpty);
  });

  testWidgets('C06 从空明细保存首笔早餐后返回', (t) async {
    final store = await t.open(rows: []);
    await t.labelTap('记录第一笔');
    await t.click(inside(find.byType(GridView), find.text('早餐')));
    await t.steps(['8', '保存', '返回']);
    visible(['账单明细', '早餐', breakfastOnly]);
    absent([empty, '记录第一笔']);
    expect(store.book.rows.single.cents, 800);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('C07 空账本只换排序不会触发筛选', (t) async {
    await t.open(rows: []);
    await showBillFilters(t);
    await t.labelTap(byTime);
    visible([byAmount, empty]);
    absent([reset, none]);
    await t.labelTap('记录第一笔');
    expect(find.byType(EntryPage), findsOneWidget);
  });

  testWidgets('C08 空账误加支出条件后从空卡重置', (t) async {
    await t.open(rows: []);
    await t.labelTap('支出');
    visible([none, reset]);
    absent([empty, '记录第一笔']);
    await t.labelTap(reset);
    visible([empty, '记录第一笔']);
    absent([none, reset]);
  });

  testWidgets('C12 收起筛选保留日期和搜索原文且忽略外围空格', (t) async {
    await t.open();
    await showBillFilters(t);
    await chooseBillPeriod(t, '今天');
    await t.query('  NightSnack  ');
    expect(t.testTextInput.isVisible, isTrue);
    await hideBillFilters(t);
    expect(t.testTextInput.isVisible, isFalse);
    expect(billSearch.hitTestable(), findsOneWidget);
    expect(t.keyword, '  NightSnack  ');
    absent([byTime, '全部分类', '今天']);
    expect(find.textContaining(RegExp(r' · \d+ 笔$')), findsNothing);
    visible(['仅今天'], within: dateTag);
    visible(['${today.month} 月 ${today.day} 日'], within: dateButton);
    expectBillPeriod(todayText, 1);
    expectBillSummary(breakfastOnly);
    selected('仅今天');
    expect(
      inside(billSearch, find.byTooltip('筛选')).hitTestable(),
      findsOneWidget,
    );
    t.rows(['早餐']);
  });

  testWidgets('C14 展开面板从排序左侧重置全部查询条件', (t) async {
    await t.open(rows: four);
    await showBillFilters(t);
    await t.steps(['支出', '一日三餐']);
    await chooseBillPeriod(t, '今天');
    await t.labelTap(byTime);
    await t.query('NightSnack');
    expectBillPeriod(todayText, 1);
    visible([byAmount, reset]);
    expect(
      t.getTopRight(find.text(reset)).dx,
      lessThan(t.getTopLeft(find.text(byAmount)).dx),
    );
    t.rows(['早餐']);
    await t.labelTap(reset);
    await t.resetState(4);
    t.rows(['工资收入', '早餐', '买菜', '地铁']);
  });

  testWidgets('C15 无结果时只在空卡提供重置并恢复时间顺序', (t) async {
    await t.open();
    await showBillFilters(t);
    await t.steps([byTime, '收入', '职业收入']);
    await chooseBillPeriod(t, '今天');
    await t.query('早餐');
    visible([none, '试试其他关键词、分类或日期范围', reset]);
    final card = find.ancestor(
      of: find.text(none),
      matching: find.byType(Panel),
    );
    await t.click(inside(card, find.text(reset)));
    await t.resetState(3);
    visible([allThree]);
    t.rows(['工资收入', '早餐', '买菜']);
  });

  for (final (name, direction, total, ids) in [
    ('C16 只看支出和支出大类', '支出', expenseTwo, ['早餐', '买菜']),
    ('C17 只看收入和收入大类', '收入', '共 1 笔 · 收入 +¥500.00', ['工资收入']),
  ]) {
    testWidgets(name, (t) async {
      final store = await t.open(size: narrow);
      await t.labelTap(direction);
      visible(['仅$direction'], within: directionTag);
      selected('仅$direction');
      await showBillFilters(t);
      t.onlyCategory('全部分类');
      await t.drag(categoryStrip.hitTestable(), const Offset(-200, 0));
      await t.pumpAndSettle();
      expect(t.categories.map((p) => p.label), [
        '全部分类',
        ...store.book.groups(direction == '收入').map((c) => c.name),
      ]);
      t.rows(ids);
      visible([total]);
    });
  }

  for (final (name, source, direction, total) in [
    ('C18 纯支出账本筛收入显示零收入', 0, '收入', '共 0 笔 · 收入 +¥0.00'),
    ('C19 纯收入账本筛支出显示零支出', 2, '支出', '共 0 笔 · 支出 ¥0.00'),
  ]) {
    testWidgets(name, (t) async {
      await t.open(rows: [three[source]]);
      await t.labelTap(direction);
      visible([total, none, reset]);
      absent([empty, '记录第一笔']);
      t.rows([]);
    });
  }

  for (final (name, category, id, total) in [
    ('C20 全部方向中只选职业收入仍列零支出', '职业收入', '工资收入', '共 1 笔 · 支出 ¥0.00 · 收入 +¥500.00'),
    ('C21 全部方向中只选生活开支不列零收入', '生活开支', '买菜', '共 1 笔 · 支出 ¥22.00'),
  ]) {
    testWidgets(name, (t) async {
      await t.open();
      await showBillFilters(t);
      await t.click(await t.scrollToCategory(category));
      selected('全部');
      t.onlyCategory(category);
      t.rows([id]);
      expectBillPeriod('全部日期', 1);
      expectBillSummary(total);
    });
  }

  testWidgets('C22 换大类时移除之前选中的生活开支', (t) async {
    await t.open(
      rows: [
        ...three,
        tx('晚餐', 1200, date: when(0, 18)),
      ],
    );
    await showBillFilters(t);
    await t.labelTap('生活开支');
    t.rows(['买菜']);
    await t.labelTap('一日三餐');
    t.onlyCategory('一日三餐');
    t.rows(['晚餐', '早餐']);
    visible(['共 2 笔 · 支出 ¥20.00']);
  });

  testWidgets('C23 再点已选的大类标签移除该条件并恢复整本账', (t) async {
    await t.open();
    await showBillFilters(t);
    await t.labelTap('一日三餐');
    t.onlyCategory('一日三餐');
    t.rows(['早餐']);
    visible([breakfastOnly]);
    expect(
      inside(categoryTag, find.byIcon(Icons.close_rounded)),
      findsOneWidget,
    );
    await t.click(categoryTag);
    t.onlyCategory('全部分类');
    selected('一日三餐', false);
    t.rows(['工资收入', '早餐', '买菜']);
    visible([allThree]);
    absent([reset]);
  });

  for (final (name, changeDirection) in [
    ('C24 放开分类保留日期方向关键词及金额排序', false),
    ('C29 收入切为支出只清理冲突的职业收入分类', true),
  ]) {
    testWidgets(name, (t) async {
      await t.open(
        rows: [
          tx('早餐', 800),
          tx('买菜', 1800, date: when(0, 6)),
          tx(changeDirection ? '早餐' : '买菜', 2800, id: '昨日', date: when(1)),
          if (changeDirection) tx('工资收入', 8000),
        ],
      );
      await t.labelTap(changeDirection ? '收入' : '支出');
      await chooseBillPeriod(t, '今天');
      await showBillFilters(t);
      await t.labelTap(changeDirection ? '职业收入' : '一日三餐');
      await t.query('8');
      await t.labelTap(byTime);
      t.onlyCategory(changeDirection ? '职业收入' : '一日三餐');
      t.rows([changeDirection ? '工资收入' : '早餐']);
      await t.labelTap(changeDirection ? '支出' : '全部分类');
      t.onlyCategory('全部分类');
      await t.selectedPeriod('今天');
      selected('支出');
      expect(t.keyword, '8');
      visible([byAmount, '共 2 笔 · 支出 ¥26.00']);
      t.rows(['买菜', '早餐']);

      if (!changeDirection) await t.labelTap('一日三餐');
      await hideBillFilters(t);
      if (changeDirection) {
        await t.click(directionTag);
        expect(directionTag, findsNothing);
        selected('全部');
        t.rows(['工资收入', '买菜', '早餐']);
        expectBillPeriod(todayText, 3);
        expectBillSummary('共 3 笔 · 支出 ¥26.00 · 收入 +¥80.00');
      } else {
        for (final tag in [dateTag, directionTag, categoryTag]) {
          expect(tag.hitTestable(), findsOneWidget);
        }
        t.onlyCategory('一日三餐');
        t.rows(['早餐']);
        await t.click(categoryTag);
        visible(['仅支出'], within: directionTag);
        selected('支出');
        t.rows(['买菜', '早餐']);
        expectBillPeriod(todayText, 2);
        expectBillSummary('共 2 笔 · 支出 ¥26.00');
      }
      expect(categoryTag, findsNothing);
      visible(['仅今天'], within: dateTag);
      expect(find.byTooltip('筛选').hitTestable(), findsOneWidget);
      visible([byAmount]);
      expect(t.keyword, '8');
      await showBillFilters(t);
      t.onlyCategory('全部分类');
    });
  }

  testWidgets('C25 窄屏横滑分类不移动搜索框右侧筛选图标，收起保留所选大类', (t) async {
    await t.open(rows: [tx('意外丢失', 500), tx('早餐', 800)], size: narrow);
    Finder toggle(String label) =>
        inside(billSearch, find.byTooltip(label)).hitTestable();
    final position = t.getCenter(toggle('筛选'));
    expect(position.dx, greaterThan(t.getCenter(billSearch).dx));
    await showBillFilters(t);
    expect(t.getCenter(toggle('收起')), position);
    expect(
      t.getBottomLeft(billSearch).dy,
      lessThan(t.getTopLeft(categoryStrip).dy),
    );
    expect(find.text('其他杂项').hitTestable(), findsNothing);
    final other = await t.scrollToCategory('其他杂项');
    expect(t.getCenter(toggle('收起')), position);
    await t.click(other);
    t.onlyCategory('其他杂项');
    expect(categoryTag.hitTestable(), findsOneWidget);
    t.rows(['意外丢失']);
    await hideBillFilters(t);
    expect(t.getCenter(toggle('筛选')), position);
    expect(billSearch.hitTestable(), findsOneWidget);
    expect(
      inside(categoryTag, find.text('其他杂项')).hitTestable(),
      findsOneWidget,
    );
    selected('其他杂项');
    expectBillPeriod('全部日期', 1);
    t.rows(['意外丢失']);
    await showBillFilters(t);
    t.onlyCategory('其他杂项');
    await t.selectedPeriod('全部日期');
    t.rows(['意外丢失']);
  });

  testWidgets('C30 取消方向筛选恢复全部大类和三笔流水', (t) async {
    final store = await t.open();
    await showBillFilters(t);
    await t.steps(['收入', '全部']);
    selected('全部');
    expect(t.categories.map((p) => p.label), [
      '全部分类',
      ...store.book.categories.where((c) => c.primary).map((c) => c.name),
    ]);
    expect(t.categories.every((p) => p.onTap != null), isTrue);
    visible([allThree]);
    t.rows(['工资收入', '早餐', '买菜']);
    absent([reset]);
    expectBillPeriod('全部日期', 3);
    expect(find.textContaining(RegExp(r' · \d+ 笔$')), findsNothing);
  });
}

void periods() {
  testWidgets('C31 今天覆盖零点到最后一分钟并排除相邻两天', (t) async {
    await t.open(
      rows: [
        tx('晚餐', 500, date: when(1, 23, 59)),
        tx('早餐', 800, date: today),
        tx('宵夜', 200, date: when(0, 23, 59)),
        tx('中餐', 900, date: when(-1)),
      ],
    );
    await chooseBillPeriod(t, '今天');
    expectBillPeriod(todayText, 2);
    t.rows(['宵夜', '早餐']);
  });

  testWidgets('C32 近七天包含六天前至今天的自然日', (t) async {
    await t.open(
      rows: [
        for (final n in [7, 6, 1, 0, -1])
          tx('早餐', 800, id: '第$n天', date: when(n)),
      ],
    );
    await chooseBillPeriod(t, '近 7 天');
    expectBillPeriod('${isoDay(when(6))} 至 $todayText', 3);
    t.rows(['第0天', '第1天', '第6天']);
  });

  testWidgets('C35 月初本月只显示首日一个日期', (t) async {
    var first = DateTime(2026, 3, 1);
    final store = LedgerStore.memory(now: first);
    await store.save(tx('地铁', 300, date: DateTime(2026, 2, 28, 23, 59)));
    await store.save(tx('早餐', 800, date: first));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BillsPage(
            store: store,
            initial: const BillsQuery(),
            clock: () => first,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await chooseBillPeriod(t, '本月');
    await t.selectedPeriod('本月');
    visible(['3 月'], within: dateButton);
    expectBillPeriod('2026-03-01', 1);
    t.rows(['早餐']);
    // 前台校时没有生命周期通知，展开筛选时也应刷新月份。
    first = DateTime(2026, 2, 28, 23, 59);
    await showBillFilters(t);
    await t.selectedPeriod('本月');
    visible(['2 月'], within: dateButton);
    expectBillPeriod('2026-02-01 至 2026-02-28', 1);
    t.rows(['地铁']);
  });
  testWidgets('C34 本月从月初到今天并排除未来流水', (t) async {
    final first = DateTime(today.year, today.month);
    await t.open(
      rows: [
        tx('地铁', 300, date: lastMonth),
        tx('早餐', 800, date: first),
        tx('买菜', 1800),
        tx('晚餐', 200, date: when(-1)),
      ],
    );
    await chooseBillPeriod(t, '本月');
    await t.selectedPeriod('本月');
    expectMonthCount(2);
    t.rows(['买菜', '早餐']);
  });

  testWidgets('C36 全部日期恢复上月早餐且保留其它条件', (t) async {
    await t.open(
      rows: [
        tx('早餐', 800, date: lastMonth, id: '上月'),
        tx('早餐', 800),
        tx('买菜', 800),
      ],
    );
    await t.labelTap('支出');
    await chooseBillPeriod(t, '今天');
    await showBillFilters(t);
    await t.labelTap('一日三餐');
    await t.query('8');
    t.rows(['早餐']);
    await chooseBillPeriod(t, '全部日期');
    await t.selectedPeriod('全部日期');
    selected('支出');
    t.onlyCategory('一日三餐');
    expect(t.keyword, '8');
    expectBillPeriod('全部日期', 2);
    t.rows(['早餐', '上月']);
    await chooseBillPeriod(t, '今天');
    await t.labelTap(byTime);
    await hideBillFilters(t);
    t.rows(['早餐']);
    await t.click(dateTag);
    expect(dateTag, findsNothing);
    selected('支出');
    t.onlyCategory('一日三餐');
    expect(t.keyword, '8');
    expect(find.byTooltip('筛选').hitTestable(), findsOneWidget);
    expectBillPeriod('全部日期', 2);
    visible([byAmount, '共 2 笔 · 支出 ¥16.00']);
    t.rows(['早餐', '上月']);
  });

  testWidgets('C38 自定义单日只列昨天的两笔买菜', (t) async {
    await t.open(
      rows: [
        tx('买菜', 100),
        tx('买菜', 200, id: '早', date: when(1, 6)),
        tx('买菜', 300, id: '晚', date: when(1, 20)),
      ],
    );
    await t.choose(when(1));
    await t.labelTap('确认范围');
    await t.selectedPeriod('自定义日期');
    visible(['账单明细']);
    expectBillPeriod(yesterdayText, 2);
    t.rows(['晚', '早']);
  });

  testWidgets('C39 自定义四月底至五月初与分类关键词取交集', (t) async {
    DateTime april(int d) => DateTime(today.year, 4, d);
    await t.open(
      rows: [
        for (var d = 29; d <= 32; d++)
          tx('早餐', 800, date: april(d), id: '第$d天'),
        tx('买菜', 800, date: april(31)),
      ],
    );
    await showBillFilters(t);
    await t.labelTap('一日三餐');
    await t.query('8');
    await t.choose(april(30), april(31));
    await t.labelTap('确认范围');
    t.onlyCategory('一日三餐');
    expect(t.keyword, '8');
    visible(['4月30日 – 5月1日'], within: dateButton);
    expectBillPeriod('${today.year}-04-30 至 ${today.year}-05-01', 2);
    expectBillSummary('共 2 笔 · 支出 ¥16.00');
    t.rows(['第31天', '第30天']);
  });

  testWidgets('C40 关闭未确认日期草稿仍按今天搜早餐', (t) async {
    await t.open();
    await chooseBillPeriod(t, '今天');
    await t.query('NightSnack');
    await t.choose(when(1));
    await t.click(find.byTooltip('关闭'));
    await t.selectedPeriod('今天');
    expect(t.keyword, 'NightSnack');
    expectBillPeriod(todayText, 1);
    t.rows(['早餐']);
  });

  testWidgets('C41 清空日期草稿后系统返回保留原范围与合计', (t) async {
    await t.open(
      rows: [
        tx('早餐', 800, date: when(2)),
        tx('买菜', 2200, date: when(1)),
        tx('晚餐', 400),
      ],
    );
    await t.choose(when(2), when(1));
    await t.labelTap('确认范围');
    Future<void> original() async {
      await t.selectedPeriod('自定义日期');
      expectBillPeriod('${isoDay(when(2))} 至 $yesterdayText', 2);
      expectBillSummary(expenseTwo);
      t.rows(['买菜', '早餐']);
    }

    await original();
    await chooseBillPeriod(t, '自定义日期');
    await t.labelTap('清空');
    expect(find.text('请选择'), findsNWidgets(2));
    await t.back();
    await original();
  });

  testWidgets('C42 自定义昨天后切今天只选中今天', (t) async {
    await t.open(
      rows: [
        tx('早餐', 800, date: when(1)),
        tx('买菜', 2200),
      ],
    );
    await t.choose(when(1));
    await t.labelTap('确认范围');
    await t.selectedPeriod('自定义日期');
    t.rows(['早餐']);
    await chooseBillPeriod(t, '今天');
    await t.selectedPeriod('今天');
    expectBillPeriod(todayText, 1);
    t.rows(['买菜']);
  });
}

void searches() {
  // 每行数据只在自己的 Widget 用例执行时构造，分类目录在 setUpAll 加载。
  List<Tx> salary() => [tx('工资收入', 123450), tx('早餐', 1200)];
  for (final (name, prepare, value, ids)
      in <(String, List<Tx> Function(), String, List<String>)>[
        (
          'C47 搜索大类片段命中多个子类',
          () => [tx('早餐', 800), tx('晚餐', 1200), tx('地铁', 300)],
          '三餐',
          ['早餐', '晚餐'],
        ),
        (
          'C48 子类片段排除同大类其他流水',
          () => [tx('买菜', 800), tx('日常用品', 200)],
          '用品',
          ['日常用品'],
        ),
        ('C50 英文关键词忽略大小写和两端空格并即时命中', () => three, '  nIgHt  ', ['早餐']),
        (
          'C51 搜索短语中间空格按原文匹配',
          () => [tx('买菜', 800, note: '早餐 补货'), tx('地铁', 200, note: '早餐临时补货')],
          '早餐 补货',
          ['买菜'],
        ),
        ('C52 子类与备注不能拼接为关键词', () => [tx('早餐', 800, note: '牛奶')], '早餐牛奶', []),
        (
          'C53 小数金额片段命中两笔不同整数金额',
          () => [tx('早餐', 2940), tx('买菜', 12945), tx('地铁', 2905)],
          '29.4',
          ['早餐', '买菜'],
        ),
        ('C54 用无分隔符的数字查带千分位的收入', salary, '1234.50', ['工资收入']),
        ('C55 用人民币符号及千分位查询收入', salary, '¥1,234.50', ['工资收入']),
        ('C56 收入前缀加号不参与搜索', () => [tx('工资收入', 123450)], '+¥1,234.50', []),
        (
          'C57 数字同时命中备注和金额并计入支出',
          () => [tx('买菜', 2200, note: '桌号 80'), tx('早餐', 8000), tx('地铁', 500)],
          '80',
          ['买菜', '早餐'],
        ),
        (
          'C58 搜索范围不包含记录日期',
          () => [tx('早餐', 800, date: DateTime(2026, 5, 6))],
          '2026-05-06',
          [],
        ),
      ]) {
    testWidgets(name, (t) async {
      await t.open(rows: prepare());
      await t.query(value);
      expect(t.keyword, value);
      t.rows(ids, ordered: false);
      expectBillPeriod('全部日期', ids.length);
      if (ids.isEmpty) {
        visible([none, reset]);
      } else {
        absent([none]);
        for (final id in ids) {
          expect(inRow(id, id), findsOneWidget);
        }
      }
      if (ids.contains('工资收入')) {
        expect(inRow('工资收入', '+¥1,234.50'), findsOneWidget);
      }
      if (value == '80') visible(['共 2 笔 · 支出 ¥102.00']);
      if (value.trim() == 'nIgHt') {
        expect(inRow('早餐', '08:35 · 一日三餐 · NightSnack'), findsOneWidget);
      }
    });
  }

  testWidgets('C59 纯空格收起摘要不显示空引号仍可重置', (t) async {
    await t.open();
    await showBillFilters(t);
    await t.query('   ');
    await hideBillFilters(t);
    expect(t.keyword, '   ');
    t.rows(['工资收入', '早餐', '买菜']);
    expectBillPeriod('全部日期', 3);
    visible([allThree, reset]);
    expect(find.textContaining(RegExp(r'“\s*”|「\s*」')), findsNothing);
    await t.labelTap(reset);
    expect(t.keyword, isEmpty);
    absent([reset]);
    expectBillPeriod('全部日期', 3);
  });

  for (final (name, whole) in [
    ('C60 删除多余的末字符即时恢复一笔结果', false),
    ('首次整段输入无匹配关键词后可直接退格继续查账', true),
  ]) {
    testWidgets(name, (t) async {
      await t.open();
      if (!whole) await showBillFilters(t);
      await t.click(billSearch);
      if (!whole) {
        t.testTextInput.enterText('NightSnack');
        await t.pumpAndSettle();
        t.rows(['早餐']);
      }
      final before = t
          .widget<EditableText>(find.byType(EditableText))
          .focusNode;
      expect(before.hasFocus, isTrue);
      expect(t.testTextInput.isVisible, isTrue);
      t.testTextInput.enterText('NightSnackX');
      await t.pumpAndSettle();
      visible([none]);
      expect(t.keyword, 'NightSnackX');
      final after = t.widget<EditableText>(find.byType(EditableText)).focusNode;
      expect(after, same(before));
      final keyboard = t.testTextInput.isVisible;
      // 复用同一输入连接。重新点击或调用 tester.enterText 会掩盖意外失焦。
      t.testTextInput.enterText(t.keyword.substring(0, t.keyword.length - 1));
      await t.pumpAndSettle();
      expect(
        (keyboard, after.hasFocus, t.keyword),
        (true, true, 'NightSnack'),
        reason: '无匹配后应能直接删去 X，不必重新点击搜索框',
      );
      absent([none]);
      t.rows(['早餐']);
      expectBillPeriod('全部日期', 1);
      expectBillSummary(breakfastOnly);
    });
  }

  testWidgets('C61 清空搜索仍按金额列出今天的餐费支出', (t) async {
    await t.open(
      rows: [
        tx('早餐', 800),
        tx('晚餐', 1800),
        tx('买菜', 500),
        tx('早餐', 1000, date: when(1), id: '昨日'),
      ],
    );
    await chooseBillPeriod(t, '今天');
    await showBillFilters(t);
    await t.steps(['支出', '一日三餐', byTime]);
    await t.query('早餐');
    t.rows(['早餐']);
    await t.click(find.byTooltip('清空搜索'));
    expect(find.byTooltip('清空搜索'), findsNothing);
    expect(t.keyword, isEmpty);
    await t.selectedPeriod('今天');
    selected('支出');
    t.onlyCategory('一日三餐');
    t.rows(['晚餐', '早餐']);
    visible([byAmount, '共 2 笔 · 支出 ¥26.00']);
  });

  testWidgets('C62 子类改名后用新名查回原金额', (t) async {
    await t.open(rows: [tx('早餐', 800)], rename: {'早餐': '早饭'});
    await t.query('早饭');
    t.rows(['早餐']);
    visible(['早饭', '¥8.00'], within: body('早餐'));
  });

  testWidgets('C63 同名咖啡显示各自父类且能按大类分开查', (t) async {
    await t.open(
      rows: [tx('早餐', 800), tx('买菜', 2200)],
      rename: {'早餐': '咖啡', '买菜': '咖啡'},
    );
    await t.query('咖啡');
    t.rows(['早餐', '买菜'], ordered: false);
    visible(['咖啡', '08:35 · 一日三餐'], within: body('早餐'));
    visible(['咖啡', '08:35 · 生活开支'], within: body('买菜'));
    await showBillFilters(t);
    await t.labelTap('一日三餐');
    t.rows(['早餐']);
    expect(t.keyword, '咖啡');
  });

  for (final (name, drag) in [
    ('C70 模拟键盘出现和轻点汇总空白收起', false),
    ('C71 拖动搜索结果收起模拟键盘且列表滚动', true),
  ]) {
    testWidgets(name, (t) async {
      await t.open(
        rows: [
          for (int i = 0; i < 30; i++)
            tx('早餐', 800, id: '早餐$i', date: when(0, 8, i)),
          tx('买菜', 2200),
        ],
        size: drag ? const Size(360, 844) : narrow,
      );
      if (drag) await showBillFilters(t);
      await t.click(billSearch);
      await t.query('早餐');
      expect(t.testTextInput.isVisible, isTrue);
      t.view.viewInsets = const FakeViewPadding(bottom: 200);
      await t.pumpAndSettle();
      final outside = MediaQuery.viewInsetsOf(t.element(find.byType(PageFrame)))
          .bottom;
      final insideScaffold = MediaQuery.viewInsetsOf(t.element(billSearch))
          .bottom;
      expect(outside, 200);
      final tabs = [
        for (final label in ['明细', '概览'])
          if (find.text(label).hitTestable().evaluate().isNotEmpty) label,
      ];
      final first = body('早餐29');
      final focus = t.widget<EditableText>(find.byType(EditableText)).focusNode;
      expect(focus.hasFocus, isTrue);
      final before = t.getTopLeft(first).dy;
      if (drag) {
        await t.drag(first.hitTestable(), const Offset(0, -105));
      } else {
        expect(billSummary.hitTestable(), findsOneWidget);
        await t.tapAt(t.getTopLeft(billSummary) + const Offset(7, 18));
      }
      await t.pumpAndSettle();
      // 先验证应用确实关闭输入连接，再模拟系统撤销键盘占位。
      expect(t.testTextInput.isVisible, isFalse);
      expect(focus.hasFocus, isFalse);
      if (drag) expect(t.getTopLeft(first).dy, lessThan(before - 40));
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      visible(['明细', '概览', '共 30 笔 · 支出 ¥240.00']);
      expect(t.keyword, '早餐');
      absent(['编辑', '删除']);
      expect(
        tabs,
        isEmpty,
        reason: '键盘出现时底栏仍可见且可点击，页面外层下边距 $outside，搜索框所在区域下边距 $insideScaffold',
      );
    });
  }

  testWidgets('C72 窄屏粘贴八十字收起筛选后搜索框可横滑且保留全文', (t) async {
    final text = '今天去了菜市场买菜' * 8 + '回来下厨做饭吃了';
    expect(text.length, 80);
    await t.open(
      rows: [tx('买菜', 2200, note: text)],
      size: narrow,
    );
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => switch (call.method) {
        'Clipboard.getData' => {'text': text},
        'Clipboard.hasStrings' => {'value': true},
        _ => null,
      },
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await showBillFilters(t);
    await t.click(billSearch);
    await t
        .state<EditableTextState>(find.byType(EditableText))
        .pasteText(SelectionChangedCause.toolbar);
    await t.pumpAndSettle();
    expect(t.keyword, text);
    await hideBillFilters(t);
    expect(t.testTextInput.isVisible, isFalse);
    expect(billSearch.hitTestable(), findsOneWidget);
    expect(t.keyword, text);
    expect(t.widget<TextField>(billSearch).maxLines, 1);
    final scroll = t
        .state<ScrollableState>(inside(billSearch, find.byType(Scrollable)))
        .position;
    expect(scroll.axis, Axis.horizontal);
    final before = scroll.pixels;
    await t.drag(
      billSearch,
      Offset(before > scroll.maxScrollExtent / 2 ? 90 : -90, 0),
    );
    await t.pumpAndSettle();
    expect(scroll.pixels, isNot(before));
    expect(t.keyword, text);
    expectBillPeriod('全部日期', 1);
    expect(dateButton.hitTestable(), findsOneWidget);
    expect(
      inside(billSummary, find.text('共 1 笔')).hitTestable(),
      findsOneWidget,
    );
    expect(find.text(reset).hitTestable(), findsOneWidget);
    await showBillFilters(t);
    expect(t.keyword, text);
    t.rows(['买菜']);
    await hideBillFilters(t);
    await t.labelTap(reset);
    expect(t.keyword, isEmpty);
    absent([reset]);
  });
}

extension Presentation on WidgetTester {
  void sortPosition(String mode) {
    final button = find.ancestor(
      of: find.text(mode),
      matching: find.byType(Pill),
    );
    final sort = getRect(button.hitTestable());
    final totals = getRect(billSummary);
    expect(sort.right, closeTo(getRect(billSearch).right, .01));
    expect(sort.right, closeTo(totals.right, .01));
    expect(sort.top - getRect(categoryStrip).bottom, closeTo(10, .01));
    expect(totals.top - sort.bottom, closeTo(10, .01));
  }

  void ellipsis(Finder f, int lines) {
    final text = widget<Text>(f);
    expect(text.maxLines, lines);
    expect(text.overflow, TextOverflow.ellipsis);
    expect(renderObject<RenderParagraph>(f).didExceedMaxLines, isTrue);
  }

  void completeAmount(Finder f) {
    final text = renderObject<RenderParagraph>(f);
    expect(text.didExceedMaxLines, isFalse);
    final bounds = MatrixUtils.transformRect(
      text.getTransformTo(null),
      text.paintBounds,
    );
    expect(bounds.left, greaterThanOrEqualTo(0));
    expect(bounds.right, lessThanOrEqualTo(view.physicalSize.width));
    expect(bounds.height, greaterThan(0));
    expect(f.hitTestable(), findsOneWidget);
  }

  void dayTotals(String firstId, DateTime date, List<String> amounts) {
    final header = inside(row(firstId), find.text(heading(date)));
    expect(header, findsOneWidget);
    final pills = inside(row(firstId), find.byType(Pill));
    expect(widgetList<Pill>(pills).map((p) => p.label), amounts);
    for (final value in amounts) {
      final tag = inside(pills, find.text(value));
      expect(getCenter(tag).dx, greaterThan(getCenter(header).dx));
    }
  }
}

const longName = '这是一个专门核对分类名称是否会被截断的超长分类名称';
final longNote = '本月全家采购日用品和各类食物的开销。' * 24 + '核对码XYZ';

void ordering() {
  testWidgets('C73 打乱录入后按日期分组各组时间倒序', (t) async {
    await t.open(
      rows: [
        tx('早餐', 800),
        tx('晚餐', 1800, date: when(1, 20)),
        tx('中餐', 1000, date: when(0, 12)),
      ],
    );
    await showBillFilters(t);
    t.sortPosition(byTime);
    visible([heading(today), heading(when(1))]);
    t.rows(['中餐', '早餐', '晚餐']);
    t.dayTotals('中餐', today, ['¥18.00']);
    t.dayTotals('晚餐', when(1), ['¥18.00']);
  });

  testWidgets('C74 同月同日的日期标题仅去年带年份且星期正确', (t) async {
    final current = DateTime(today.year, 5, 6);
    final old = DateTime(today.year - 1, 5, 6);
    await t.open(
      rows: [
        tx('早餐', 800, date: current),
        tx('晚餐', 600, date: old),
      ],
    );
    visible([heading(current), heading(old)]);
    t.rows(['早餐', '晚餐']);
  });

  testWidgets('C75 日合计分列今日收支和昨日支出', (t) async {
    await t.open(
      rows: [
        ...three,
        tx('地铁', 300, date: when(1)),
      ],
    );
    t.dayTotals('工资收入', today, ['+¥500.00', '¥30.00']);
    t.dayTotals('地铁', when(1), ['¥3.00']);
  });

  testWidgets('C76 日合计与顶部总计只包括命中的早餐', (t) async {
    await t.open(
      rows: [
        ...three,
        tx('早餐', 600, id: '昨日', date: when(1)),
      ],
    );
    await t.query('早餐');
    t.rows(['早餐', '昨日']);
    t.dayTotals('早餐', today, ['¥8.00']);
    t.dayTotals('昨日', when(1), ['¥6.00']);
    visible(['共 2 笔 · 支出 ¥14.00']);
  });

  testWidgets('C77 有无备注的行均显示图标和正确的收支格式', (t) async {
    final store = await t.open();
    for (final (name, line, value) in [
      ('早餐', '08:35 · 一日三餐 · NightSnack', '¥8.00'),
      ('工资收入', '16:45 · 职业收入', '+¥500.00'),
    ]) {
      final item = body(name);
      expect(
        t.widget<CatIcon>(inside(item, find.byType(CatIcon))).code,
        store.book.leaves.singleWhere((c) => c.name == name).icon,
      );
      expect(
        t.widgetList<Text>(inside(item, find.byType(Text))).map((w) => w.data),
        [name, line, value],
      );
    }
    expect(t.widget<Text>(inRow('工资收入', '+¥500.00')).style!.color, green);
  });

  testWidgets('C78 跨日混合收支按金额排列且每行显示完整日期', (t) async {
    await t.open(
      rows: [
        tx('早餐', 800),
        tx('工资收入', 5000, date: when(0, 17)),
        tx('买菜', 10000, date: when(1, 10)),
      ],
    );
    await showBillFilters(t);
    await t.labelTap(byTime);
    t.sortPosition(byAmount);
    visible([reset]);
    absent([heading(today), heading(when(1))]);
    t.rows(['买菜', '工资收入', '早餐']);
    for (final (id, line) in [
      ('买菜', '$yesterdayText · 10:00 · 生活开支'),
      ('工资收入', '$todayText · 17:00 · 职业收入'),
      ('早餐', '$todayText · 08:35 · 一日三餐'),
    ]) {
      expect(inRow(id, line), findsOneWidget);
      expect(inside(row(id), find.byType(Pill)), findsNothing);
    }
    await hideBillFilters(t);
    final sort = find.ancestor(
      of: find.text(byAmount),
      matching: find.byType(Pill),
    );
    expect(
      t.getRect(sort.hitTestable()).right,
      closeTo(t.getRect(billSearch).right, .01),
    );
    await t.labelTap(reset);
    absent([reset, byAmount, byTime]);
    visible([heading(today), heading(when(1))]);
    t.rows(['工资收入', '早餐', '买菜']);
  });

  testWidgets('C80 同额按今天晚早再昨天晚早倒序', (t) async {
    await t.open(
      rows: [
        for (final ago in [1, 0])
          for (final h in [8, 20])
            tx('早餐', 800, id: '$ago-$h', date: when(ago, h)),
      ],
    );
    await showBillFilters(t);
    await t.labelTap(byTime);
    t.rows(['0-20', '0-8', '1-20', '1-8']);
  });

  testWidgets('C81 同时同额反复切排序仍各有甲乙一笔', (t) async {
    await t.open(
      rows: [
        for (final s in ['甲', '乙']) tx('早餐', 800, id: s, note: s),
      ],
    );
    await showBillFilters(t);
    for (final mode in [byTime, byAmount, byTime]) {
      visible([mode, '共 2 笔 · 支出 ¥16.00']);
      t.rows(['甲', '乙'], ordered: false);
      for (final s in ['甲', '乙']) {
        expect(inside(body(s), find.textContaining(s)), findsOneWidget);
      }
      await t.labelTap(mode);
    }
  });

  testWidgets('C83 切回时间排序恢复日期分组并保持当日支出合计', (t) async {
    await t.open();
    await t.labelTap('支出');
    await chooseBillPeriod(t, '今天');
    await showBillFilters(t);
    await t.labelTap(byTime);
    visible([expenseTwo]);
    await t.labelTap(byAmount);
    t.sortPosition(byTime);
    visible([reset, expenseTwo]);
    t.dayTotals('早餐', today, ['¥30.00']);
    t.rows(['早餐', '买菜']);
  });

  testWidgets('C84 窄屏两种排序下极端金额完整且末行可点', (t) async {
    await t.open(
      rows: [
        tx('工资收入', 99999999999, note: longNote, date: when(0, 18)),
        tx('早餐', 1, note: longNote),
      ],
      size: const Size(320, 420),
      rename: {'工资收入': longName, '早餐': longName},
    );
    await showBillFilters(t);
    for (final mode in [byTime, byAmount]) {
      visible([mode]);
      for (final (id, value) in [
        ('工资收入', '+¥999,999,999.99'),
        ('早餐', '¥0.01'),
      ]) {
        // 筛选展开时，超长备注可能使末行尚未进入懒加载区域。
        await t.scrollUntilVisible(
          body(id),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        t.completeAmount(inRow(id, value));
        t.ellipsis(inRow(id, longName), 1);
        t.ellipsis(
          inside(body(id), find.textContaining(longNote)),
          mode == byTime ? 2 : 1,
        );
      }
      expect(
        t.getBottomLeft(body('早餐')).dy,
        lessThan(t.getTopLeft(find.text('明细')).dy),
      );
      await t.tap(body('早餐').hitTestable());
      await t.pumpAndSettle();
      visible(['账单详情', '¥0.01']);
      await t.back();
      if (mode == byTime) await t.labelTap(byTime);
    }
  });
}

extension Swipes on WidgetTester {
  Offset middle(String id) =>
      Offset(view.physicalSize.width / 2, getCenter(body(id)).dy);
  Future<void> swipe(String id) async {
    if (body(id).hitTestable().evaluate().isEmpty) {
      await ensureVisible(body(id));
      await pumpAndSettle();
    }
    final point = middle(id);
    await dragFrom(point, Offset(3 - point.dx, 0));
    await pumpAndSettle();
    actions(id);
  }

  void actions([String? id]) {
    for (final label in ['编辑', '删除']) {
      expect(find.text(label), id == null ? findsNothing : findsOneWidget);
      if (id != null) {
        expect(inside(row(id), find.text(label)).hitTestable(), findsOneWidget);
      }
    }
    expect(dialog, findsNothing);
    expect(find.byType(DetailPage), findsNothing);
  }

  Future<void> quick(String id, {bool delete = false}) async {
    await swipe(id);
    await labelTap(delete ? '删除' : '编辑');
  }
}

extension EntryChecks on WidgetTester {
  Future<void> detail(String id) async {
    await click(body(id));
    visible(['账单详情']);
  }

  Future<void> editDetail(String id) async {
    await detail(id);
    await labelTap('编辑这笔');
    visible(['取消']);
  }

  Future<void> repeat(String id) async {
    await detail(id);
    await labelTap('再记一笔');
    visible(['清零']);
    absent(['取消']);
  }

  Future<void> save({bool add = false}) async {
    await labelTap('保存');
    expect(find.textContaining(add ? '已记下「' : '已保存「'), findsOneWidget);
    await pump(const Duration(seconds: 2));
    await pumpAndSettle();
  }

  Future<void> saveAndReturn({bool add = false}) async {
    await save(add: add);
    await labelTap('返回');
  }

  Future<void> chooseChild(String label) =>
      click(inside(find.byType(GridView), find.text(label)));
  Future<void> group(String label) =>
      click(inside(find.byType(Strip), find.textContaining('$label · ')));
  Future<void> changeNote(String note) async {
    await labelTap('已备注');
    await enterText(noteBox, note);
    await pumpAndSettle();
    await labelTap('完成');
  }

  void filled(
    String value, {
    required String child,
    bool income = false,
    bool yesterday = true,
    bool editing = true,
  }) {
    expect(find.byType(EntryPage), findsOneWidget);
    selected(income ? '收入' : '支出');
    final parent = income ? '职业收入' : '生活开支';
    expect(
      find.byWidgetPredicate(
        (w) => w is Pill && w.active && w.label.startsWith('$parent · '),
      ),
      findsOneWidget,
    );
    final active = selectedItems;
    expect(
      inside(inside(find.byType(GridView), active), find.text(child)),
      findsOneWidget,
    );
    expect(inside(active, find.text(yesterday ? '昨天' : '今天')), findsOneWidget);
    final d = when(yesterday ? 1 : 0);
    visible(['${two(d.month)}/${two(d.day)}', editing ? '取消' : '清零']);
    expect(digits, value);
  }
}

void details() {
  testWidgets('C94 早餐支出详情展示原账本时间备注图标和可用操作', (t) async {
    final store = await t.open(
      rows: [tx('早餐', 1235, date: when(1, 8, 35), note: '鸡蛋牛奶')],
    );
    await t.detail('早餐');
    visible(['一日三餐 / 早餐', '¥12.35', '$yesterdayText 08:35', '家庭账本', '鸡蛋牛奶']);
    expect(
      t.widget<CatIcon>(find.byType(CatIcon)).code,
      store.book.cat(store.book.rows.single.categoryId).icon,
    );
    for (final label in ['再记一笔', '编辑这笔', '删除账单']) {
      final button = find.ancestor(
        of: find.text(label),
        matching: find.byType(Pill),
      );
      expect(t.widget<Pill>(button.hitTestable()).onTap, isNotNull);
    }
  });

  testWidgets('C95 无备注的工资详情显示绿色正额和无', (t) async {
    await t.open();
    await t.detail('工资收入');
    visible(['职业收入 / 工资收入', '备注说明', '无']);
    expect(t.widget<Text>(find.text('+¥500.00')).style!.color, green);
  });

  testWidgets('C96 窄屏从省略行进入详情滚动查看备注尾码与操作', (t) async {
    await t.open(
      rows: [tx('买菜', 2200, note: longNote)],
      size: narrow,
    );
    t.ellipsis(inside(body('买菜'), find.textContaining('核对码XYZ')), 2);
    await t.detail('买菜');
    await t.drag(find.byType(ListView), const Offset(0, -1600));
    await t.pumpAndSettle();
    final note = find.text(longNote);
    final paragraph = t.renderObject<RenderParagraph>(note);
    expect(paragraph.didExceedMaxLines, isFalse);
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(
        baseOffset: longNote.indexOf('核对码'),
        extentOffset: longNote.length,
      ),
    );
    expect(boxes, isNotEmpty);
    for (final box in boxes) {
      expect(
        paragraph.localToGlobal(box.toRect().topLeft).dy,
        greaterThanOrEqualTo(0),
      );
      expect(
        paragraph.localToGlobal(box.toRect().bottomRight).dy,
        lessThanOrEqualTo(narrow.height),
      );
    }
    for (final label in ['删除账单', '编辑这笔']) {
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
  });

  testWidgets('C97 搜索结果进详情收模拟键盘并保留原金额排序', (t) async {
    await t.open();
    await showBillFilters(t);
    await t.labelTap(byTime);
    await t.query('NightSnack');
    expect(t.testTextInput.isVisible, isTrue);
    t.view.viewInsets = const FakeViewPadding(bottom: 250);
    await t.pumpAndSettle();
    await t.detail('早餐');
    expect(t.testTextInput.isVisible, isFalse);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    await t.click(find.byType(RoundBack));
    expect(t.testTextInput.isVisible, isFalse);
    expect(t.keyword, 'NightSnack');
    visible(['账单明细', byAmount, breakfastOnly]);
    t.rows(['早餐']);
  });

  testWidgets('C98 从概览同额早餐选择乙并返回原滚动位置', (t) async {
    await t.open(
      rows: [
        for (final note in ['甲', '乙']) tx('早餐', 800, note: note, id: note),
      ],
      size: narrow,
      overview: true,
    );
    await t.drag(find.byType(ListView), const Offset(0, -340));
    await t.pumpAndSettle();
    final pos = t.getTopLeft(body('乙').hitTestable());
    await t.detail('乙');
    visible(['一日三餐 / 早餐', '¥8.00', '乙']);
    absent(['甲']);
    await t.back();
    selected('概览');
    expect(t.getTopLeft(body('乙').hitTestable()), pos);
  });

  testWidgets('C99 详情编辑买菜回填原分类金额日期备注', (t) async {
    await t.open(
      rows: [tx('买菜', 580, date: when(1), note: '青菜')],
    );
    await t.editDetail('买菜');
    t.filled('5.80', child: '买菜');
    await t.labelTap('已备注');
    expect(t.widget<TextFormField>(noteBox).initialValue, '青菜');
  });

  testWidgets('C100 快捷编辑工资直接回填收入和昨日记录', (t) async {
    await t.open(
      rows: [tx('工资收入', 50000, date: when(1), note: '补发')],
    );
    await t.quick('工资收入');
    t.filled('500.00', child: '工资收入', income: true);
    visible(['已备注']);
    await t.back();
    visible(['账单明细']);
  });
}

void edits() {
  testWidgets('C103 保存修改后提示新金额并清空录入框', (t) async {
    await t.open(rows: [tx('早餐', 1235)]);
    await t.editDetail('早餐');
    await t.steps(['8', '保存']);
    visible(['已保存「早餐 ¥8.00」', '已记 1 笔', '清零', '返回']);
    expect(find.byType(EntryPage), findsOneWidget);
    expect(t.digits, isEmpty);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('C104 详情和明细同步更新为八元并只保留原行', (t) async {
    final store = await t.open(rows: [tx('早餐', 1235)]);
    visible(['共 1 笔 · 支出 ¥12.35']);
    await t.editDetail('早餐');
    await t.labelTap('8');
    await t.saveAndReturn();
    visible(['账单详情', '¥8.00']);
    absent(['¥12.35']);
    await t.click(find.byType(RoundBack));
    visible([breakfastOnly]);
    t.rows(['早餐']);
    expect(inRow('早餐', '¥8.00'), findsOneWidget);
    expect(store.book.rows.single.cents, 800);
  });

  testWidgets('C105 快捷改为三十元后返回列表并自动重排', (t) async {
    await t.open();
    await showBillFilters(t);
    await t.labelTap(byTime);
    t.rows(['工资收入', '买菜', '早餐']);
    await t.quick('早餐');
    await t.steps(['3', '0']);
    await t.saveAndReturn();
    visible(['账单明细', byAmount, '共 3 笔 · 支出 ¥52.00 · 收入 +¥500.00']);
    t.actions();
    t.rows(['工资收入', '早餐', '买菜']);
    expect(inRow('早餐', '¥30.00'), findsOneWidget);
  });

  testWidgets('C106 原金额搜索在修改后不再命中并可用新金额找回', (t) async {
    await t.open(rows: [tx('早餐', 1235), tx('工资收入', 20000)]);
    await t.query('12.35');
    await t.editDetail('早餐');
    await t.labelTap('8');
    await t.saveAndReturn();
    visible(['账单详情', '¥8.00']);
    await t.back();
    expect(t.keyword, '12.35');
    visible([none]);
    await t.query('8.00');
    t.rows(['早餐']);
    visible([breakfastOnly]);
  });

  testWidgets('C107 同一大类编辑子类后仍命中且支出不变', (t) async {
    await t.open(rows: [three.first]);
    await showBillFilters(t);
    await t.labelTap('一日三餐');
    await t.quick('早餐');
    await t.chooseChild('中餐');
    await t.saveAndReturn();
    t.onlyCategory('一日三餐');
    t.rows(['早餐']);
    visible(['中餐', '¥8.00'], within: body('早餐'));
    visible([breakfastOnly]);
    absent(['早餐']);
  });

  testWidgets('C108 改到生活开支后退出餐费筛选并可从全部找回', (t) async {
    await t.open(rows: [tx('早餐', 800), tx('晚餐', 1000)]);
    await showBillFilters(t);
    await t.labelTap('一日三餐');
    await t.quick('早餐');
    await t.group('生活开支');
    visible(['一日三餐', '早餐']);
    final activeChild = inside(find.byType(GridView), selectedItems);
    expect(activeChild, findsNothing);
    await t.chooseChild('买菜');
    expect(inside(activeChild, find.text('买菜')), findsOneWidget);
    await t.saveAndReturn();
    t.onlyCategory('一日三餐');
    t.rows(['晚餐']);
    visible(['共 1 笔 · 支出 ¥10.00']);
    await t.labelTap('全部分类');
    t.rows(['早餐', '晚餐'], ordered: false);
    visible(['买菜', '共 2 笔 · 支出 ¥18.00']);
  });

  for (final (name, toIncome) in [
    ('C109 把早餐改为工资收入并更新原支出筛选', true),
    ('C110 工资收入改为房租后收入归零并纳入支出', false),
  ]) {
    testWidgets(name, (t) async {
      final store = await t.open();
      final id = toIncome ? '早餐' : '工资收入';
      final target = toIncome ? '工资收入' : '房租';
      await t.labelTap(toIncome ? '支出' : '收入');
      await t.quick(id);
      await t.labelTap(toIncome ? '收入' : '支出');
      if (!toIncome) await t.group('家庭支出');
      await t.chooseChild(target);
      await t.saveAndReturn();
      t.rows(toIncome ? ['买菜'] : []);
      visible([toIncome ? '共 1 笔 · 支出 ¥22.00' : '共 0 笔 · 收入 +¥0.00']);
      await t.labelTap('全部');
      t.rows(['工资收入', '早餐', '买菜']);
      visible([
        toIncome ? '共 3 笔 · 支出 ¥22.00 · 收入 +¥508.00' : '共 3 笔 · 支出 ¥530.00',
      ]);
      expect(inRow(id, target), findsOneWidget);
      if (!toIncome) absent(['工资收入']);
      final tx = store.book.rows.singleWhere((r) => r.id == id);
      expect(tx.income, toIncome);
      expect(tx.cents, toIncome ? 800 : 50000);
    });
  }

  testWidgets('C111 改为昨天保留时分且退出今天筛选', (t) async {
    await t.open(rows: [tx('早餐', 800)]);
    await chooseBillPeriod(t, '今天');
    await t.editDetail('早餐');
    await t.labelTap('昨天');
    await t.saveAndReturn();
    visible(['账单详情', '$yesterdayText 08:35']);
    await t.back();
    await t.selectedPeriod('今天');
    visible([none]);
    await chooseBillPeriod(t, '全部日期');
    visible([heading(when(1)), '早餐', '08:35 · 一日三餐']);
  });

  testWidgets('C112 改备注后只有新关键词命中且时间金额未变', (t) async {
    final original = tx('早餐', 800, note: '甲店');
    final store = await t.open(rows: [original]);
    await t.query('甲店');
    await t.quick('早餐');
    await t.changeNote('乙店');
    await t.saveAndReturn();
    expect(t.keyword, '甲店');
    visible([none]);
    await t.query('乙店');
    t.rows(['早餐']);
    visible([breakfastOnly, '08:35 · 一日三餐 · 乙店']);
    expect(store.book.rows.single.toJson(), {
      ...original.toJson(),
      'note': '乙店',
    });
  });

  testWidgets('C113 清空备注后详情为无且旧关键词不再命中', (t) async {
    await t.open(rows: [tx('早餐', 800, note: '甲店')]);
    await t.editDetail('早餐');
    await t.steps(['已备注', '清空备注']);
    await t.saveAndReturn();
    visible(['账单详情', '备注说明', '无']);
    await t.back();
    await t.query('甲店');
    visible([none]);
  });

  testWidgets('C114 键盘取消清空修改内容但保留日期与分类', (t) async {
    final store = await t.open(
      rows: [tx('买菜', 2200, date: when(1), note: '青菜')],
    );
    await t.quick('买菜');
    await t.steps(['3', '0', '取消']);
    t.filled('', child: '买菜', editing: false);
    visible(['备注', '返回']);
    absent(['已备注', '取消']);
    expect(store.book.rows.single.cents, 2200);
    expect(store.book.rows.single.note, '青菜');
  });

  testWidgets('C115 取消编辑后直接保存新增昨天买菜而不覆盖原账', (t) async {
    final store = await t.open(rows: [tx('买菜', 2200, date: when(1))]);
    await t.quick('买菜');
    await t.steps(['取消', '6']);
    await t.saveAndReturn(add: true);
    visible(['共 2 笔 · 支出 ¥28.00', heading(when(1))]);
    expect(find.text('买菜'), findsNWidgets(2));
    expect(store.book.rows.map((r) => day(r.date)), [when(1), when(1)]);
    expect(store.book.rows.map((r) => r.cents), unorderedEquals([600, 2200]));
    expect(inRow('买菜', '¥22.00'), findsOneWidget);
  });

  testWidgets('C116 收入改到六百未保存系统返回原详情', (t) async {
    final store = await t.open();
    await t.editDetail('工资收入');
    await t.steps(['6', '0', '0']);
    expect(t.digits, '600');
    await t.back();
    visible(['账单详情', '职业收入 / 工资收入', '+¥500.00']);
    expect(store.book.rows.total(true), 50000);
  });

  testWidgets('C117 快捷编辑改分类后点左上返回丢弃更改', (t) async {
    await t.open();
    await t.query('早餐');
    await t.quick('早餐');
    await t.chooseChild('晚餐');
    await t.click(find.byType(RoundBack));
    expect(t.keyword, '早餐');
    t.rows(['早餐']);
    visible([breakfastOnly]);
    t.actions();
  });

  testWidgets('C118 编辑金额归零只有返回且原账金额不变', (t) async {
    await t.open(rows: [tx('早餐', 800)]);
    await t.editDetail('早餐');
    await t.labelTap('0');
    expect(t.digits, '0');
    absent(['保存']);
    await t.labelTap('返回');
    visible(['账单详情', '一日三餐 / 早餐', '¥8.00']);
  });

  testWidgets('C119 选无子类的大类保存提示并保留原账', (t) async {
    final store = await t.open(
      rows: [tx('早餐', 800)],
      extra: [
        const Category(
          id: 'empty',
          name: '无子类',
          income: false,
          icon: 'group0.0',
        ),
      ],
    );
    final original = store.book.toJson();
    await t.editDetail('早餐');
    await t.group('无子类');
    visible(['请先在分类管理中添加二级分类']);
    await t.labelTap('保存');
    visible(['请选择二级分类', '取消', '保存']);
    expect(t.digits, '8.00');
    await t.pump(const Duration(seconds: 2));
    await t.back();
    visible(['一日三餐 / 早餐', '¥8.00']);
    expect(store.book.toJson(), original);
  });

  testWidgets('C121 从本次已记再改同一笔队列和账本均不重复', (t) async {
    final store = await t.open(rows: [tx('早餐', 800)]);
    await t.editDetail('早餐');
    await t.labelTap('9');
    await t.save();
    visible(['已记 1 笔', '¥9.00'], within: receipt);
    await t.click(inside(receipt, find.text('早餐')));
    expect(t.digits, '9.00');
    visible(['取消修改'], within: receipt);
    await t.steps(['1', '0']);
    await t.save();
    visible(['已记 1 笔', '早餐', '¥10.00', '修改'], within: receipt);
    await t.labelTap('返回');
    visible(['账单详情', '¥10.00']);
    await t.back();
    t.rows(['早餐']);
    visible(['共 1 笔 · 支出 ¥10.00']);
    expect(store.book.rows.single.id, '早餐');
  });
}

void repeats() {
  testWidgets('C124 再记上月买菜沿用金额分类备注并换到今天', (t) async {
    await t.open(
      rows: [tx('买菜', 580, date: lastMonth, note: '青菜')],
    );
    await t.repeat('买菜');
    t.filled('5.80', child: '买菜', yesterday: false, editing: false);
    await t.labelTap('已备注');
    expect(t.widget<TextFormField>(noteBox).initialValue, '青菜');
  });

  testWidgets('C126 再记昨日工资按保存时间新增并返回原详情', (t) async {
    final original = tx('工资收入', 50000, date: when(1, 15, 20), note: '补发');
    final store = await t.open(rows: [original]);
    await t.repeat('工资收入');
    final before = DateTime.now();
    await t.saveAndReturn(add: true);
    final after = DateTime.now();
    visible(['账单详情', '+¥500.00', '$yesterdayText 15:20', '补发']);
    await t.back();
    final added = store.book.rows.singleWhere((r) => r.id != original.id);
    expect(added.date.isBefore(before), isFalse);
    expect(added.date.isAfter(after), isFalse);
    expect(day(added.date), today);
    t.rows([added.id, original.id]);
    visible([
      '工资收入',
      '+¥500.00',
      '${clock(added.date)} · 职业收入 · 补发',
    ], within: body(added.id));
    visible(['共 2 笔 · 支出 ¥0.00 · 收入 +¥1,000.00']);
  });

  testWidgets('C127 再记时修改四项仅改变新副本', (t) async {
    final original = tx('早餐', 800, date: lastMonth, note: '甲');
    final store = await t.open(rows: [original]);
    await t.repeat('早餐');
    await t.labelTap('9');
    await t.chooseChild('晚餐');
    await t.labelTap('昨天');
    await t.changeNote('乙');
    await t.saveAndReturn(add: true);
    visible(['账单详情', '一日三餐 / 早餐', '¥8.00', '甲']);
    await t.back();
    final saved = store.book.rows;
    expect(saved, hasLength(2));
    expect(
      saved.singleWhere((r) => r.id == original.id).toJson(),
      original.toJson(),
    );
    final added = saved.singleWhere((r) => r.id != original.id);
    expect(day(added.date), when(1));
    expect(added.note, '乙');
    visible(['晚餐', '¥9.00'], within: body(added.id));
  });

  for (final (name, clear) in [
    ('C128 清零放弃再记回到唯一的买菜详情', true),
    ('C129 未保存再记按系统返回仍只有原早餐', false),
  ]) {
    testWidgets(name, (t) async {
      final id = clear ? '买菜' : '早餐';
      final store = await t.open(rows: [tx(id, clear ? 2200 : 800)]);
      final original = store.book.toJson();
      await t.repeat(id);
      if (clear) {
        await t.steps(['清零', '返回']);
      } else {
        await t.labelTap('9');
        expect(t.digits, '9');
        await t.back();
      }
      visible([
        '账单详情',
        clear ? '生活开支 / 买菜' : '一日三餐 / 早餐',
        clear ? '¥22.00' : '¥8.00',
      ]);
      await t.back();
      t.rows([id]);
      expect(store.book.toJson(), original);
    });
  }

  testWidgets('C130 历史范围再记今天新账不改变昨日筛选', (t) async {
    final store = await t.open(rows: [tx('早餐', 800, date: when(1))]);
    await t.choose(when(1));
    await t.labelTap('确认范围');
    await t.repeat('早餐');
    await t.saveAndReturn(add: true);
    await t.back();
    await t.selectedPeriod('自定义日期');
    expectBillPeriod(yesterdayText, 1);
    expectBillSummary(breakfastOnly);
    t.rows(['早餐']);
    await chooseBillPeriod(t, '全部日期');
    final added = store.book.rows.singleWhere((r) => r.id != '早餐');
    t.rows([added.id, '早餐']);
    t.dayTotals(added.id, today, ['¥8.00']);
    t.dayTotals('早餐', when(1), ['¥8.00']);
  });
}

void deletions() {
  testWidgets('C132 从同额早餐中左滑甲核实居中删除确认信息', (t) async {
    final store = await t.open(
      rows: [
        tx('早餐', 800, id: '甲', note: '甲', date: when(1, 8, 35)),
        tx('早餐', 800, id: '乙', note: '乙'),
      ],
    );
    await t.quick('甲', delete: true);
    visible([
      '删除这笔支出？',
      '早餐',
      '¥8.00',
      '$yesterdayText  08:35',
      '甲',
      '删除后无法撤销。',
      '取消',
      '确认删除',
    ], within: dialog);
    expect(inside(dialog, find.text('乙')), findsNothing);
    expect(inside(dialog, find.byTooltip('关闭')).hitTestable(), findsOneWidget);
    expect(
      t.widget<CatIcon>(inside(dialog, find.byType(CatIcon))).code,
      store.book.cat(store.book.rows.first.categoryId).icon,
    );
    final panel = find.ancestor(
      of: find.text('删除这笔支出？'),
      matching: find.byType(Panel),
    );
    expect(t.getCenter(panel).dx, closeTo(normal.width / 2, 1));
    expect(t.getCenter(panel).dy, closeTo(normal.height / 2, 1));
  });

  testWidgets('C133 详情删除无备注工资没有多余备注行', (t) async {
    await t.open(rows: [three.last]);
    await t.detail('工资收入');
    await t.labelTap('删除账单');
    visible([
      '删除这笔收入？',
      '工资收入',
      '+¥500.00',
      '$todayText  16:45',
    ], within: dialog);
    final summary = find
        .ancestor(
          of: inside(dialog, find.byType(CatIcon)),
          matching: find.byType(Panel),
        )
        .first;
    expect(
      t.widgetList<Text>(inside(summary, find.byType(Text))).map((w) => w.data),
      ['工资收入', '+¥500.00', '$todayText  16:45'],
    );
  });

  testWidgets('C134 窄屏删除长文和大额时可核对金额日期及两项操作', (t) async {
    await t.open(
      rows: [tx('工资收入', 99999999999, note: longNote)],
      size: narrow,
      rename: {'工资收入': longName},
    );
    await t.detail('工资收入');
    await t.scrollUntilVisible(
      find.text('删除账单'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.labelTap('删除账单');
    for (final text in [longName, longNote]) {
      t.ellipsis(inside(dialog, find.text(text)), 2);
    }
    t.completeAmount(inside(dialog, find.text('+¥999,999,999.99')));
    for (final text in ['$todayText  08:35', '取消', '确认删除']) {
      expect(inside(dialog, find.text(text)).hitTestable(), findsOneWidget);
    }
  });

  testWidgets('C136 取消行删除仍保留金额排序与支出条件', (t) async {
    await t.open();
    await showBillFilters(t);
    await t.steps(['支出', byTime]);
    await t.quick('买菜', delete: true);
    await t.labelTap('取消');
    t.actions();
    selected('支出');
    visible([byAmount, expenseTwo]);
    t.rows(['买菜', '早餐']);
    expect(inRow('买菜', '¥22.00'), findsOneWidget);
    expect(inRow('早餐', '¥8.00'), findsOneWidget);
  });

  testWidgets('C137 关闭确认后仍能从同一收入详情发起删除', (t) async {
    await t.open();
    await t.detail('工资收入');
    await t.labelTap('删除账单');
    await t.click(find.byTooltip('关闭'));
    expect(dialog, findsNothing);
    visible(['账单详情', '职业收入 / 工资收入', '+¥500.00']);
    await t.labelTap('删除账单');
    visible(['删除这笔收入？', '确认删除'], within: dialog);
  });

  testWidgets('C138 轻点确认框外遮罩取消列表删除', (t) async {
    final store = await t.open();
    await t.quick('早餐', delete: true);
    expect(dialog, findsOneWidget);
    await t.tapAt(const Offset(4, 8));
    await t.pumpAndSettle();
    t.actions();
    t.rows(['工资收入', '早餐', '买菜']);
    visible([allThree]);
    expect(store.book.rows, hasLength(3));
  });

  testWidgets('C139 确认框系统返回只关闭确认保留原早餐详情', (t) async {
    await t.open();
    await t.detail('早餐');
    await t.labelTap('删除账单');
    expect(dialog, findsOneWidget);
    await t.back();
    expect(dialog, findsNothing);
    visible(['账单详情', '一日三餐 / 早餐', '¥8.00']);
    await t.back();
    visible([allThree]);
    expect(inRow('早餐', '¥8.00'), findsOneWidget);
  });

  testWidgets('C141 左滑乙确认只删同额乙并更新日合计', (t) async {
    final store = await t.open(
      rows: [
        for (final s in ['甲', '乙']) tx('早餐', 800, id: s, note: s),
      ],
    );
    await t.quick('乙', delete: true);
    visible(['乙'], within: dialog);
    await t.labelTap('确认删除');
    t.rows(['甲']);
    t.dayTotals('甲', today, ['¥8.00']);
    visible(['账单明细', '08:35 · 一日三餐 · 甲', breakfastOnly]);
    expect(store.book.rows.single.note, '甲');
  });

  testWidgets('C142 详情删除工资回到明细日合计与总计移除收入', (t) async {
    await t.open();
    await t.detail('工资收入');
    await t.steps(['删除账单', '确认删除']);
    visible(['账单明细', expenseTwo]);
    absent(['工资收入', '+¥500.00']);
    t.rows(['早餐', '买菜']);
    t.dayTotals('早餐', today, ['¥30.00']);
  });

  testWidgets('C143 删除唯一命中项保留搜索重置后显示其他两笔', (t) async {
    await t.open();
    await t.query('NightSnack');
    await t.detail('早餐');
    await t.steps(['删除账单', '确认删除']);
    expect(t.keyword, 'NightSnack');
    visible([none, reset]);
    await t.labelTap(reset);
    t.rows(['工资收入', '买菜']);
  });

  testWidgets('C144 无筛选删空账本清除日期组和日合计并显示首笔引导', (t) async {
    final store = await t.open(rows: [three.first]);
    await t.quick('早餐', delete: true);
    await t.labelTap('确认删除');
    absent([heading(today), '¥8.00', none]);
    visible(['共 0 笔 · 支出 ¥0.00', empty, '记录第一笔']);
    expect(store.book.rows, isEmpty);
  });

  testWidgets('C145 带支出筛选删空后先无匹配再恢复空账本', (t) async {
    await t.open(rows: [three.first]);
    await t.labelTap('支出');
    await t.detail('早餐');
    await t.steps(['删除账单', '确认删除']);
    selected('支出');
    visible([none, reset]);
    absent([empty]);
    await t.labelTap(reset);
    visible([empty, '记录第一笔']);
    absent([none]);
  });

  for (final (name, copy) in [
    ('C146 已记队列删除编辑的原账后详情提示已删除', false),
    ('C147 已记队列只删新副本昨天原账不变', true),
  ]) {
    testWidgets(name, (t) async {
      final original = tx('早餐', 800, date: when(copy ? 1 : 0, 8, 35));
      final store = await t.open(rows: [original]);
      if (copy) {
        await t.repeat('早餐');
      } else {
        await t.editDetail('早餐');
        await t.labelTap('9');
      }
      await t.save(add: copy);
      final price = copy ? '¥8.00' : '¥9.00';
      visible(['已记 1 笔', '早餐', price], within: receipt);
      await t.click(inside(receipt, find.byTooltip('更多操作，早餐')));
      visible(['账单操作', '一日三餐 / 早餐  $price']);
      await t.labelTap('删除这笔账单');
      visible(['早餐', price, '离开记账页前，可以撤销最近一次删除。'], within: dialog);
      expect(inside(dialog, find.textContaining(todayText)), findsOneWidget);
      expect(store.book.rows, hasLength(copy ? 2 : 1));
      await t.labelTap('确认删除');
      expect(receipt, findsNothing);
      await t.pump(const Duration(seconds: 2));
      await t.labelTap('返回');
      if (copy) {
        visible(['账单详情', '一日三餐 / 早餐', '$yesterdayText 08:35', '¥8.00']);
        expect(store.book.rows.single.toJson(), original.toJson());
      } else {
        visible(['这笔账单已删除']);
        absent(['编辑这笔', '再记一笔', '删除账单']);
        expect(store.book.rows, isEmpty);
      }
      await t.click(find.byType(RoundBack));
      t.rows(copy ? ['早餐'] : []);
      visible(['账单明细', if (copy) heading(when(1)) else empty]);
    });
  }
}

// 用同名目录挡住临时文件的创建，模拟无法写入。原文件始终可读。
extension DiskFixture on WidgetTester {
  Future<LedgerStore> diskBook(List<Tx> data) async {
    final temp = Directory.systemTemp.createTempSync('bills-uat-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final result = await runAsync(() async {
      final store = await LedgerStore.open(temp);
      await store.replace(
        store.book.copyWith(rows: data),
        expected: store.book,
      );
      return store;
    });
    return open(disk: result!);
  }

  Future<void> diskSettled(Finder signal) async {
    // 真文件 IO 在实际事件循环完成，每次返回测试时钟派发新的 UI 帧。
    for (var i = 0; i < 100 && signal.evaluate().isEmpty; i++) {
      await runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await pump();
    }
    expect(signal, findsOneWidget);
    await pumpAndSettle();
  }

  Future<void> checkReopened(LedgerStore store) async {
    final reopened = await runAsync(() => LedgerStore.open(store.directory!));
    expect(reopened!.book.toJson(), store.book.toJson());
  }
}

void persistence() {
  for (final (name, edit, detail) in [
    ('C120 临时账本编辑写失败后保留草稿并可重试', true, true),
    ('C148 临时账本行删除失败仍保留原流水与合计', false, false),
    ('C149 临时账本详情删除失败可在原详情重试', false, true),
  ]) {
    testWidgets(name, (t) async {
      final store = await t.diskBook(edit ? [three.first] : three);
      final original = store.book.toJson();
      final blocker = Directory('${store.directory!.path}/ledger.json.new')
        ..createSync();
      if (edit) {
        await t.editDetail('早餐');
        await t.steps(['9', '保存']);
      } else {
        if (detail) {
          await t.detail('买菜');
          await t.labelTap('删除账单');
        } else {
          await t.quick('买菜', delete: true);
        }
        await t.labelTap('确认删除');
      }
      await t.diskSettled(find.text(writeError));
      expect(store.book.toJson(), original);
      await t.checkReopened(store);
      if (edit) {
        expect(t.digits, '9');
        visible(['保存', '取消']);
        expect(find.textContaining('已保存'), findsNothing);
      } else if (detail) {
        visible(['账单详情', '生活开支 / 买菜', '¥22.00']);
      } else {
        t.rows(['工资收入', '早餐', '买菜']);
        visible([allThree, '账单明细', '买菜']);
      }
      await t.pump(const Duration(seconds: 2));
      blocker.deleteSync();
      if (edit) {
        await t.labelTap('保存');
        await t.diskSettled(find.text('已保存「早餐 ¥9.00」'));
        expect(store.book.rows.single.cents, 900);
        await t.pump(const Duration(seconds: 2));
        await t.labelTap('返回');
        visible(['账单详情', '¥9.00']);
        await t.back();
        t.rows(['早餐']);
      } else if (detail) {
        await t.steps(['删除账单', '确认删除']);
        await t.diskSettled(find.text('账单明细'));
        t.rows(['工资收入', '早餐']);
        visible(['共 2 笔 · 支出 ¥8.00 · 收入 +¥500.00']);
      }
      await t.checkReopened(store);
    });
  }

  testWidgets('C131 再记等待实际磁盘写入时连点保存仅新增一次', (t) async {
    final store = await t.diskBook([three.first]);
    await t.repeat('早餐');
    final pos = t.getCenter(find.text('保存'));
    await t.tapAt(pos);
    await t.pump();
    expect(t.widget<TextField>(amount).enabled, isFalse);
    expect(store.book.rows, hasLength(1));
    await t.tapAt(pos);
    await t.tapAt(pos);
    await t.diskSettled(find.text('已记 1 笔'));
    expect(store.book.rows, hasLength(2));
    expect(
      store.book.rows.every(
        (r) => r.cents == 800 && r.categoryId == three.first.categoryId,
      ),
      isTrue,
    );
    await t.checkReopened(store);
    await t.pump(const Duration(seconds: 2));
  });
}

String get monthRange =>
    '${isoDay(DateTime(today.year, today.month))} 至 $todayText';
void expectMonthCount(int count) =>
    expectBillPeriod(today.day == 1 ? todayText : monthRange, count);

extension DrillActions on WidgetTester {
  Future<Offset> fromOverviewBottom() async {
    await open(
      overview: true,
      rows: [
        for (int i = 0; i < 12; i++)
          tx('早餐', 800, id: '早餐$i', date: when(0, 8, i)),
        tx('买菜', 2200, date: when(1)),
      ],
    );
    await scrollUntilVisible(
      find.text('查看全部明细 ›'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await pumpAndSettle();
    final pos = getTopLeft(find.text('查看全部明细 ›').hitTestable());
    await labelTap('查看全部明细 ›');
    return pos;
  }

  Future<void> fromBreakfast({required List<Tx> data}) async {
    await open(overview: true, rows: data);
    await steps(['统计', '本月', '二级分类统计', '早餐']);
    onlyCategory('早餐');
    rows(['早餐']);
    expectMonthCount(1);
  }

  Future<void> januaryBar() async {
    final year = today.year;
    await open(
      overview: true,
      size: const Size(390, 610),
      rows: [
        tx('工资收入', 50000, date: DateTime(year, 1, 5)),
        tx('早餐', 800, date: DateTime(year, 1, 8)),
        tx('奖金收入', 20000, date: DateTime(year, 2, 12)),
        tx('买菜', 2200, date: DateTime(year, 2, 18)),
      ],
    );
    await steps(['统计', '自定义', '1月', '2月', '确认范围', '收支结余', '1月']);
    visible(['$year年1月', '月度收入', '+¥500.00']);
  }

  Future<void> addBreakfast(String digit) async {
    await labelTap('记一笔');
    await chooseChild('早餐');
    await labelTap(digit);
    await saveAndReturn(add: true);
  }
}

void navigation() {
  testWidgets('C152 本月零笔可从概览重置查看上月并原路返回', (t) async {
    await t.open(overview: true, rows: [tx('早餐', 800, date: lastMonth)]);
    await t.labelTap('0 笔 ›');
    expectMonthCount(0);
    visible([none]);
    await t.labelTap(reset);
    expectBillPeriod('全部日期', 1);
    visible([heading(lastMonth), breakfastOnly]);
    t.rows(['早餐']);
    await t.click(find.byType(RoundBack));
    selected('概览');
    visible(['0 笔 ›']);
  });

  testWidgets('C153 从概览查看全部明细可滚到第十三笔昨天流水', (t) async {
    await t.fromOverviewBottom();
    visible(['共 13 笔 · 支出 ¥118.00']);
    expect(find.byType(RoundBack).hitTestable(), findsOneWidget);
    expectBillPeriod('全部日期', 13);
    await t.selectedPeriod('全部日期');
    await t.scrollUntilVisible(
      find.text('买菜'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(inRow('买菜', '买菜').hitTestable(), findsOneWidget);
    t.dayTotals('买菜', when(1), ['¥22.00']);
  });

  testWidgets('C154 概览生活开支组合含本月买菜和超市购物', (t) async {
    await t.open(
      overview: true,
      rows: [
        tx('买菜', 2200),
        tx('超市购物', 3000),
        tx('早餐', 800),
        tx('买菜', 500, date: lastMonth, id: '上月'),
      ],
    );
    await t.labelTap('生活开支');
    await showBillFilters(t);
    await t.selectedPeriod('本月');
    selected('支出');
    t.onlyCategory('生活＋购物');
    selected('生活开支', false);
    expect(t.categories.where((p) => p.label == '生活＋购物'), hasLength(1));
    t.rows(['买菜', '超市购物'], ordered: false);
    expectMonthCount(2);
    expectBillSummary('共 2 笔 · 支出 ¥52.00');
  });

  testWidgets('C155 点同名普通大类从组合缩小至买菜', (t) async {
    await t.open(overview: true, rows: [tx('买菜', 2200), tx('超市购物', 3000)]);
    await t.labelTap('生活开支');
    t.rows(['买菜', '超市购物'], ordered: false);
    await showBillFilters(t);
    await t.drag(categoryStrip.hitTestable(), const Offset(-110, 0));
    await t.pumpAndSettle();
    await t.click(
      inside(
        categoryStrip,
        find.byWidgetPredicate(
          (w) => w is Pill && !w.active && w.label == '生活开支',
        ),
      ),
    );
    t.onlyCategory('生活开支');
    expect(t.categories.where((p) => p.label == '生活开支'), hasLength(1));
    expectMonthCount(1);
    t.rows(['买菜']);
  });

  for (final (name, legend, include, exclude) in [
    ('C156 金融家庭仅带入房租及房贷', '金融家庭', ['房租', '房贷'], ['买菜']),
    ('C157 医疗其他带入住院费和打车', '医疗其他', ['住院费', '打车'], ['早餐', '房租']),
    ('C158 单个图例只高亮一个普通大类', '一日三餐', ['早餐', '晚餐'], ['买菜']),
  ]) {
    testWidgets(name, (t) async {
      await t.open(
        overview: true,
        rows: [
          for (final id in [...include, ...exclude]) tx(id, 800),
        ],
      );
      await t.labelTap(legend);
      t.onlyCategory(legend);
      await showBillFilters(t);
      t.onlyCategory(legend);
      expect(t.categories.where((c) => c.label == legend), hasLength(1));
      t.rows(include, ordered: false);
      expectMonthCount(2);
    });
  }

  testWidgets('C159 点已选金融家庭只移除组合仍看本月支出', (t) async {
    await t.open(
      overview: true,
      rows: [tx('房租', 100000), tx('买菜', 2200), tx('工资收入', 50000)],
    );
    await t.labelTap('金融家庭');
    t.rows(['房租']);
    t.onlyCategory('金融家庭');
    await t.click(categoryTag);
    await showBillFilters(t);
    t.onlyCategory('全部分类');
    selected('支出');
    await t.selectedPeriod('本月');
    t.rows(['房租', '买菜'], ordered: false);
    absent(['工资收入', '金融家庭']);
  });

  testWidgets('C160 统计本月支出带入固定起止日和自定义日期', (t) async {
    await t.open(
      overview: true,
      rows: [
        tx('早餐', 800),
        tx('买菜', 2200, date: lastMonth),
      ],
    );
    await t.steps(['统计', '本月', '支出结构']);
    visible(['$monthRange · 1 笔']);
    await t.labelTap('期间总支出');
    selected('支出');
    await t.selectedPeriod('自定义日期');
    expectMonthCount(1);
    t.rows(['早餐']);
  });

  testWidgets('C162 统计大类明细包括排名第四的宵夜且排除零食', (t) async {
    final meals = ['早餐', '中餐', '晚餐', '宵夜'];
    await t.open(
      overview: true,
      rows: [
        for (final (index, id) in meals.indexed) tx(id, 1000 - index),
        tx('零食', 5000),
      ],
    );
    await t.steps(['统计', '本月', '一日三餐']);
    await t.click(find.text('看二级分析').last);
    await t.click(find.text('看大类全部明细'));
    t.onlyCategory('一日三餐');
    t.rows(meals, ordered: false);
    expectMonthCount(4);
    visible(['宵夜']);
  });

  testWidgets('C164 统计早餐重复选支出再切全部仍只查早餐', (t) async {
    await t.fromBreakfast(
      data: [tx('早餐', 800), tx('晚餐', 1800), tx('工资收入', 50000)],
    );
    for (final direction in ['支出', '全部']) {
      await t.labelTap(direction);
      selected(direction);
      t.onlyCategory('早餐');
      t.rows(['早餐']);
    }
  });

  testWidgets('C165 点早餐标签清除子类并保留原支出日期', (t) async {
    await t.fromBreakfast(data: [...three, tx('晚餐', 1200)]);
    await t.click(categoryTag);
    await showBillFilters(t);
    t.onlyCategory('全部分类');
    expect(inside(categoryStrip, find.text('早餐')), findsNothing);
    selected('支出');
    expectMonthCount(3);
    t.rows(['早餐', '晚餐', '买菜'], ordered: false);
  });

  testWidgets('C166 从早餐改查一日三餐去掉专属子类并保留大类', (t) async {
    await t.fromBreakfast(
      data: [tx('早餐', 800), tx('晚餐', 1500), tx('买菜', 2200)],
    );
    await showBillFilters(t);
    await t.labelTap('一日三餐');
    t.onlyCategory('一日三餐');
    expect(inside(categoryStrip, find.text('早餐')), findsNothing);
    t.rows(['早餐', '晚餐'], ordered: false);
  });

  testWidgets('C167 早餐子类切收入清除冲突分类但保留日期', (t) async {
    await t.fromBreakfast(
      data: [tx('早餐', 800), tx('工资收入', 50000), tx('奖金收入', 12000)],
    );
    await t.labelTap('收入');
    expect(categoryTag, findsNothing);
    await showBillFilters(t);
    t.onlyCategory('全部分类');
    absent(['早餐', '一日三餐']);
    expectMonthCount(2);
    t.rows(['工资收入', '奖金收入'], ordered: false);
  });

  testWidgets('C168 从工资来源再搜补发排除同备注奖金和其他工资', (t) async {
    await t.open(
      overview: true,
      rows: [
        tx('工资收入', 50000),
        tx('工资收入', 4000, id: '补发工资', note: '补发'),
        tx('奖金收入', 5000, note: '补发'),
      ],
    );
    await t.steps(['统计', '本月', '收入来源', '工资收入']);
    await t.query('补发');
    selected('收入');
    t.onlyCategory('工资收入');
    t.rows(['补发工资']);
    visible(['工资收入', '08:35 · 职业收入 · 补发', '+¥40.00'], within: body('补发工资'));
  });

  for (final (name, deficit) in [
    ('C170 净结余进入明细分列全部三笔收支', false),
    ('C171 收支缺口进入明细分别保留早餐和红包', true),
  ]) {
    testWidgets(name, (t) async {
      await t.open(
        overview: true,
        rows: deficit ? [tx('早餐', 800), tx('所收红包', 500)] : three,
      );
      await t.steps(['统计', '本月', '收支结余', deficit ? '收支缺口' : '净结余（收入减支出）']);
      selected('全部');
      expectMonthCount(deficit ? 2 : 3);
      expectBillSummary(deficit ? '共 2 笔 · 支出 ¥8.00 · 收入 +¥5.00' : allThree);
      t.rows(deficit ? ['早餐', '所收红包'] : ['工资收入', '早餐', '买菜'], ordered: false);
    });
  }

  testWidgets('C173 月度收入只带入选中柱的一月收入', (t) async {
    await t.januaryBar();
    await t.labelTap('月度收入');
    selected('收入');
    expectBillPeriod('${today.year}-01-01 至 ${today.year}-01-31', 1);
    expectBillSummary('共 1 笔 · 收入 +¥500.00');
    t.rows(['工资收入']);
  });

  testWidgets('C174 收支表选择昨天无流水的日期进入零笔明细', (t) async {
    final yesterday = when(1);
    await t.open(
      overview: true,
      rows: [
        ...three,
        tx('地铁', 300, date: when(2)),
      ],
    );
    await t.labelTap('统计');
    if (today.day == 1) {
      // 月初的昨天在上月，选择该月才能在按日收支表中点到昨天。
      await t.labelTap('自定义');
      if (yesterday.year != today.year) await t.click(find.byTooltip('上一年'));
      await t.steps(['${yesterday.month}月', '确认范围']);
    } else {
      await t.labelTap('本月');
    }
    await t.labelTap('收支结余');
    await t.click(find.byTooltip('查看收支表'));
    await t.labelTap('${yesterday.month}月${yesterday.day}日');
    expectBillPeriod(yesterdayText, 0);
    visible([none, reset]);
    selected('全部');
    t.rows([]);
  });

  testWidgets('C177 大额支出进入明细显示同日同子类的其他金额', (t) async {
    await t.open(
      overview: true,
      rows: [
        tx('房租', 100000, date: when(1, 14)),
        tx('房租', 2000, id: '小额', date: when(1, 10)),
        tx('电影', 4000, date: when(1, 15)),
        tx('房租', 5000, id: '今天房租'),
      ],
    );
    await t.steps(['统计', '历年', '消费洞察', '¥1,000.00']);
    t.onlyCategory('房租');
    expectBillPeriod(yesterdayText, 2);
    expectBillSummary('共 2 笔 · 支出 ¥1,020.00');
    t.rows(['房租', '小额']);
  });
}

void returns() {
  testWidgets('C181 明细改条件后左上返回保留自定义月份、一月选中柱及滚动位置', (t) async {
    await t.januaryBar();
    final link = find.text('查看明细');
    await t.ensureVisible(link);
    await t.pumpAndSettle();
    final pos = t.getTopLeft(link.hitTestable());
    await t.labelTap('查看明细');
    await chooseBillPeriod(t, '今天');
    await showBillFilters(t);
    await t.labelTap(byTime);
    visible([byAmount]);
    await t.selectedPeriod('今天');
    await t.click(find.byType(RoundBack));
    expect(t.getTopLeft(link.hitTestable()), pos);
    final year = today.year;
    visible(['$year年1月', '+¥500.00', '月度收入']);
    final jan = find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          w.properties.label?.startsWith('$year年1月，支出') == true &&
          w.properties.selected == true,
    );
    expect(jan, findsOneWidget);
    await t.drag(find.byType(ListView), const Offset(0, 450));
    await t.pumpAndSettle();
    final last = isoDay(DateTime(year, 3, 0));
    visible(['统计分析', '$year-01-01 至 $last · 4 笔', '净结余（收入减支出）']);
  });

  testWidgets('C182 底栏返回保留概览底部滚动位置', (t) async {
    final pos = await t.fromOverviewBottom();
    await t.steps(['收入', '概览']);
    selected('概览');
    expect(t.getTopLeft(find.text('查看全部明细 ›').hitTestable()), pos);
  });

  testWidgets('C183 系统逐级退出详情和本月明细回到概览', (t) async {
    await t.open(overview: true, rows: [three.first]);
    await t.labelTap('1 笔 ›');
    await t.detail('早餐');
    await t.back();
    visible(['账单明细']);
    expectMonthCount(1);
    await t.selectedPeriod('本月');
    await t.back();
    selected('概览');
    visible(['1 笔 ›']);
    absent(['账单明细']);
  });

  testWidgets('C184 普通明细展开筛选后系统返回概览', (t) async {
    await t.open();
    await showBillFilters(t);
    expect(t.testTextInput.isVisible, isFalse);
    await t.back();
    selected('概览');
    visible(['3 笔 ›']);
    absent(['账单明细']);
  });

  testWidgets('C185 重按明细底栏保留支出条件和金额排序', (t) async {
    await t.open();
    await showBillFilters(t);
    await t.steps(['支出', byTime, '明细']);
    selected('支出');
    selected('明细');
    visible(['账单明细', byAmount, expenseTwo]);
    t.rows(['买菜', '早餐']);
  });

  testWidgets('C186 从统计带入的收入明细点底栏明细改查全账', (t) async {
    await t.open(overview: true, rows: four);
    await t.steps(['统计', '本月', '收入来源', '期间总收入']);
    selected('明细');
    t.rows(['工资收入']);
    expect(find.byType(RoundBack), findsOneWidget);
    await t.labelTap('明细');
    expect(find.byType(RoundBack), findsNothing);
    expect(billSearch.hitTestable(), findsOneWidget);
    expect(t.keyword, isEmpty);
    expect(dateTag, findsNothing);
    expect(directionTag, findsNothing);
    expect(categoryTag, findsNothing);
    selected('全部');
    absent([byTime, byAmount, '全部分类', reset]);
    expect(find.byTooltip('筛选').hitTestable(), findsOneWidget);
    expect(find.byTooltip('收起'), findsNothing);
    expectBillPeriod('全部日期', 4);
    visible([heading(lastMonth), '共 4 笔 · 支出 ¥33.00 · 收入 +¥500.00']);
    t.rows(['工资收入', '早餐', '买菜', '地铁']);
    await showBillFilters(t);
    t.onlyCategory('全部分类');
    visible([byTime]);
  });

  testWidgets('C188 新记早餐后回统计带入的原筛选再返回统计核对增长', (t) async {
    final store = await t.open(overview: true);
    await t.steps(['统计', '本月']);
    expect(find.text('¥30.00'), findsWidgets);
    await t.labelTap('期间总支出');
    await showBillFilters(t);
    await t.labelTap('一日三餐');
    t.rows(['早餐']);
    await t.addBreakfast('8');
    t.onlyCategory('一日三餐');
    selected('支出');
    expectMonthCount(2);
    expectBillSummary('共 2 笔 · 支出 ¥16.00');
    expect(find.text('早餐'), findsNWidgets(2));
    expect(store.book.rows, hasLength(4));
    await t.click(find.byType(RoundBack));
    visible(['统计分析', '期间总支出', '$monthRange · 4 笔']);
    final card = find
        .ancestor(of: find.text('期间总支出'), matching: find.byType(Column))
        .first;
    expect(inside(card, find.text('¥38.00')), findsOneWidget);
  });

  testWidgets('C189 收入筛选新增支出仅在切全部后出现', (t) async {
    final store = await t.open();
    await t.labelTap('收入');
    await t.addBreakfast('6');
    selected('收入');
    t.rows(['工资收入']);
    await t.labelTap('全部');
    visible(['共 4 笔 · 支出 ¥36.00 · 收入 +¥500.00']);
    final added = store.book.rows.first;
    visible(['早餐', '¥6.00'], within: body(added.id));
  });

  testWidgets('C190 从设置切账本再查不带入原账本筛选', (t) async {
    final store = LedgerStore.memory();
    await store.create('甲');
    await store.save(three.first);
    final a = store.book.id;
    await store.create('乙');
    await store.save(tx('工资收入', 50000, date: lastMonth));
    await store.select(a);
    await t.open(disk: store);
    await showBillFilters(t);
    await t.labelTap('一日三餐');
    await chooseBillPeriod(t, '今天');
    await t.query('早餐');
    t.rows(['早餐']);
    await hideBillFilters(t);
    await t.steps(['设置', '当前账本 · 点击切换或新建 ›', '乙', '明细']);
    t.rows(['工资收入']);
    await showBillFilters(t);
    t.onlyCategory('全部分类');
    await t.selectedPeriod('全部日期');
    expect(t.keyword, isEmpty);
    await t.detail('工资收入');
    visible(['所属账本', '乙']);
  });

  testWidgets('C191 从概览左滑改金额同步月支出日合计及预算', (t) async {
    final store = await t.open(overview: true, rows: [tx('早餐', 800)]);
    await store.setBudget(10000);
    await t.pumpAndSettle();
    await t.quick('早餐');
    await t.steps(['1', '2']);
    await t.saveAndReturn();
    selected('概览');
    visible(['1 笔 ›', '剩余 ¥88.00']);
    final summary = find
        .ancestor(
          of: find.textContaining('月累计支出'),
          matching: find.byType(Column),
        )
        .first;
    expect(inside(summary, find.text('¥12.00')), findsOneWidget);
    t.dayTotals('早餐', today, ['¥12.00']);
    expect(store.book.rows.single.cents, 1200);
  });

  testWidgets('C192 从概览删除今日唯一流水保留昨天买菜', (t) async {
    await t.open(
      overview: true,
      rows: [
        tx('早餐', 800),
        tx('买菜', 2200, date: when(1)),
      ],
    );
    await t.quick('早餐', delete: true);
    visible(['早餐', '¥8.00'], within: dialog);
    await t.labelTap('确认删除');
    selected('概览');
    absent([heading(today), '早餐']);
    visible([heading(when(1)), '买菜']);
    await t.labelTap('明细');
    t.rows(['买菜']);
    visible(['共 1 笔 · 支出 ¥22.00']);
  });
}

void interruptions() {
  // 注入 Android 常见的前后台生命周期序列，不会实际锁屏、杀进程或调整系统钟。
  Future<void> background(WidgetTester t) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
      expect(t.binding.lifecycleState, state);
    }
    await t.pumpAndSettle();
  }

  testWidgets('模拟暂停后恢复仍需确认删除且取消后买菜保留', (t) async {
    final store = await t.open();
    await t.detail('买菜');
    await t.labelTap('删除账单');
    await background(t);
    visible(['删除这笔支出？', '买菜', '¥22.00', '取消'], within: dialog);
    await t.labelTap('取消');
    visible(['账单详情', '生活开支 / 买菜', '¥22.00']);
    expect(store.book.rows, hasLength(3));
  });

  testWidgets('C195 模拟后台恢复保留编辑草稿系统返回不写入', (t) async {
    final store = await t.open(rows: [tx('早餐', 800)]);
    await t.editDetail('早餐');
    await t.labelTap('9');
    expect(t.digits, '9');
    await background(t);
    expect(t.digits, '9');
    visible(['取消', '保存']);
    await t.back();
    visible(['账单详情', '一日三餐 / 早餐', '¥8.00']);
    expect(store.book.rows.single.cents, 800);
  });

  testWidgets('C196 搜索长列表从详情返回保留中段位置和相邻备注', (t) async {
    await t.open(
      rows: [
        for (int i = 0; i < 41; i++)
          tx('早餐', 800, id: '流水$i', date: when(0, 8, i), note: '早餐店编号$i'),
        tx('买菜', 2200),
      ],
    );
    await t.query('早餐');
    expectBillPeriod('全部日期', 41);
    final middle = body('流水20');
    final scroll = find.byType(Scrollable).first;
    await t.scrollUntilVisible(middle, 285, scrollable: scroll);
    await Scrollable.ensureVisible(t.element(middle), alignment: 0.5);
    await t.pumpAndSettle();
    List<Offset> offsets() => [
      for (final i in [21, 20, 19])
        t.getTopLeft(inRow('流水$i', '08:$i · 一日三餐 · 早餐店编号$i').hitTestable()),
    ];
    final positions = offsets();
    await t.detail('流水20');
    visible(['一日三餐 / 早餐', '早餐店编号20', '$todayText 08:20']);
    await t.back();
    expect(offsets(), positions);
    await t.scrollUntilVisible(billSearch, -260, scrollable: scroll);
    await t.pumpAndSettle();
    expect(t.keyword, '早餐');
    expectBillPeriod('全部日期', 41);
    expectBillSummary('共 41 笔 · 支出 ¥328.00');
  });

  testWidgets('C198 统计收入明细切设置再返回直接回到概览', (t) async {
    await t.open(overview: true);
    await t.steps(['统计', '收入来源', '期间总收入']);
    selected('收入');
    t.rows(['工资收入']);
    await t.labelTap('设置');
    visible(['账本与设置']);
    await t.back();
    selected('概览');
    visible(['3 笔 ›']);
    absent(['账单明细', '统计分析', '账本与设置']);
  });

  testWidgets('C199 筛掉再恢复已展开行时操作仍只指向早餐', (t) async {
    await t.open();
    await t.swipe('早餐');
    await t.labelTap('收入');
    t.rows(['工资收入']);
    t.actions();
    await t.labelTap('全部');
    t.rows(['工资收入', '早餐', '买菜']);
    t.actions('早餐');
    expect(inside(row('工资收入'), find.text('删除')), findsNothing);
    await t.labelTap('删除');
    visible(['删除这笔支出？', '早餐', '¥8.00', 'NightSnack'], within: dialog);
    await t.labelTap('取消');
  });

  testWidgets('未确认删除时卸载界面再重开临时账本仍有原早餐', (t) async {
    final store = await t.diskBook([tx('早餐', 800)]);
    await t.quick('早餐', delete: true);
    visible(['确认删除', '早餐', '¥8.00'], within: dialog);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
    final reopened = await t.runAsync(() => LedgerStore.open(store.directory!));
    expect(reopened!.book.rows.single.cents, 800);
    await t.open(disk: reopened);
    t.rows(['早餐']);
    visible([breakfastOnly]);
    expect(dialog, findsNothing);
  });
}

void gestures() {
  testWidgets('C86 买菜行长滑至边缘只展开操作不删账', (t) async {
    final store = await t.open();
    await t.swipe('买菜');
    t.rows(['工资收入', '早餐', '买菜']);
    expect(store.book.rows, hasLength(3));
    visible([allThree]);
  });

  for (final (name, right) in [
    ('C87 右滑已展开正文收回操作', true),
    ('C88 轻点已展开正文只收回操作', false),
  ]) {
    testWidgets(name, (t) async {
      await t.open();
      await t.swipe('买菜');
      if (right) {
        await t.drag(body('买菜'), const Offset(145, 0));
      } else {
        await t.tap(body('买菜'));
      }
      await t.pumpAndSettle();
      t.actions();
      visible(['账单明细', '买菜', allThree]);
    });
  }

  testWidgets('C89 两次长按同一行依次展开和收回', (t) async {
    await t.open();
    for (final id in ['早餐', null]) {
      await t.longPress(body('早餐'));
      await t.pumpAndSettle();
      t.actions(id);
    }
  });

  testWidgets('C90 左滑第二行自动收回第一行操作', (t) async {
    await t.open();
    await t.swipe('早餐');
    await t.swipe('买菜');
    expect(inside(row('早餐'), find.text('删除')), findsNothing);
  });

  testWidgets('C91 缓慢短横拖和纵向滚动不触发行操作', (t) async {
    final store = await t.open(size: const Size(320, 390));
    final initial = store.book.toJson();
    final first = body('工资收入');
    await Scrollable.ensureVisible(t.element(first), alignment: .8);
    await t.pumpAndSettle();
    final y = t.getTopLeft(first.hitTestable()).dy;
    await t.timedDrag(
      first,
      const Offset(-26, 0),
      const Duration(milliseconds: 390),
    );
    await t.pumpAndSettle();
    t.actions();
    await t.drag(first, const Offset(0, -96));
    await t.pumpAndSettle();
    expect(t.getTopLeft(first).dy, lessThan(y));
    t.actions();
    expect(store.book.toJson(), initial);
  });

  testWidgets('C92 排序移动后删除确认仍对应展开的早餐', (t) async {
    final store = await t.open();
    final initial = store.book.toJson();
    await showBillFilters(t);
    await t.swipe('早餐');
    t.rows(['工资收入', '早餐', '买菜']);
    await t.labelTap(byTime);
    t.rows(['工资收入', '买菜', '早餐']);
    t.actions('早餐');
    await t.labelTap('删除');
    visible(['早餐', '¥8.00', 'NightSnack'], within: dialog);
    await t.labelTap('取消');
    expect(store.book.toJson(), initial);
    expect(inRow('买菜', '¥22.00'), findsOneWidget);
  });

  testWidgets('C93 已展开早餐时轻点买菜进入买菜详情', (t) async {
    await t.open();
    await t.swipe('早餐');
    await t.labelTap('买菜');
    visible(['账单详情', '生活开支 / 买菜', '¥22.00']);
    expect(dialog, findsNothing);
    expect(find.byType(EntryPage), findsNothing);
  });
}
