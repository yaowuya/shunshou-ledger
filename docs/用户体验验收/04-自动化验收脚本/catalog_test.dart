// Flutter Widget 验收。键盘、系统返回和生命周期由测试绑定模拟。
// 持久化场景在独立临时目录重开 LedgerStore，并重新挂载 LedgerApp。
import 'dart:io';

import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';

import 'navigation.dart' as platform;

import 'package:shunshou_ledger/presentation/categories/categories_page.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/presentation/shared/ui.dart';

const meals = ['早餐', '中餐', '晚餐', '宵夜'];
const salaries = ['工资收入', '奖金收入', '加班收入', '理财收入', '利息收入', '兼职收入'];
const firstThree = ['一日三餐', '生活开支', '行车交通'];
const incomes = ['职业收入', '人情收礼', '其他收入'];
const emptyResults = '没有找到相关分类，可以换个关键词或新增分类';
const emptyEntry = '请先在分类管理中添加二级分类';
const sortHint = '长按卡片或子类标签拖动排序，点击可编辑图标';
const ioError = '操作失败，请检查文件和可用空间后重试';
const duplicate = '该分类名称已存在';
const noName = '请输入分类名称';
const smallPhone = Size(320, 568);
const garden = Category(
  id: 'garden',
  name: '园艺',
  income: false,
  icon: 'group0.0',
);
const seedling = Category(
  id: 'flower',
  name: '花苗',
  parentId: 'garden',
  income: false,
  icon: 'group0.1',
);

// 只固定传入三餐预选的本地时刻。分类查找和记账页的回退选项仍由应用决定。
class _NoonBook extends Book {
  _NoonBook(Book source)
    : super(
        id: source.id,
        name: source.name,
        created: source.created,
        categories: source.categories,
        rows: source.rows,
        budget: source.budget,
        catalogSource: source.catalogSource,
      );

  @override
  Category? mealAt(DateTime localTime) => super.mealAt(
    DateTime(localTime.year, localTime.month, localTime.day, 12),
  );
}

List<String> names(Iterable<Category> items) =>
    items.map((c) => c.name).toList();
List<Category> onlyGroups(bool income, List<String> ids) => [
  for (final c in Catalog.defaults)
    if (c.income != income || ids.contains(c.parentId ?? c.id)) c,
];
Tx bill(
  String name, {
  int cents = 800,
  String note = '',
  String id = 'a',
  bool old = false,
}) {
  final c = Catalog.defaults.singleWhere((c) => !c.primary && c.name == name);
  final now = DateTime.now();
  return Tx(
    id: id,
    categoryId: c.id,
    income: c.income,
    cents: cents,
    date: DateTime(now.year - (old ? 1 : 0), now.month, now.day, 8, 15),
    note: note,
  );
}

Finder inside(Finder root, Finder child) =>
    find.descendant(of: root, matching: child);
Finder within(Finder root, String text) => inside(root, find.text(text));
Finder get list => find.byType(ListView).last;
Finder get grid => find.byType(GridView);
Finder get sheetView => find.byType(BottomSheet);
Finder get field => inside(sheetView, find.byType(TextField));
Finder get search => inside(find.byType(SearchBox), find.byType(TextField));
Finder get parentMenu => find.byType(DropdownButton<String>);
Finder get preview => find.byType(Strip);
Finder get clearSearch => find.byTooltip('清空搜索');
Finder card(String name) =>
    find.ancestor(of: within(list, name), matching: find.byType(Panel));
Finder tool(String name, String tip) => inside(card(name), find.byTooltip(tip));
Finder iconTile(String name) => inside(grid, find.byTooltip(name));
Finder get dragFeedback => find.byWidgetPredicate(
  (w) => w is Pill && w.active && w.accent && w.onTap == null,
);
Finder get faded => find.byWidgetPredicate(
  (w) => w is Opacity && w.opacity < 1 && w.opacity > 0,
);
Finder get dropBorder => find.byWidgetPredicate((w) {
  if (w is! DecoratedBox || w.decoration is! BoxDecoration) return false;
  final border = (w.decoration as BoxDecoration).border;
  return border != null && border.top.color == blue && border.top.width > 0;
});

void present(String text) => expect(find.text(text), findsOneWidget);
void absent(String text) => expect(find.text(text), findsNothing);
void summary(int groups, int children) =>
    present('$groups 个大类 · $children 个子类');
void matches(int count) => present('共找到 $count 个大类，清空搜索可排序');
void noDrag() {
  expect(dragFeedback, findsNothing);
  expect(inside(list, faded), findsNothing);
  expect(inside(list, dropBorder), findsNothing);
  expect(sheetView, findsNothing);
}

extension CatalogActions on WidgetTester {
  List<String> texts(Finder region) =>
      widgetList<Text>(inside(region, find.byType(Text)))
          .map((w) => w.data!)
          .toList();
  List<String> icons(Finder region) =>
      widgetList<CatIcon>(inside(region, find.byType(CatIcon)))
          .map((w) => w.code)
          .toList();
  String value(Finder input) => widget<TextField>(input).controller!.text;
  String? get parent => widget<DropdownButton<String>>(parentMenu).value;
  void checkCard(String name, String usage, List<String> children) {
    expect(texts(card(name)), [name, usage, ...children]);
  }

  void checkOrder(List<String> labels) {
    final tops = [
      for (final label in labels) getTopLeft(within(list, label)).dy,
    ];
    for (var i = 1; i < tops.length; i++) {
      expect(tops[i], greaterThan(tops[i - 1]), reason: labels.join('、'));
    }
  }

  void restored({bool income = false, bool spaces = false}) {
    expect(value(search), spaces ? '   ' : '');
    expect(clearSearch, spaces ? findsOneWidget : findsNothing);
    expect(widget<Segments>(find.byType(Segments)).selected, income ? 1 : 0);
    expect(widget<ListView>(list).semanticChildCount, income ? 3 : 16);
    summary(income ? 3 : 16, income ? 17 : 127);
    present(sortHint);
    expect(tool(income ? '职业收入' : '一日三餐', '下移大类'), findsOneWidget);
    expect(find.byIcon(Icons.drag_indicator_rounded), findsWidgets);
  }

  Future<void> show(Finder target, {Finder? area, double delta = 300}) async {
    if (target.evaluate().isEmpty) {
      await scrollUntilVisible(
        target,
        delta,
        scrollable: inside(area ?? list, find.byType(Scrollable)).first,
        maxScrolls: 28,
      );
    }
    if (target.hitTestable().evaluate().isEmpty) await ensureVisible(target);
    await pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget);
  }

  Future<void> hit(Finder target) async {
    if (target.hitTestable().evaluate().isEmpty) await show(target);
    expect(target.hitTestable(), findsOneWidget);
    await tap(target.hitTestable());
    await pumpAndSettle();
  }

  Future<void> click(String name) => hit(find.text(name));
  Future<void> back() => hit(find.byType(BackButton));
  Future<void> systemBack() async {
    await platform.systemBack();
    await pumpAndSettle();
  }

  Future<void> categories() async {
    await click('分类与图标管理');
    present('分类管理');
  }

  Future<void> typeIn(Finder input, String name) async {
    await enterText(input, name);
    await pumpAndSettle();
  }

  Future<void> query(String name) => typeIn(search, name);
  Future<void> typeName(String name) => typeIn(field, name);
  Future<void> save([String? name]) async {
    if (name != null) await typeName(name);
    await click('保存');
    expect(sheetView, findsNothing);
  }

  Future<void> rejected(String name, String message) async {
    await typeName(name);
    await click('保存');
    expect(within(sheetView, message), findsOneWidget);
    expect(value(field), name);
  }

  Future<void> addChild(String group) => hit(tool(group, '新增子类'));
  Future<void> moveTo(String group) async {
    await hit(parentMenu);
    await hit(within(list, group));
    expect(inside(parentMenu, find.text(group)), findsOneWidget);
  }

  Future<void> chooseIcon(String label) async {
    await show(iconTile(label), area: grid, delta: 115);
    await hit(iconTile(label));
  }

  void selectedIcon(String code) {
    expect(icons(field), [code]);
    final tiles = widgetList<Panel>(inside(grid, find.byType(Panel))).toList();
    final codes = icons(grid);
    expect(tiles, hasLength(codes.length));
    expect(codes.where((id) => id == code), hasLength(1));
    for (final (index, tile) in tiles.indexed) {
      final selected = codes[index] == code;
      expect(tile.border == blue, selected, reason: codes[index]);
      expect(tile.color == mist, selected, reason: codes[index]);
    }
  }

  Future<void> pickEntry(String name) async {
    await hit(within(grid, name));
    entrySelected(name);
  }

  void entrySelected(String name) {
    final selected = find
        .ancestor(of: within(grid, name), matching: find.byType(Panel))
        .first;
    expect(widget<Panel>(selected).border, blue);
    expect(find.text(name), findsNWidgets(2));
  }

  Future<void> deleteCategory(String name) async {
    await click(name);
    await click('删除分类');
    await click('确认删除');
    expect(sheetView, findsNothing);
  }

  Future<void> protect(String name, int count) async {
    await click(name);
    if (count == 0) {
      expect(find.text('删除分类').hitTestable(), findsOneWidget);
      expect(find.textContaining('无法删除'), findsNothing);
    } else {
      present('已有 $count 笔记录使用该分类，无法删除');
      absent('删除分类');
    }
    await click('取消');
  }

  Future<TestGesture> hold(String name, {bool blank = false}) async {
    final start = blank
        ? getTopLeft(card(name)) + const Offset(24, 8)
        : getCenter(within(list, name));
    final gesture = await startGesture(start);
    await pump(kLongPressTimeout + const Duration(milliseconds: 100));
    expect(within(dragFeedback, name), findsOneWidget);
    expect(within(inside(list, faded), name), findsOneWidget);
    return gesture;
  }

  Future<void> drop(
    String from,
    String to, {
    bool allowed = true,
    bool blank = false,
  }) async {
    final target = getCenter(within(list, to));
    final gesture = await hold(from, blank: blank);
    await gesture.moveTo(target);
    await pump();
    expect(within(dragFeedback, from), findsOneWidget);
    expect(within(inside(list, faded), from), findsOneWidget);
    expect(
      within(inside(list, dropBorder), to),
      allowed ? findsOneWidget : findsNothing,
    );
    await gesture.up();
    await pumpAndSettle();
    noDrag();
  }

  // 真实文件 I/O 由宿主异步执行。在假时钟下逐帧等待指定 UI 或数据变化。
  Future<void> waitFor(bool Function() ready) async {
    for (var i = 0; i < 100 && !ready(); i++) {
      await runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await pump(const Duration(milliseconds: 16));
    }
    expect(ready(), isTrue, reason: '等待临时账本写入结果超时');
    await pumpAndSettle();
  }

  Future<void> persisted() async => waitFor(() => sheetView.evaluate().isEmpty);
  Future<LedgerStore> restart(LedgerStore old) async {
    await pumpWidget(const SizedBox.shrink());
    final reopened = (await runAsync(() => LedgerStore.open(old.directory!)))!;
    await pumpWidget(LedgerApp(store: reopened));
    await pumpAndSettle();
    return reopened;
  }
}

Future<LedgerStore> open(
  WidgetTester t, {
  List<Category>? categories,
  List<Tx> rows = const [],
  Size size = const Size(390, 844),
  bool app = false,
  bool settings = false,
  bool disk = false,
  bool twoBooks = false,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  Future<void> seed(LedgerStore s) async {
    if (categories != null) await s.setCategories(categories);
    for (final row in rows) {
      await s.save(row);
    }
    if (twoBooks) {
      final first = s.book.id;
      await s.create('旅行');
      await s.select(first);
    }
  }

  final LedgerStore store;
  if (disk) {
    final dir = Directory.systemTemp.createTempSync('catalog-widget-');
    addTearDown(() => dir.deleteSync(recursive: true));
    store = (await t.runAsync(() async {
      final s = await LedgerStore.open(dir);
      await seed(s);
      return s;
    }))!;
  } else {
    store = LedgerStore.memory();
    await seed(store);
  }
  if (app || settings || twoBooks) {
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
    await t.click('设置');
    if (!settings) await t.categories();
  } else {
    await t.pumpWidget(MaterialApp(home: CategoriesPage(store: store)));
    await t.pumpAndSettle();
  }
  return store;
}

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  _browse();
  _create();
  _edit();
  _icons();
  _ordering();
  _reassign();
  _sync();
  _delete();
  _empty();
  _writes();
}

Future<void> _switchBook(WidgetTester t, String name) async {
  await t.click('当前账本 · 点击切换或新建 ›');
  await t.hit(within(sheetView, name));
  await t.persisted();
  present(name);
}

Future<void> _rejectEntry(WidgetTester t, LedgerStore s) async {
  await t.click('5');
  await t.click('保存');
  present('请选择二级分类');
  expect(s.book.rows, isEmpty);
  await t.pump(const Duration(seconds: 2));
}

Future<void> _dismiss(WidgetTester t, String way, Finder panel) async {
  switch (way) {
    case '关闭':
      await t.hit(inside(panel, find.byTooltip('关闭')));
    case '遮罩':
      await t.tapAt(const Offset(8, 12));
    case '下拉':
      await t.flingFrom(
        t.getTopLeft(panel) + const Offset(195, 15),
        const Offset(0, 430),
        1600,
      );
    case '返回':
      if (t.testTextInput.isVisible) {
        await t.testTextInput.receiveAction(TextInputAction.done);
        await t.pumpAndSettle();
      }
      await t.systemBack();
  }
  await t.pumpAndSettle();
}

void _browse() {
  testWidgets('E63 设置窄屏横滑仅预览前三个支出大类', (t) async {
    final s = await open(
      t,
      size: smallPhone,
      settings: true,
      categories: [
        ...Catalog.defaults,
        const Category(id: 'extra', name: '副业', income: true, icon: 'group0.0'),
      ],
    );
    expect(s.book.groups(true), hasLength(4));
    await t.show(preview);
    expect(t.texts(preview), [...firstThree, '+13']);
    final first = find.text('一日三餐');
    final start = t.getCenter(first).dx;
    await t.drag(preview, const Offset(-180, 0));
    await t.pumpAndSettle();
    expect(t.getCenter(first).dx, lessThan(start));
    expect(find.text('+13').hitTestable(), findsOneWidget);
    await t.drag(preview, const Offset(180, 0));
    await t.pumpAndSettle();
    expect(t.getCenter(first).dx, closeTo(start, .1));
    expect(first.hitTestable(), findsOneWidget);
  });
  testWidgets('E64 仅剩三个支出大类时预览不多列尾数或收入', (t) async {
    await open(
      t,
      app: true,
      categories: onlyGroups(false, ['group0', 'group1', 'group2']),
    );
    await t.back();
    expect(t.texts(preview), firstThree);
  });
  testWidgets('E67 支出摘要和首个卡片显示四餐原顺序', (t) async {
    await open(t);
    t.restored();
    t.checkCard('一日三餐', '4 项 · 未使用', meals);
    expect(
      t.getTopLeft(card('一日三餐')).dy,
      lessThan(t.getTopLeft(card('生活开支')).dy),
    );
  });
  testWidgets('E68 收入完整层级独立于支出', (t) async {
    await open(t);
    await t.click('收入');
    t.restored(income: true);
    t.checkOrder(incomes);
    t.checkCard('职业收入', '6 项 · 未使用', salaries);
    absent('一日三餐');
  });
  testWidgets('E69 大类按方向累计历年全部子类笔数', (t) async {
    await open(
      t,
      rows: [
        bill('早餐', old: true),
        bill('早餐', id: 'b'),
        bill('中餐', id: 'c'),
        bill('工资收入', id: 'd'),
      ],
    );
    t.checkCard('一日三餐', '4 项 · 已用 3 笔', meals);
    expect(within(card('生活开支'), '11 项 · 未使用'), findsOneWidget);
    await t.click('收入');
    t.checkCard('职业收入', '6 项 · 已用 1 笔', salaries);
  });
  testWidgets('E70 带收入搜索返回设置后重进恢复支出', (t) async {
    await open(t, app: true);
    await t.click('收入');
    await t.query('工资');
    matches(1);
    await t.back();
    present('账本与设置');
    await t.categories();
    t.restored();
  });
  testWidgets('E71 系统返回一次保留当前账本和设置页', (t) async {
    final s = await open(t, app: true);
    final id = s.book.id;
    await t.systemBack();
    present('账本与设置');
    present('家庭账本');
    expect(s.book.id, id);
  });
  for (final (title, q, results) in [
    ('E72 搜大类保留全部子类和总数', '三餐', {'一日三餐': meals}),
    (
      'E73 搜子类仍按整组显示用量',
      '早餐',
      {
        '一日三餐': ['早餐'],
      },
    ),
    (
      'E74 跨四个大类只保留匹配的用品',
      '用品',
      {
        '生活开支': ['日常用品', '厨房用品'],
        '购物消费': ['办公用品', '洗护用品', '汽车用品', '清洁用品'],
        '宝宝费用': ['宝宝用品'],
        '出差旅游': ['出行用品'],
      },
    ),
    (
      'E75 同时命中两级的餐字按大类合并结果',
      '餐',
      {
        '一日三餐': meals,
        '医疗教育': ['餐费'],
        '出差旅游': ['餐饮费'],
      },
    ),
    (
      'E76 去除两端空格并忽略英文大小写',
      '  k歌  ',
      {
        '休闲娱乐': ['K歌'],
      },
    ),
  ]) {
    testWidgets(title, (t) async {
      await open(
        t,
        size: smallPhone,
        rows: q == '早餐' ? [bill('早餐'), bill('中餐', id: 'b')] : [],
      );
      await t.query(q);
      summary(16, 127);
      matches(results.length);
      expect(t.widget<ListView>(list).semanticChildCount, results.length);
      for (final e in results.entries) {
        await t.show(within(list, e.key));
        final group = Catalog.defaults.singleWhere(
          (c) => c.primary && c.name == e.key,
        );
        final count = Catalog.defaults
            .where((c) => c.parentId == group.id)
            .length;
        t.checkCard(
          e.key,
          '$count 项 · ${q == '早餐' ? '已用 2 笔' : '未使用'}',
          e.value,
        );
      }
    });
  }
  testWidgets('E77 纯空格保留排序并可以清空', (t) async {
    final s = await open(t);
    await t.query('   ');
    t.restored(spaces: true);
    await t.hit(tool('一日三餐', '下移大类'));
    expect(s.book.groups(false).first.name, '生活开支');
    await t.hit(clearSearch);
    expect(t.value(search), isEmpty);
    expect(clearSearch, findsNothing);
  });
  testWidgets('E78 搜索其他方向无结果时仍可新增', (t) async {
    await open(t);
    await t.query('工资收入');
    matches(0);
    present(emptyResults);
    await t.click('新增大类');
    present('新增一级分类');
  });
  testWidgets('E79 搜索不提供排序工具且长按拖动无效', (t) async {
    final s = await open(t);
    final before = s.book.toJson();
    await t.query('餐');
    for (final tip in ['上移大类', '下移大类']) {
      expect(find.byTooltip(tip), findsNothing);
    }
    expect(find.byIcon(Icons.drag_indicator_rounded), findsNothing);
    for (final (from, to) in [('一日三餐', '医疗教育'), ('早餐', '晚餐')]) {
      final g = await t.startGesture(t.getCenter(within(list, from)));
      await t.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      await g.moveTo(t.getCenter(within(list, to)));
      await t.pump();
      noDrag();
      await g.up();
      await t.pumpAndSettle();
      expect(s.book.toJson(), before);
    }
    await t.addChild('一日三餐');
    present('新增二级分类');
  });
  for (final (title, action) in [
    ('E80 清空后恢复支出完整列表和箭头', '清空'),
    ('E81 来回切换收支分别清空关键词', '切换'),
    ('E82 重选支出也恢复完整列表', '重选'),
  ]) {
    testWidgets(title, (t) async {
      await open(t);
      await t.query('早餐');
      matches(1);
      if (action == '切换') {
        await t.click('收入');
        t.restored(income: true);
        await t.query('工资');
        matches(1);
      }
      if (action == '清空') {
        await t.hit(clearSearch);
      } else {
        await t.click('支出');
      }
      t.restored();
    });
  }
  testWidgets('E83 模拟键盘占位时上滑保留搜索与页头并收起键盘', (t) async {
    await open(t, size: smallPhone);
    await t.query('用品');
    t.view.viewInsets = const FakeViewPadding(bottom: 218);
    await t.pumpAndSettle();
    expect(t.testTextInput.isVisible, isTrue);
    matches(4);
    await t.drag(list, const Offset(0, -175));
    await t.pumpAndSettle();
    expect(t.testTextInput.isVisible, isFalse);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    await t.show(within(list, '出行用品'));
    expect(t.value(search), '用品');
    matches(4);
    expect(search.hitTestable(), findsOneWidget);
    expect(find.text('分类管理').hitTestable(), findsOneWidget);
  });
  testWidgets('E84 改名立即刷新旧词和新词的命中结果', (t) async {
    await open(t);
    await t.query('早餐');
    await t.hit(within(list, '早餐'));
    await t.save('早饭');
    expect(t.value(search), '早餐');
    matches(0);
    present(emptyResults);
    await t.query('早饭');
    matches(1);
    t.checkCard('一日三餐', '4 项 · 未使用', ['早饭']);
  });
  for (final (title, name, count) in [
    ('E85 空结果新增匹配大类立即出现', '读书计划', 1),
    ('E86 空结果新增其他大类清空后列末尾', '园艺', 0),
  ]) {
    testWidgets(title, (t) async {
      final s = await open(t);
      await t.query('读书');
      matches(0);
      await t.click('新增大类');
      await t.save(name);
      expect(t.value(search), '读书');
      matches(count);
      if (count == 0) {
        present(emptyResults);
        await t.hit(clearSearch);
        await t.show(within(list, name));
        expect(s.book.groups(false).last.name, name);
        expect(tool(name, '下移大类'), findsNothing);
      }
      t.checkCard(name, '0 项 · 未使用', []);
    });
  }
  testWidgets('E87 筛选下新增子类保留命中词和整组计数', (t) async {
    await open(t);
    await t.query('早餐');
    await t.addChild('一日三餐');
    await t.save('早餐外卖');
    expect(t.value(search), '早餐');
    matches(1);
    t.checkCard('一日三餐', '5 项 · 未使用', ['早餐', '早餐外卖']);
  });
}

void _create() {
  testWidgets('E89 新增一级表单为空并可替换默认早餐图标', (t) async {
    await open(t);
    await t.click('新增大类');
    present('新增一级分类');
    expect(t.value(field), isEmpty);
    expect(parentMenu, findsNothing);
    absent('删除分类');
    t.selectedIcon('group0.0');
    await t.chooseIcon('打车');
    t.selectedIcon('group2.0');
  });
  testWidgets('E90 空大类增加预览尾数而不增加子类', (t) async {
    await open(t, app: true);
    await t.click('新增大类');
    await t.save('园艺');
    summary(17, 127);
    await t.show(within(list, '园艺'));
    t.checkCard('园艺', '0 项 · 未使用', []);
    await t.back();
    present('144 项');
    expect(t.texts(preview), [...firstThree, '+14']);
  });
  testWidgets('E91 新增收入大类排在末尾并同步到记一笔', (t) async {
    final s = await open(t, app: true);
    await t.click('收入');
    await t.click('新增大类');
    await t.save('副业');
    summary(4, 17);
    expect(names(s.book.groups(true)), [...incomes, '副业']);
    await t.show(within(list, '副业'));
    t.checkCard('副业', '0 项 · 未使用', []);
    await t.click('支出');
    summary(16, 127);
    await t.query('副业');
    matches(0);
    await t.back();
    await t.click('记一笔');
    await t.click('收入');
    await t.click('副业 · 0');
    present(emptyEntry);
  });
  testWidgets('E92 空大类选中后不能保存支出', (t) async {
    final s = await open(
      t,
      settings: true,
      categories: [...Catalog.defaults, garden],
    );
    await t.click('记一笔');
    await t.click('园艺 · 0');
    present(emptyEntry);
    await _rejectEntry(t, s);
  });
  testWidgets('E93 新增二级表单继承当前大类的新图标', (t) async {
    await open(
      t,
      categories: [
        for (final c in Catalog.defaults)
          if (c.id == 'group0')
            Category.fromJson({...c.toJson(), 'icon': 'group2.1'})
          else
            c,
      ],
    );
    await t.addChild('一日三餐');
    present('新增二级分类');
    expect(t.value(field), isEmpty);
    expect(t.parent, 'group0');
    absent('删除分类');
    await t.show(iconTile('地铁'), area: grid, delta: 110);
    t.selectedIcon('group2.1');
  });
  testWidgets('E95 新增加餐去掉首尾空格并同步设置和记账', (t) async {
    await open(t, app: true);
    await t.addChild('一日三餐');
    await t.save(' 加餐 ');
    summary(16, 128);
    t.checkCard('一日三餐', '5 项 · 未使用', [...meals, '加餐']);
    await t.back();
    present('145 项');
    await t.click('记一笔');
    await t.click('一日三餐 · 5');
    await t.pickEntry('加餐');
  });
  testWidgets('E96 新增时更换归属保留初始图标且只加在新组末尾', (t) async {
    final s = await open(t);
    final daily = names(s.book.children('group1'));
    await t.addChild('一日三餐');
    await t.typeName('下午茶');
    await t.moveTo('生活开支');
    await t.save();
    t.checkCard('一日三餐', '4 项 · 未使用', meals);
    t.checkCard('生活开支', '12 项 · 未使用', [...daily, '下午茶']);
    final c = s.book.leaves.singleWhere((c) => c.name == '下午茶');
    expect((c.parentId, c.icon), ('group1', 'group0.0'));
  });
  testWidgets('E97 新建花苗首次记账后园艺使用笔数更新', (t) async {
    final s = await open(
      t,
      app: true,
      categories: [...Catalog.defaults, garden],
    );
    await t.query('园艺');
    await t.addChild('园艺');
    await t.save('花苗');
    await t.back();
    await t.click('记一笔');
    await t.click('园艺 · 1');
    await t.pickEntry('花苗');
    await t.click('8');
    await t.click('保存');
    final row = s.book.rows.single;
    expect(
      (
        row.income,
        row.cents,
        s.book.cat(row.categoryId).name,
        s.book.parent(row).name,
      ),
      (false, 800, '花苗', '园艺'),
    );
    await t.pump(const Duration(seconds: 2));
    await t.back();
    await t.categories();
    await t.query('园艺');
    t.checkCard('园艺', '1 项 · 已用 1 笔', ['花苗']);
  });
  testWidgets('E98 新增一二级分类拒绝空名和纯空格', (t) async {
    final s = await open(t);
    final before = s.book.toJson();
    for (final primary in [true, false]) {
      for (final name in ['', '   ']) {
        if (primary) {
          await t.click('新增大类');
        } else {
          await t.addChild('一日三餐');
        }
        await t.rejected(name, noName);
        present(primary ? '新增一级分类' : '新增二级分类');
        await t.click('取消');
        expect(s.book.toJson(), before);
        summary(16, 127);
      }
    }
  });
  for (final (title, origin, name, error) in [
    ('E99 拒绝清空早餐名称', '早餐', '', noName),
    ('E100 新增大类去掉空格后拒绝重名', '新增大类', ' 生活开支 ', duplicate),
    ('E103 一级改为其他大类名被拒且两组不变', '一日三餐', '生活开支', duplicate),
    ('E104 同组早餐改中餐被拒且取消后仍保留', '早餐', '中餐', duplicate),
  ]) {
    testWidgets(title, (t) async {
      final s = await open(t);
      final before = s.book.toJson();
      await t.click(origin);
      await t.rejected(name, error);
      expect(s.book.toJson(), before);
      await t.click('取消');
      expect(s.book.toJson(), before);
      t.checkCard('一日三餐', '4 项 · 未使用', meals);
      t.checkCard(
        '生活开支',
        '11 项 · 未使用',
        names(Catalog.defaults.where((c) => c.parentId == 'group1')),
      );
    });
  }
  testWidgets('E102 英文重名拒绝后保留图标和归属并可改名重试', (t) async {
    final s = await open(t);
    await t.query('休闲娱乐');
    await t.addChild('休闲娱乐');
    await t.typeName(' k歌 ');
    await t.chooseIcon('地铁');
    await t.click('保存');
    present(duplicate);
    expect(t.value(field), ' k歌 ');
    expect(t.parent, 'group11');
    t.selectedIcon('group2.1');
    await t.save('K歌包间');
    final c = s.book.leaves.singleWhere((c) => c.name == 'K歌包间');
    expect((c.parentId, c.icon), ('group11', 'group2.1'));
    present('K歌');
    present('K歌包间');
  });
  testWidgets('E105 中餐不改名保存不重复也不移位', (t) async {
    final s = await open(t);
    final before = s.book.toJson();
    await t.click('中餐');
    await t.save();
    expect(s.book.toJson(), before);
    t.checkCard('一日三餐', '4 项 · 未使用', meals);
  });
  testWidgets('E106 不同大类允许同名子类且各自命中搜索', (t) async {
    await open(t);
    await t.addChild('生活开支');
    await t.save('早餐');
    await t.query('早餐');
    matches(2);
    t.checkCard('一日三餐', '4 项 · 未使用', ['早餐']);
    t.checkCard('生活开支', '12 项 · 未使用', ['早餐']);
  });
  testWidgets('E107 收支两边同名大类的子类独立', (t) async {
    await open(t);
    await t.click('收入');
    await t.click('新增大类');
    await t.save('家庭支出');
    for (final income in [false, true]) {
      await t.click(income ? '收入' : '支出');
      await t.query('家庭支出');
      matches(1);
      t.checkCard(
        '家庭支出',
        income ? '0 项 · 未使用' : '8 项 · 未使用',
        income
            ? []
            : names(Catalog.defaults.where((c) => c.parentId == 'group4')),
      );
    }
  });
  testWidgets('E108 同名大类与子类分别编辑对应层级', (t) async {
    await open(t, categories: [...Catalog.defaults, garden]);
    await t.query('园艺');
    await t.addChild('园艺');
    await t.save('园艺');
    t.checkCard('园艺', '1 项 · 未使用', ['园艺']);
    for (final (index, title) in [(0, '编辑一级分类'), (1, '编辑二级分类')]) {
      await t.hit(within(list, '园艺').at(index));
      present(title);
      expect(t.value(field), '园艺');
      await t.click('取消');
    }
  });
  testWidgets('E109 窄屏四十字大类与子类省略显示并可完整回填', (t) async {
    await open(t, size: smallPhone);
    final group = '甲' * 40, child = '乙' * 40;
    await t.click('新增大类');
    await t.save(group);
    await t.show(within(list, group));
    await t.addChild(group);
    await t.save(child);
    for (final name in [group, child]) {
      final label = within(list, name);
      await t.show(label);
      expect(t.widget<Text>(label).overflow, TextOverflow.ellipsis);
      expect(t.renderObject<RenderParagraph>(label).didExceedMaxLines, isTrue);
      await t.hit(label);
      expect(t.value(field), name);
      await t.click('取消');
    }
    expect(tool(group, '上移大类').hitTestable(), findsOneWidget);
    expect(tool(group, '新增子类').hitTestable(), findsOneWidget);
  });
  testWidgets('E110 粘贴四十一字子类仅保存前四十字', (t) async {
    final s = await open(t);
    final name = '甲' * 40;
    await t.addChild('一日三餐');
    await t.typeName('$name乙');
    expect(t.value(field), name);
    await t.save();
    expect(s.book.children('group0').last.name, name);
    await t.click(name);
    expect(t.value(field), name);
  });
  testWidgets('E111 扩展汉字超出存储长度后缩短可保存重开', (t) async {
    await open(t);
    await t.click('新增大类');
    await t.rejected('𠮷' * 21, '请检查分类名称和图标');
    final name = '𠮷' * 20;
    await t.save(name);
    await t.click(name);
    expect(t.value(field), name);
  });
}

void _edit() {
  testWidgets('E112 取消新增二级后不保留名称或替换的图标', (t) async {
    final s = await open(t);
    await t.addChild('一日三餐');
    await t.typeName('豆浆');
    await t.chooseIcon('打车');
    t.selectedIcon('group2.0');
    await t.click('取消');
    absent('豆浆');
    expect(names(s.book.leaves), isNot(contains('豆浆')));
    await t.addChild('一日三餐');
    expect(t.value(field), isEmpty);
    t.selectedIcon('group0.0');
  });
  Future<void> draft(WidgetTester t) async {
    await t.click('中餐');
    await t.typeName('午饭');
    await t.moveTo('生活开支');
    await t.chooseIcon('地铁');
    expect(t.parent, 'group1');
    t.selectedIcon('group2.1');
    expect(t.value(field), '午饭');
  }

  testWidgets('E113 关闭遮罩下拉和系统返回均仅放弃编辑面板草稿', (t) async {
    final s = await open(t, app: true);
    final before = s.book.toJson();
    for (final way in ['关闭', '遮罩', '下拉', '返回']) {
      await draft(t);
      await _dismiss(t, way, sheetView);
      expect(sheetView, findsNothing, reason: way);
      present('分类管理');
      expect(s.book.toJson(), before);
      await t.click('中餐');
      expect(t.parent, 'group0');
      expect(t.value(field), '中餐');
      t.selectedIcon('group0.1');
      await t.click('取消');
    }
  });
  testWidgets('E114 模拟暂停恢复保留草稿取消后不改账本', (t) async {
    final s = await open(t, app: true);
    final before = s.book.toJson();
    await draft(t);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await t.pumpAndSettle();
    present('编辑二级分类');
    expect(t.value(field), '午饭');
    expect(t.parent, 'group1');
    t.selectedIcon('group2.1');
    await t.click('取消');
    expect(s.book.toJson(), before);
  });
  testWidgets('E115 小屏模拟键盘下滚动完成二级分类改名和换图标', (t) async {
    final s = await open(t, size: smallPhone);
    await t.click('中餐');
    await t.typeName('午饭');
    expect(t.testTextInput.isVisible, isTrue);
    t.view.viewInsets = const FakeViewPadding(bottom: 226);
    await t.pumpAndSettle();
    for (final f in [field, parentMenu]) {
      await t.show(f);
    }
    await t.dragFrom(t.getCenter(parentMenu), const Offset(0, -145));
    await t.pumpAndSettle();
    await t.chooseIcon('地铁');
    await t.show(find.text('取消'));
    expect(find.text('保存').hitTestable(), findsOneWidget);
    await t.save();
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(s.book.cat('group0.1').icon, 'group2.1');
    t.checkCard('一日三餐', '4 项 · 未使用', ['早餐', '午饭', '晚餐', '宵夜']);
    expect(t.icons(card('一日三餐'))[2], 'group2.1');
  });
  for (final (title, name, heading, icon) in [
    ('E118 一级编辑回填大类名称和图标且无归属', '一日三餐', '编辑一级分类', 'group0.0'),
    ('E119 二级编辑回填原名图标与所属一级分类', '中餐', '编辑二级分类', 'group0.1'),
  ]) {
    testWidgets(title, (t) async {
      await open(t);
      await t.click(name);
      present(heading);
      expect(t.value(field), name);
      t.selectedIcon(icon);
      if (name == '中餐') {
        expect(t.parent, 'group0');
        expect(within(parentMenu, '一日三餐'), findsOneWidget);
      } else {
        expect(parentMenu, findsNothing);
      }
    });
  }
}

void _icons() {
  Future<void> tooltip(WidgetTester t, String label) async {
    final text = find.text(label, findRichText: true);
    final previous = text.evaluate().length;
    await t.longPress(iconTile(label));
    await t.pump(const Duration(milliseconds: 240));
    expect(text, findsNWidgets(previous + 1));
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(text, findsNWidgets(previous));
  }

  testWidgets('E124 图标独立滚动到首尾长按提示且未改变选择', (t) async {
    await open(t);
    await t.click('中餐');
    final top = t.getTopLeft(field);
    await tooltip(t, '早餐');
    await t.show(iconTile('中奖收入'), area: grid, delta: 145);
    expect(iconTile('早餐'), findsNothing);
    expect(t.getTopLeft(field), top);
    await tooltip(t, '中奖收入');
    expect(t.icons(field), ['group0.1']);
    await t.show(iconTile('早餐'), area: grid, delta: -145);
    expect(t.getTopLeft(field), top);
    t.selectedIcon('group0.1');
  });
  testWidgets('E125 连续选打车和地铁仅最后一项蓝框浅底', (t) async {
    await open(t);
    await t.click('早餐');
    for (final (label, id) in [('打车', 'group2.0'), ('地铁', 'group2.1')]) {
      await t.chooseIcon(label);
      t.selectedIcon(id);
      expect(t.value(field), '早餐');
      expect(t.parent, 'group0');
    }
  });
  testWidgets('E126 只换大类图标保留原子类并由新增子类继承', (t) async {
    await open(t);
    await t.click('一日三餐');
    await t.chooseIcon('地铁');
    await t.save();
    expect(t.icons(card('一日三餐')), [
      'group2.1',
      'group0.0',
      'group0.1',
      'group0.2',
      'group0.3',
    ]);
    await t.addChild('一日三餐');
    await t.show(iconTile('地铁'), area: grid, delta: 115);
    t.selectedIcon('group2.1');
  });
  testWidgets('E127 换已用早餐图标同步分类记账明细和详情', (t) async {
    final s = await open(t, app: true, rows: [bill('早餐')]);
    await t.click('早餐');
    await t.chooseIcon('地铁');
    await t.save();
    expect(t.icons(card('一日三餐')), [
      'group0.0',
      'group2.1',
      'group0.1',
      'group0.2',
      'group0.3',
    ]);
    await t.back();
    await t.click('记一笔');
    await t.click('一日三餐 · 4');
    expect(t.icons(grid).first, 'group2.1');
    expect(t.texts(grid).first, '早餐');
    await t.pickEntry('早餐');
    await t.back();
    await t.click('明细');
    expect(t.icons(find.byKey(const ValueKey('a'))), ['group2.1']);
    await t.click('早餐');
    present('一日三餐 / 早餐');
    expect(t.icons(list), ['group2.1']);
    present('¥8.00');
    expect(s.book.rows.single.cents, 800);
  });
  testWidgets('E128 工资收入使用早餐图标并保留原支出分类', (t) async {
    final s = await open(t);
    final original = s.book.cat('group0.0').toJson();
    await t.click('收入');
    await t.click('工资收入');
    await t.chooseIcon('早餐');
    await t.save();
    await t.click('工资收入');
    expect(t.parent, 'group16');
    t.selectedIcon('group0.0');
    await t.click('取消');
    await t.click('支出');
    expect(s.book.cat('group0.0').toJson(), original);
    expect(t.icons(card('一日三餐'))[1], 'group0.0');
    present('早餐');
  });
  testWidgets('E129 取消换打车图标后原早餐选中且输入框恢复', (t) async {
    await open(t);
    await t.click('早餐');
    await t.chooseIcon('打车');
    t.selectedIcon('group2.0');
    await t.click('取消');
    await t.click('早餐');
    t.selectedIcon('group0.0');
  });
  testWidgets('E130 分类改名不影响首个图标提示和选用', (t) async {
    await open(t);
    await t.click('早餐');
    await t.save('早饭');
    await t.click('中餐');
    await tooltip(t, '早餐');
    await t.chooseIcon('早餐');
    t.selectedIcon('group0.0');
    expect(t.value(field), '中餐');
  });
}

void _ordering() {
  testWidgets('E131 首中末大类箭头符合边界且均能新增子类', (t) async {
    await open(t);
    for (final (name, up, down) in [
      ('一日三餐', false, true),
      ('生活开支', true, true),
      ('其他杂项', true, false),
    ]) {
      await t.show(within(list, name));
      expect(tool(name, '上移大类'), up ? findsOneWidget : findsNothing);
      expect(tool(name, '下移大类'), down ? findsOneWidget : findsNothing);
      await t.addChild(name);
      present('新增二级分类');
      expect(within(parentMenu, name), findsOneWidget);
      await t.click('取消');
    }
  });
  testWidgets('E133 行车交通上移时十六个子类和笔数跟随', (t) async {
    final s = await open(t, rows: [bill('打车')]);
    final children = names(s.book.children('group2'));
    await t.hit(tool('行车交通', '上移大类'));
    t.checkOrder(['一日三餐', '行车交通', '生活开支']);
    t.checkCard('行车交通', '16 项 · 已用 1 笔', children);
  });
  testWidgets('E134 收入上移后切换方向保留各自顺序', (t) async {
    final s = await open(t);
    final original = names(s.book.groups(false));
    await t.click('收入');
    await t.hit(tool('其他收入', '上移大类'));
    await t.click('支出');
    t.checkOrder(firstThree);
    expect(names(s.book.groups(false)), original);
    await t.click('收入');
    t.checkOrder(['职业收入', '其他收入', '人情收礼']);
  });
  testWidgets('E135 只有一个收入大类无箭头仍可编辑与新增', (t) async {
    await open(t, categories: onlyGroups(true, ['group16']));
    await t.click('收入');
    summary(1, 6);
    expect(find.byTooltip('上移大类'), findsNothing);
    expect(find.byTooltip('下移大类'), findsNothing);
    await t.click('职业收入');
    present('编辑一级分类');
    await t.click('取消');
    await t.addChild('职业收入');
    present('新增二级分类');
    await t.click('取消');
    await t.click('新增大类');
    present('新增一级分类');
  });
  testWidgets('E136 E137 卡片空白长按显示浮动淡化蓝框并下移整组', (t) async {
    final s = await open(t);
    final daily = names(s.book.children('group1'));
    await t.drop('一日三餐', '生活开支', blank: true);
    t.checkOrder(['生活开支', '一日三餐', '行车交通']);
    expect(names(s.book.groups(false)).take(2), ['生活开支', '一日三餐']);
    t.checkCard('一日三餐', '4 项 · 未使用', meals);
    t.checkCard('生活开支', '11 项 · 未使用', daily);
  });
  testWidgets('E138 其他收入上拖到职业收入之前', (t) async {
    final s = await open(t);
    await t.click('收入');
    await t.drop('其他收入', '职业收入');
    const order = ['其他收入', '职业收入', '人情收礼'];
    t.checkOrder(order);
    expect(names(s.book.groups(true)), order);
  });
  for (final (title, from, to, expected) in [
    ('E139 早餐向后拖动至晚餐位置', '早餐', '晚餐', ['中餐', '晚餐', '早餐', '宵夜']),
    ('E140 宵夜向前拖动至早餐位置', '宵夜', '早餐', ['宵夜', '早餐', '中餐', '晚餐']),
  ]) {
    testWidgets(title, (t) async {
      final s = await open(t);
      final groups = names(s.book.groups(false));
      await t.drop(from, to);
      t.checkCard('一日三餐', '4 项 · 未使用', expected);
      expect(names(s.book.children('group0')), expected);
      expect(names(s.book.groups(false)), groups);
    });
  }
  testWidgets('E141 窄屏跨行把兼职收入拖到工资收入前', (t) async {
    await open(t, size: smallPhone);
    await t.click('收入');
    expect(
      t.getCenter(find.text('兼职收入')).dy,
      greaterThan(t.getCenter(find.text('工资收入')).dy),
    );
    await t.drop('兼职收入', '工资收入');
    t.checkCard('职业收入', '6 项 · 未使用', ['兼职收入', ...salaries.take(5)]);
  });
  for (final (title, to) in [
    ('E142 跨大类拖向其他子类不接受也不改归属', '日常用品'),
    ('E143 拖向其他大类标题不提升层级或改变顺序', '生活开支'),
  ]) {
    testWidgets(title, (t) async {
      final s = await open(t);
      final before = s.book.toJson();
      await t.drop('早餐', to, allowed: false);
      expect(s.book.toJson(), before);
      t.checkCard('一日三餐', '4 项 · 未使用', meals);
      t.checkCard('生活开支', '11 项 · 未使用', names(s.book.children('group1')));
    });
  }
  testWidgets('E144 大类和子类拖回自身或页头取消拖动并恢复外观', (t) async {
    final s = await open(t);
    final before = s.book.toJson();
    for (final (name, other) in [('一日三餐', '生活开支'), ('早餐', '晚餐')]) {
      for (final self in [true, false]) {
        final end = self
            ? t.getCenter(within(list, name))
            : const Offset(12, 12);
        final g = await t.hold(name);
        await g.moveTo(t.getCenter(within(list, other)));
        await t.pump();
        expect(within(inside(list, dropBorder), other), findsOneWidget);
        await g.moveTo(end);
        await t.pump();
        await g.up();
        await t.pumpAndSettle();
        noDrag();
        expect(s.book.toJson(), before);
      }
    }
  });
  testWidgets('E145 大类与子类调序同步至设置和记一笔并重开留存', (t) async {
    final s = await open(t, app: true, disk: true);
    await t.hit(tool('生活开支', '上移大类'));
    await t.waitFor(() => s.book.groups(false).first.name == '生活开支');
    await t.drop('宵夜', '早餐');
    await t.waitFor(() => s.book.children('group0').first.name == '宵夜');
    for (final again in [false, true]) {
      if (again) {
        final reopened = await t.restart(s);
        expect(names(reopened.book.groups(false)).take(2), ['生活开支', '一日三餐']);
        await t.click('设置');
        await t.categories();
      }
      t.checkOrder(['生活开支', '一日三餐', '行车交通']);
      const order = ['宵夜', '早餐', '中餐', '晚餐'];
      t.checkCard('一日三餐', '4 项 · 未使用', order);
      await t.back();
      expect(t.texts(preview), ['生活开支', '一日三餐', '行车交通', '+13']);
      await t.click('记一笔');
      expect(t.texts(preview).take(4), [
        '常用 · 12',
        '生活开支 · 11',
        '一日三餐 · 4',
        '行车交通 · 16',
      ]);
      await t.click('一日三餐 · 4');
      expect(t.texts(grid), order);
    }
  });
}

void _reassign() {
  for (final (title, income) in [
    ('E147 支出搜索后归属菜单仍含全部且仅支出大类', false),
    ('E148 收入菜单仅三项点外部保留归属和面板', true),
  ]) {
    testWidgets(title, (t) async {
      final s = await open(t);
      if (income) {
        await t.click('收入');
      } else {
        await t.query('早餐');
      }
      await t.hit(within(list, income ? '工资收入' : '早餐'));
      final id = income ? 'group16' : 'group0';
      expect(t.parent, id);
      final options = t.widget<DropdownButton<String>>(parentMenu).items!;
      final expected = s.book.groups(income);
      expect(options.map((e) => e.value), expected.map((c) => c.id));
      expect(options.every((e) => e.enabled), isTrue);
      await t.hit(parentMenu);
      expect(t.widget<ListView>(list).semanticChildCount, expected.length);
      if (income) {
        expect(t.texts(list), incomes);
        await t.tapAt(const Offset(5, 5));
        await t.pumpAndSettle();
        expect(find.byType(ListView), findsOneWidget);
        expect(t.parent, id);
        present('编辑二级分类');
      } else {
        for (final c in expected) {
          await t.show(within(list, c.name));
        }
        expect(within(list, '其他杂项').hitTestable(), findsOneWidget);
      }
    });
  }
  testWidgets('E149 未用宵夜移入空大类后在记一笔可选', (t) async {
    await open(
      t,
      app: true,
      categories: [
        ...Catalog.defaults,
        const Category(
          id: 'night',
          name: '夜食',
          income: false,
          icon: 'group0.0',
        ),
      ],
    );
    await t.click('宵夜');
    await t.moveTo('夜食');
    await t.save();
    summary(17, 127);
    t.checkCard('一日三餐', '3 项 · 未使用', meals.take(3).toList());
    await t.show(within(list, '夜食'));
    t.checkCard('夜食', '1 项 · 未使用', ['宵夜']);
    await t.back();
    await t.click('记一笔');
    await t.click('夜食 · 1');
    await t.pickEntry('宵夜');
  });
  testWidgets('E150 唯一花苗移入生活开支后园艺保留为空', (t) async {
    final s = await open(
      t,
      categories: [...Catalog.defaults, garden, seedling],
    );
    await t.query('园艺');
    await t.click('花苗');
    await t.moveTo('生活开支');
    await t.save();
    t.checkCard('园艺', '0 项 · 未使用', []);
    await t.query('花苗');
    matches(1);
    t.checkCard('生活开支', '12 项 · 未使用', ['花苗']);
    expect(s.book.cat('flower').parentId, 'group1');
  });
  testWidgets('E151 早餐改归属保留先后顺序且唯一', (t) async {
    final s = await open(t);
    final old = names(s.book.children('group1'));
    await t.click('早餐');
    await t.moveTo('生活开支');
    await t.save();
    t.checkCard('一日三餐', '3 项 · 未使用', meals.skip(1).toList());
    t.checkCard('生活开支', '12 项 · 未使用', ['早餐', ...old]);
    expect(s.book.leaves.singleWhere((c) => c.name == '早餐').id, 'group0.0');
  });
  for (final (title, retry) in [
    ('E152 重名改归属被拒后取消保留两个早餐', false),
    ('E153 改归属重名后改名换图标重试保留两个分类', true),
  ]) {
    testWidgets(title, (t) async {
      const other = Category(
        id: 'other',
        name: '早餐',
        income: false,
        icon: 'group1.1',
        parentId: 'group1',
      );
      final s = await open(t, categories: [...Catalog.defaults, other]);
      final before = s.book.toJson();
      await t.hit(within(card('一日三餐'), '早餐'));
      await t.moveTo('生活开支');
      await t.click('保存');
      present(duplicate);
      expect(t.parent, 'group1');
      expect(s.book.toJson(), before);
      if (retry) {
        await t.typeName('通勤早餐');
        await t.chooseIcon('地铁');
        await t.save();
        expect(within(card('一日三餐'), '早餐'), findsNothing);
        expect(within(card('生活开支'), '通勤早餐'), findsOneWidget);
        final moved = s.book.cat('group0.0');
        expect(
          (moved.name, moved.parentId, moved.icon),
          ('通勤早餐', 'group1', 'group2.1'),
        );
        expect(s.book.cat('other').toJson(), other.toJson());
      } else {
        await t.click('取消');
        expect(s.book.toJson(), before);
        expect(within(card('一日三餐'), '早餐'), findsOneWidget);
      }
      expect(within(card('生活开支'), '早餐'), findsOneWidget);
    });
  }
  testWidgets('E154 两笔早餐改归属后卡片筛选和详情随之更新', (t) async {
    final rows = [bill('早餐'), bill('早餐', id: 'b', cents: 1200)];
    await open(t, app: true, rows: rows);
    await t.click('早餐');
    await t.moveTo('生活开支');
    await t.save();
    t.checkCard('一日三餐', '3 项 · 未使用', meals.skip(1).toList());
    expect(within(card('生活开支'), '12 项 · 已用 2 笔'), findsOneWidget);
    await t.back();
    await t.click('明细');
    await t.click('一日三餐');
    present('没有符合条件的账单');
    present('共 0 笔 · 支出 ¥0.00');
    await t.click('生活开支');
    present('共 2 笔 · 支出 ¥20.00');
    for (final row in rows) {
      await t.hit(within(find.byKey(ValueKey(row.id)), '早餐'));
      present('生活开支 / 早餐');
      present(money(row.cents));
      await t.back();
    }
  });
}

void _sync() {
  testWidgets('E120 已用大类改名同步设置记一笔和原账单详情', (t) async {
    await open(t, app: true, rows: [bill('早餐')]);
    await t.click('一日三餐');
    await t.save('每日餐食');
    await t.back();
    expect(t.texts(preview).first, '每日餐食');
    await t.click('记一笔');
    await t.click('每日餐食 · 4');
    expect(t.texts(grid), meals);
    await t.back();
    await t.click('明细');
    await t.click('早餐');
    present('每日餐食 / 早餐');
    present('¥8.00');
  });
  for (final (title, changeGroup) in [
    ('E121 改大类名保留刚性必要和餐饮占比', false),
    ('E155 改归属到外食后重算弹性支出及餐饮占比', true),
  ]) {
    testWidgets(title, (t) async {
      final group = changeGroup ? '外食' : '工作餐';
      final amount = changeGroup ? '¥10.00' : '¥20.00';
      final nature = changeGroup ? '弹性可调' : '刚性必要';
      await open(
        t,
        app: true,
        rows: [changeGroup ? bill('早餐', cents: 1000) : bill('中餐', cents: 2000)],
        categories: changeGroup
            ? [
                ...Catalog.defaults,
                const Category(
                  id: 'out',
                  name: '外食',
                  income: false,
                  icon: 'group0.1',
                ),
              ]
            : null,
      );
      if (changeGroup) {
        await t.click('早餐');
        await t.moveTo(group);
        await t.save();
      } else {
        await t.click('一日三餐');
        await t.save(group);
      }
      await t.back();
      await t.click('统计');
      await t.click('本月');
      present('一级分类统计');
      final row = find
          .ancestor(of: find.text(group), matching: find.byType(InkWell))
          .first;
      expect(t.texts(row), [group, '$nature · 1 笔', amount, '100%']);
      final total = find
          .ancestor(of: find.text('期间总支出'), matching: find.byType(Column))
          .first;
      expect(t.texts(total), ['期间总支出', amount]);
      await t.click('收支结余');
      await t.show(find.text('餐饮占比'));
      final share = find
          .ancestor(of: find.text('餐饮占比'), matching: find.byType(Panel))
          .first;
      expect(t.texts(share), ['餐饮占比', changeGroup ? '0%' : '100%']);
    });
  }
  testWidgets('E122 已用早餐更名后明细只按新名命中原时间金额备注', (t) async {
    final row = bill('早餐', note: '豆浆');
    await open(t, app: true, rows: [row]);
    await t.click('早餐');
    await t.save('早饭');
    await t.back();
    await t.click('明细');
    await t.click('筛选');
    await t.query('早餐');
    present('没有符合条件的账单');
    await t.query('早饭');
    present('共 1 笔 · 支出 ¥8.00');
    await t.hit(within(find.byKey(ValueKey(row.id)), '早饭'));
    present('一日三餐 / 早饭');
    present('¥8.00');
    present('豆浆');
    present('${isoDay(row.date)} 08:15');
  });
  testWidgets('E156 奖金改归属更新本月收入来源和原账单详情', (t) async {
    await open(t, app: true, rows: [bill('奖金收入', cents: 30000)]);
    await t.click('收入');
    await t.click('奖金收入');
    await t.moveTo('其他收入');
    await t.save();
    await t.back();
    await t.click('统计');
    await t.click('本月');
    await t.click('收入来源');
    // 摘要按二级分类汇总；迁移后的一级归属显示在同一收入来源行的副标题。
    present('收入全部来自「奖金收入」。');
    present('1 个来源');
    final source = find
        .ancestor(of: find.text('奖金收入'), matching: find.byType(InkWell))
        .first;
    expect(t.texts(source), ['奖金收入', '其他收入 · 1 笔', '+¥300.00', '100%']);
    final total = find
        .ancestor(of: find.text('期间总收入'), matching: find.byType(Panel))
        .first;
    expect(within(total, '+¥300.00'), findsOneWidget);
    await t.click('明细');
    await t.click('奖金收入');
    present('其他收入 / 奖金收入');
    present('+¥300.00');
  });
  testWidgets('E157 已用早餐编辑三项后隔离切账并重开还原', (t) async {
    final old = bill('早餐');
    final s = await open(t, disk: true, twoBooks: true, rows: [old]);
    await t.click('早餐');
    await t.typeName('早饭');
    await t.moveTo('生活开支');
    await t.chooseIcon('地铁');
    await t.click('保存');
    await t.persisted();
    await t.back();
    await _switchBook(t, '旅行');
    await t.categories();
    t.checkCard('一日三餐', '4 项 · 未使用', meals);
    expect(t.icons(card('一日三餐'))[1], 'group0.0');
    final reopened = await t.restart(s);
    expect(reopened.book.name, '旅行');
    expect(reopened.book.rows, isEmpty);
    expect(reopened.book.cat('group0.0').name, '早餐');
    await t.click('设置');
    await _switchBook(t, '家庭账本');
    await t.categories();
    expect(within(card('生活开支'), '早饭'), findsOneWidget);
    await t.click('早饭');
    expect(t.value(field), '早饭');
    expect(t.parent, 'group1');
    expect(t.icons(field), ['group2.1']);
    expect(reopened.book.rows.single.toJson(), old.toJson());
    await t.click('取消');
    await t.back();
    await t.click('明细');
    await t.click('早饭');
    present('生活开支 / 早饭');
    expect(t.icons(list), ['group2.1']);
  });
}

void _delete() {
  testWidgets('E160 历年两笔引用阻止删除子类仍可改名保存', (t) async {
    final s = await open(
      t,
      rows: [
        bill('早餐', old: true),
        bill('早餐', id: 'b'),
      ],
    );
    await t.click('早餐');
    present('已有 2 笔记录使用该分类，无法删除');
    absent('删除分类');
    await t.save('早饭');
    t.checkCard('一日三餐', '4 项 · 已用 2 笔', ['早饭', '中餐', '晚餐', '宵夜']);
    expect(s.book.rows.map((tx) => s.book.cat(tx.categoryId).name), [
      '早饭',
      '早饭',
    ]);
  });
  testWidgets('E161 组内多子类累计使用阻止删除整组', (t) async {
    await open(
      t,
      rows: [
        bill('早餐'),
        bill('早餐', id: 'b'),
        bill('中餐', id: 'c'),
      ],
    );
    await t.protect('一日三餐', 3);
  });
  testWidgets('E162 仅删除未用宵夜不影响同组早餐账单', (t) async {
    final row = bill('早餐');
    final s = await open(t, rows: [row]);
    await t.deleteCategory('宵夜');
    t.checkCard('一日三餐', '3 项 · 已用 1 笔', meals.take(3).toList());
    expect(s.book.rows.single.toJson(), row.toJson());
    expect(s.book.cat(row.categoryId).name, '早餐');
    expect(names(s.book.leaves), isNot(contains('宵夜')));
  });
  for (final (title, remaining) in [
    ('E164 删除两笔中的一笔后仍保护早餐', 1),
    ('E165 删除最后一笔解除早餐和大类保护', 0),
  ]) {
    testWidgets(title, (t) async {
      final s = await open(
        t,
        settings: true,
        rows: [
          bill('早餐'),
          if (remaining == 1) bill('早餐', id: 'b'),
        ],
      );
      await t.click('明细');
      await t.hit(within(find.byKey(const ValueKey('a')), '早餐'));
      await t.click('删除账单');
      await t.click('确认删除');
      expect(s.book.rows, hasLength(remaining));
      await t.click('设置');
      await t.categories();
      await t.protect('早餐', remaining);
      if (remaining == 0) {
        await t.protect('一日三餐', 0);
        t.checkCard('一日三餐', '4 项 · 未使用', meals);
      }
    });
  }
  testWidgets('E166 账单改成打车后保护由早餐转至打车', (t) async {
    final s = await open(t, settings: true, rows: [bill('早餐')]);
    await t.click('明细');
    await t.click('早餐');
    await t.click('编辑这笔');
    await t.click('行车交通 · 16');
    await t.pickEntry('打车');
    await t.click('保存');
    expect(s.book.rows.single.categoryId, 'group2.0');
    await t.pump(const Duration(seconds: 2));
    await t.back();
    await t.back();
    await t.click('设置');
    await t.categories();
    await t.protect('早餐', 0);
    await t.protect('打车', 1);
    t.checkCard(
      '生活开支',
      '11 项 · 未使用',
      names(Catalog.defaults.where((c) => c.parentId == 'group1')),
    );
  });
  testWidgets('E167 改归属转移大类保护且子类仍受保护', (t) async {
    await open(t, rows: [bill('早餐')]);
    await t.click('早餐');
    await t.moveTo('生活开支');
    await t.save();
    await t.protect('一日三餐', 0);
    await t.protect('生活开支', 1);
    await t.protect('早餐', 1);
  });
  testWidgets('E170 误删时确认原名取消后保留草稿再放弃编辑', (t) async {
    final s = await open(t);
    await t.click('宵夜');
    await t.typeName('夜宵');
    await t.click('删除分类');
    present('确认删除「宵夜」？');
    await t.hit(within(find.byType(Dialog), '取消'));
    present('编辑二级分类');
    expect(t.value(field), '夜宵');
    await t.click('取消');
    t.checkCard('一日三餐', '4 项 · 未使用', meals);
    expect(s.book.cat('group0.3').name, '宵夜');
  });
  testWidgets('E171 关闭遮罩或系统返回仅收起删除确认框', (t) async {
    final s = await open(t);
    await t.click('宵夜');
    for (final way in ['关闭', '遮罩', '返回']) {
      await t.click('删除分类');
      present('确认删除「宵夜」？');
      await _dismiss(t, way, find.byType(Dialog));
      expect(find.byType(Dialog), findsNothing);
      present('编辑二级分类');
      expect(t.value(field), '宵夜');
    }
    await t.click('取消');
    present('宵夜');
    expect(s.book.cat('group0.3').name, '宵夜');
  });
  testWidgets('E172 删除搜索唯一结果同步更新分类设置与记账', (t) async {
    await open(t, app: true);
    await t.query('宵夜');
    matches(1);
    await t.hit(within(list, '宵夜'));
    await t.click('删除分类');
    await t.click('确认删除');
    expect(t.value(search), '宵夜');
    matches(0);
    present(emptyResults);
    await t.hit(clearSearch);
    summary(16, 126);
    t.checkCard('一日三餐', '3 项 · 未使用', meals.take(3).toList());
    await t.back();
    present('143 项');
    await t.click('记一笔');
    absent('宵夜');
    await t.click('一日三餐 · 3');
    expect(t.texts(grid), meals.take(3));
  });
  testWidgets('E173 删除唯一花苗保留园艺和新增入口', (t) async {
    await open(t, categories: [...Catalog.defaults, garden, seedling]);
    await t.query('园艺');
    await t.deleteCategory('花苗');
    t.checkCard('园艺', '0 项 · 未使用', []);
    await t.addChild('园艺');
    present('新增二级分类');
    expect(t.parent, 'garden');
  });
  testWidgets('E174 E175 居中警示整组删除范围取消后保留原四项', (t) async {
    final s = await open(t);
    final before = s.book.toJson();
    await t.click('一日三餐');
    await t.click('删除分类');
    final panel = inside(find.byType(Dialog), find.byType(Panel));
    expect(t.getCenter(panel), t.view.physicalSize.center(Offset.zero));
    present('确认删除「一日三餐」？');
    present('大类下未使用的子类也会删除。');
    expect(within(panel, '确认删除').hitTestable(), findsOneWidget);
    await t.hit(within(panel, '取消'));
    present('编辑一级分类');
    await t.click('取消');
    t.checkCard('一日三餐', '4 项 · 未使用', meals);
    expect(s.book.toJson(), before);
  });
  testWidgets('E176 删除空图书大类后只减少大类数', (t) async {
    final s = await open(
      t,
      categories: [
        ...Catalog.defaults,
        const Category(id: 'book', name: '图书', icon: 'group0.0', income: false),
      ],
    );
    await t.deleteCategory('图书');
    absent('图书');
    summary(16, 127);
    expect(s.book.categories, Catalog.defaults);
  });
  testWidgets('E177 删除整组后核对三级页面和重开数据', (t) async {
    final s = await open(t, app: true, disk: true);
    await t.click('一日三餐');
    await t.click('删除分类');
    await t.click('确认删除');
    await t.persisted();
    summary(15, 123);
    await t.back();
    for (final again in [false, true]) {
      final active = again ? await t.restart(s) : s;
      if (again) await t.click('设置');
      present('140 项');
      expect(t.texts(preview), ['生活开支', '行车交通', '购物消费', '+12']);
      expect(
        active.book.categories.where((c) => (c.parentId ?? c.id) == 'group0'),
        isEmpty,
      );
      await t.click('记一笔');
      expect(t.texts(preview).length, 16);
      absent('一日三餐 · 4');
      absent('一日三餐');
      for (final label in meals) {
        absent(label);
      }
    }
  });
  testWidgets('E178 整组删除不波及已移出的早餐和流水', (t) async {
    final row = bill('早餐');
    final s = await open(t, app: true, rows: [row]);
    await t.click('早餐');
    await t.moveTo('生活开支');
    await t.save();
    t.checkCard('一日三餐', '3 项 · 未使用', meals.skip(1).toList());
    await t.deleteCategory('一日三餐');
    expect(
      s.book.categories.where((c) => (c.parentId ?? c.id) == 'group0'),
      isEmpty,
    );
    expect(within(card('生活开支'), '早餐'), findsOneWidget);
    expect(s.book.rows.single.toJson(), row.toJson());
    await t.back();
    await t.click('明细');
    await t.click('早餐');
    present('生活开支 / 早餐');
    present('¥8.00');
  });
  testWidgets('E179 在另一本删除同名早餐保留原账本使用保护', (t) async {
    final row = bill('早餐');
    final s = await open(t, settings: true, twoBooks: true, rows: [row]);
    await _switchBook(t, '旅行');
    await t.categories();
    await t.deleteCategory('早餐');
    absent('早餐');
    expect(names(s.book.leaves), isNot(contains('早餐')));
    await t.back();
    await _switchBook(t, '家庭账本');
    expect(s.book.rows.single.toJson(), row.toJson());
    await t.categories();
    t.checkCard('一日三餐', '4 项 · 已用 1 笔', meals);
    await t.protect('早餐', 1);
  });
  testWidgets('E182 重建同名中餐后模拟正午默认早餐且仍可手选中餐', (t) async {
    final s = await open(t, app: true);
    expect(_NoonBook(s.book).mealAt(DateTime.now())?.name, '中餐');
    await t.deleteCategory('中餐');
    await t.addChild('一日三餐');
    await t.save('中餐');
    expect(
      s.book.leaves.singleWhere((c) => c.name == '中餐').id,
      isNot('group0.1'),
    );
    expect(s.book.mealAt(DateTime(2026, 12, 26, 12)), isNull);
    await t.back();
    await s.replace(_NoonBook(s.book), expected: s.book);
    await t.pumpAndSettle();
    await t.click('记一笔');
    expect(t.texts(grid).first, '早餐');
    t.entrySelected('早餐');
    await t.click('一日三餐 · 4');
    await t.pickEntry('中餐');
  });
  testWidgets('E195 未确认整组删除时卸载界面并重开仍完整保留', (t) async {
    final s = await open(t, app: true, disk: true);
    final before = s.book.toJson();
    await t.click('一日三餐');
    await t.click('删除分类');
    present('确认删除「一日三餐」？');
    final reopened = await t.restart(s);
    expect(reopened.book.toJson(), before);
    await t.click('设置');
    await t.categories();
    t.checkOrder(firstThree);
    t.checkCard('一日三餐', '4 项 · 未使用', meals);
  });
}

void _empty() {
  testWidgets('E184 删除最后一个支出大类设置预览为空且收入保留', (t) async {
    await open(t, app: true, categories: onlyGroups(false, ['group0']));
    await t.deleteCategory('一日三餐');
    summary(0, 0);
    present(emptyResults);
    await t.back();
    present('17 项');
    expect(preview, findsOneWidget);
    expect(t.texts(preview), isEmpty);
  });
  testWidgets('E185 支出分类用尽时常用为零并拒绝无分类支出', (t) async {
    final s = await open(t, settings: true, categories: onlyGroups(false, []));
    await t.click('记一笔');
    present('常用 · 0');
    present(emptyEntry);
    await _rejectEntry(t, s);
  });
  testWidgets('E186 删除最后一个收入大类后仍能新增且支出未变', (t) async {
    await open(t, categories: onlyGroups(true, ['group18']));
    await t.click('收入');
    await t.deleteCategory('其他收入');
    summary(0, 0);
    await t.click('支出');
    t.restored();
    await t.click('收入');
    summary(0, 0);
    present(emptyResults);
    await t.click('新增大类');
    present('新增一级分类');
  });
  Future<LedgerStore> incomeEntry(
    WidgetTester t, {
    bool keepParents = false,
  }) async {
    final s = await open(
      t,
      settings: true,
      categories: [
        for (final c in Catalog.defaults)
          if (!c.income || (keepParents && c.primary)) c,
      ],
    );
    await t.click('记一笔');
    await t.click('收入');
    expect(t.widget<Segments>(find.byType(Segments)).selected, 1);
    expect(s.book.leaves.where((c) => c.income), isEmpty);
    return s;
  }

  testWidgets('E187 收入子类用尽应提示添加且不得列出支出常用项', (t) async {
    final s = await incomeEntry(t, keepParents: true);
    expect(t.texts(preview), [for (final group in incomes) '$group · 0']);
    expect(
      [find.text(emptyEntry).evaluate().length, t.texts(grid)],
      [1, <String>[]],
      reason: '收入没有子类时不可展示支出常用项 ${names(s.book.commonExpenses)}',
    );
  });
  testWidgets('E188 没有收入分类时直接保存被拒且无任何流水', (t) async {
    final s = await incomeEntry(t);
    await _rejectEntry(t, s);
    await t.back();
    await t.click('明细');
    present('这个账本还没有记录');
    present('共 0 笔 · 支出 ¥0.00');
  });
  testWidgets('E190 从空收入恢复分类并在详情核对首笔稿费', (t) async {
    final s = await open(t, app: true, categories: onlyGroups(true, []));
    await t.click('收入');
    await t.click('新增大类');
    await t.save('副业');
    await t.addChild('副业');
    await t.save('稿费');
    summary(1, 1);
    t.checkCard('副业', '1 项 · 未使用', ['稿费']);
    await t.back();
    await t.click('记一笔');
    await t.click('收入');
    await t.pickEntry('稿费');
    for (final k in ['1', '0', '保存']) {
      await t.click(k);
    }
    expect(s.book.rows.single.income, isTrue);
    expect(s.book.rows.single.cents, 1000);
    await t.pump(const Duration(seconds: 2));
    await t.back();
    await t.click('明细');
    await t.click('稿费');
    present('副业 / 稿费');
    present('+¥10.00');
  });
  testWidgets('E191 收入无子类时不可误选支出早餐，存储也拒绝方向错配', (t) async {
    final s = await incomeEntry(t, keepParents: true);
    expect(find.text('早餐'), findsNothing);
    present(emptyEntry);
    await _rejectEntry(t, s);
    final mismatch = Tx.fromJson({
      ...bill('早餐', cents: 500).toJson(),
      'income': true,
    });
    await expectLater(
      s.save(mismatch),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          '分类校验',
          '账单与分类不匹配，请保留已使用的分类',
        ),
      ),
    );
    expect(s.book.rows, isEmpty);
  });
  testWidgets('E192 删除唯一大类后重开两边均为空且均可新增', (t) async {
    final s = await open(t, disk: true, app: true, categories: [garden]);
    await t.click('园艺');
    await t.click('删除分类');
    await t.click('确认删除');
    await t.persisted();
    final reopened = await t.restart(s);
    expect(reopened.book.categories, isEmpty);
    await t.click('设置');
    present('0 项');
    await t.categories();
    for (final direction in ['支出', '收入']) {
      await t.click(direction);
      summary(0, 0);
      present(emptyResults);
      await t.click('新增大类');
      present('新增一级分类');
      await t.click('取消');
    }
  });
}

void _writes() {
  testWidgets('E116 临时账本写入期间连点保存只提交一次', (t) async {
    final s = await open(t, app: true, disk: true);
    var commits = 0;
    s.addListener(() => commits++);
    await t.addChild('一日三餐');
    await t.typeName('加餐');
    final save = find.text('保存');
    await t.tap(save);
    await t.tap(save);
    expect(commits, 0);
    await t.pump();
    await t.persisted();
    expect(commits, 1);
    present('分类管理');
    t.checkCard('一日三餐', '5 项 · 未使用', [...meals, '加餐']);
    expect(names(s.book.children('group0')), [...meals, '加餐']);
  });
  for (final (title, action) in [
    ('E117 换名换图标写入失败保留草稿并原地重试', '编辑'),
    ('E146 排序失败后再试只移动一次', '排序'),
    ('E180 删除写入失败保留分类重试确认才移除', '删除'),
  ]) {
    testWidgets(title, (t) async {
      final s = await open(t, disk: true);
      final before = s.book.toJson();
      final file = File('${s.directory!.path}/ledger.json');
      final bytes = file.readAsBytesSync();
      // 占住本次临时账本的暂存文件名，强制实际文件系统拒绝写入。
      final blocker = Directory('${file.path}.new')..createSync();
      if (action == '编辑') {
        await t.click('早餐');
        await t.typeName('早饭');
        await t.chooseIcon('地铁');
      } else if (action == '删除') {
        await t.click('宵夜');
      }
      Future<void> submit() async {
        switch (action) {
          case '排序':
            await t.hit(tool('一日三餐', '下移大类'));
          case '编辑':
            await t.click('保存');
          case '删除':
            await t.click('删除分类');
            present('确认删除「宵夜」？');
            await t.click('确认删除');
        }
      }

      await submit();
      await t.waitFor(() => find.text(ioError).evaluate().isNotEmpty);
      present(ioError);
      expect(s.book.toJson(), before);
      expect(file.readAsBytesSync(), bytes);
      if (action == '排序') {
        t.checkOrder(firstThree);
        await t.pump(const Duration(seconds: 2));
      } else {
        present('编辑二级分类');
        expect(t.value(field), action == '编辑' ? '早饭' : '宵夜');
        if (action == '编辑') t.selectedIcon('group2.1');
      }
      blocker.deleteSync();
      await submit();
      if (action == '排序') {
        await t.waitFor(() => s.book.groups(false).first.name == '生活开支');
        t.checkOrder(['生活开支', '一日三餐', '行车交通']);
        expect(names(s.book.groups(false)).take(3), ['生活开支', '一日三餐', '行车交通']);
      } else {
        await t.persisted();
        if (action == '编辑') {
          final c = s.book.leaves.singleWhere((c) => c.name == '早饭');
          expect((c.id, c.icon), ('group0.0', 'group2.1'));
          t.checkCard('一日三餐', '4 项 · 未使用', ['早饭', '中餐', '晚餐', '宵夜']);
        } else {
          expect(names(s.book.leaves), isNot(contains('宵夜')));
          t.checkCard('一日三餐', '3 项 · 未使用', meals.take(3).toList());
        }
      }
      absent(ioError);
      final readback = await t.runAsync(() => LedgerStore.open(s.directory!));
      expect(readback!.book.toJson(), s.book.toJson());
    });
  }
}
