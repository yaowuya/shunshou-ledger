// Widget 验收使用真实 LedgerApp、LedgerStore 和合成数据。屏幕、键盘、
// 剪贴板、返回和生命周期由 Flutter 测试绑定模拟，不代表 Android 现场观感。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bill_checks.dart';
import 'navigation.dart' as platform;

import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/presentation/shared/ui.dart';

const _family = '家庭账本';
const _picker = '切换或管理账本';
const _budget = '月度支出预算';
const _dialog = '设置月度支出预算';
const _save = '保存预算';
const _invalid = '预算至少 100 元，请输入有效金额';
const _ioError = '操作失败，请检查文件和可用空间后重试';

DateTime get _previousMonth {
  final d = DateTime.now();
  return DateTime(d.year, d.month, 0, 12);
}

extension on LedgerStore {
  Future<void> addRow(
    int cents, {
    String name = '早餐',
    DateTime? date,
    String note = '',
  }) {
    final c = book.leaves.singleWhere((e) => e.name == name);
    return save(
      Tx(
        id: uid(),
        categoryId: c.id,
        income: c.income,
        cents: cents,
        date: date ?? DateTime.now(),
        note: note,
      ),
    );
  }

  Future<void> addTeam() => setCategories([
    ...book.categories,
    const Category(
      id: 'team',
      name: '团建',
      icon: 'group0.0',
      income: false,
      parentId: 'group0',
    ),
  ]);

  Future<void> selectFirst() => select(books.first.id);
}

Future<LedgerStore> _pair() async {
  final s = LedgerStore.memory();
  await s.addRow(100);
  await s.addRow(200);
  await s.create('旅行');
  await s.addRow(300);
  await s.setBudget(80000);
  await s.addTeam();
  await s.selectFirst();
  return s;
}

Finder get _field => find.byType(TextField);
Finder get _progress => find.byType(LinearProgressIndicator);
Finder _inSheet(Finder f) =>
    find.descendant(of: find.byType(BottomSheet), matching: f);

void _see(String label) =>
    expect(find.text(label).hitTestable(), findsOneWidget);
void _gone(String label) => expect(find.text(label), findsNothing);

void _seeBillSummary(String expected) {
  expectBillSummary(expected);
  for (final part in expected.split(' · ')) {
    _see(part);
  }
}

extension on WidgetTester {
  Future<void> start(
    LedgerStore store, {
    Size size = const Size(390, 844),
    bool settings = true,
  }) async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    view.devicePixelRatio = 1;
    view.physicalSize = size;
    addTearDown(view.reset);
    await pumpWidget(LedgerApp(store: store));
    await pumpAndSettle();
    if (settings) await tapLabel('设置');
  }

  Future<void> reveal(Finder target) async {
    if (target.hitTestable().evaluate().isEmpty) {
      await ensureVisible(target);
      await pumpAndSettle();
    }
    expect(target.hitTestable(), findsOneWidget);
  }

  Future<void> click(Finder target) async {
    await reveal(target);
    await tap(target.hitTestable());
    await pumpAndSettle();
  }

  Future<void> tapLabel(String label) => click(find.text(label));

  Future<void> steps(List<String> labels) async {
    for (final label in labels) {
      await tapLabel(label);
    }
  }

  Future<void> input(String text) async {
    await reveal(_field);
    await enterText(_field, text);
    await pumpAndSettle();
  }

  Future<void> paste(String text) async {
    await reveal(_field);
    await showKeyboard(_field);
    final messenger = binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': text};
      return null;
    });
    try {
      final editor = state<EditableTextState>(find.byType(EditableText));
      editor.selectAll(SelectionChangedCause.keyboard);
      await editor.pasteText(SelectionChangedCause.keyboard);
      await pumpAndSettle();
    } finally {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    }
  }

  Future<void> done() async {
    await testTextInput.receiveAction(TextInputAction.done);
    await pumpAndSettle();
  }

  Future<void> systemBack() async {
    expect(await platform.systemBack(), isTrue);
    await pumpAndSettle();
  }

  Future<void> dismissBy(String method) async {
    switch (method) {
      case '关闭':
        await click(find.byTooltip('关闭'));
      case '下拉':
        final top = getTopLeft(find.byType(BottomSheet));
        await dragFrom(top + const Offset(180, 14), const Offset(0, 420));
      case '遮罩':
        await tapAt(const Offset(6, 8));
      case '系统返回':
        testTextInput.hide();
        await pumpAndSettle();
        await systemBack();
      default:
        fail('未知退出方式 $method');
    }
    await pumpAndSettle();
  }

  void fieldIs(String value) {
    expect(widget<TextField>(_field).controller!.text, value);
  }

  void selected(String label) {
    _see(label);
    final control = find
        .ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.selected != null,
          ),
        )
        .first;
    expect(
      widget<Semantics>(control).properties.selected,
      isTrue,
      reason: label,
    );
  }

  void settingsFor(String name) {
    _gone(_picker);
    _see('账本与设置');
    selected('设置');
    _see(name);
  }

  void overviewFor(String name) {
    _gone('账本与设置');
    selected('概览');
    _see(name);
    expect(find.textContaining('月累计支出').hitTestable(), findsOneWidget);
  }

  void summary(String label, String value) {
    final card = find
        .ancestor(of: find.text(label), matching: find.byType(Panel))
        .first;
    _see(label);
    expect(
      find.descendant(of: card, matching: find.text(value)).hitTestable(),
      findsOneWidget,
    );
  }

  void books(Map<String, int> expected, String active) {
    _see(_picker);
    final cards = widgetList<Panel>(_inSheet(find.byType(Panel))).toList();
    expect(cards, hasLength(expected.length));
    var lastY = 0.0;
    for (final (i, name) in expected.keys.indexed) {
      final card = find.byWidget(cards[i]);
      final title = find.descendant(of: card, matching: find.text(name));
      expect(title.hitTestable(), findsOneWidget);
      expect(getCenter(title).dy, greaterThan(lastY));
      lastY = getCenter(title).dy;
      expect(
        find
            .descendant(of: card, matching: find.text('${expected[name]} 笔'))
            .hitTestable(),
        findsOneWidget,
      );
      expect(cards[i].border, name == active ? blue : line);
      final check = find.descendant(
        of: card,
        matching: find.byIcon(Icons.check_circle),
      );
      if (name == active) {
        expect(check.hitTestable(), findsOneWidget);
        expect(widget<Icon>(check).color, blue);
      } else {
        expect(check, findsNothing);
      }
    }
  }

  void remaining(
    String total,
    String text,
    double fraction, {
    bool over = false,
  }) {
    _gone(_dialog);
    _see('本月预算 ¥$total');
    _see(text);
    expect(widget<Text>(find.text(text)).style?.color, over ? orange : green);
    expect(_progress.hitTestable(), findsOneWidget);
    final bar = widget<LinearProgressIndicator>(_progress);
    expect(bar.value, closeTo(fraction, .000001));
    expect(bar.color, over ? orange : blue);
    expect(bar.semanticsLabel, '预算已用');
    expect(
      getRect(_progress).right,
      lessThanOrEqualTo(view.physicalSize.width),
    );
  }

  // 暂时让出测试的虚拟时间，实际文件 IO 完成后再检查界面。
  Future<void> waitFor(String label, {bool saved = false}) async {
    final clock = Stopwatch()..start();
    // 账本名也可能匹配弹层里的选项或草稿，成功必须等弹层退出。
    bool ready() =>
        (!saved ||
            (find.text(_picker).evaluate().isEmpty &&
                find.text(_dialog).evaluate().isEmpty)) &&
        find.text(label).hitTestable().evaluate().length == 1;
    while (!ready() && clock.elapsed < const Duration(seconds: 5)) {
      await runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await pumpAndSettle();
    }
    _see(label);
  }

  Future<LedgerStore> disk({Future<void> Function(LedgerStore)? seed}) async {
    final dir = Directory.systemTemp.createTempSync('books-uat-');
    addTearDown(() => dir.delete(recursive: true));
    return (await runAsync(() async {
      final store = await LedgerStore.open(dir);
      await seed?.call(store);
      return store;
    }))!;
  }

  Future<LedgerStore> readBack(LedgerStore s) async =>
      (await runAsync(() => LedgerStore.open(s.directory!)))!;
}

// DateTime.now 不随 pump 前移。仅平移合成账本的相对建账日，不通知 store，
// 观察原页面能否由 resumed 触发重算。此处没有改动设备时钟或等待真实午夜。
class _AgeFixture extends Book {
  _AgeFixture(Book source)
    : super(
        id: source.id,
        name: source.name,
        created: source.created,
        categories: source.categories,
        rows: source.rows,
      );
  int daysAgo = 0;
  @override
  DateTime get created {
    final d = super.created;
    return DateTime(d.year, d.month, d.day - daysAgo);
  }
}

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );

  testWidgets('E01 首次进入设置显示本地空账本和默认子分类数', (t) async {
    await t.start(LedgerStore.memory(), settings: false);
    await t.tapLabel('设置');
    t.settingsFor(_family);
    _see('本地存储');
    _see('1 天');
    t.summary('总账单', '0 笔');
    t.summary('子分类数', '144 项');
    t.summary(_budget, '未设置 ›');
  });

  testWidgets('E02 概览点旅行账本名进入设置并选中对应底栏', (t) async {
    final s = LedgerStore.memory();
    await s.create('旅行');
    await t.start(s, settings: false);
    t.overviewFor('旅行');
    await t.tapLabel('旅行');
    t.settingsFor('旅行');
    _gone(_family);
    await t.click(find.byType(BackButton));
    t.overviewFor('旅行');
  });

  testWidgets('E05 账龄从前天建账起算且总笔数含补记和收入', (t) async {
    final d = DateTime.now();
    final s = LedgerStore.memory(now: DateTime(d.year, d.month, d.day - 2, 23));
    await s.addRow(1000, date: DateTime(d.year, d.month - 2, 1));
    await s.addRow(2000);
    await s.addRow(3000, name: '工资收入');
    await t.start(s);
    _see('3 天');
    t.summary('总账单', '3 笔');
  });

  testWidgets('E06 模拟相对建账日跨天后恢复前台刷新设置账龄', (t) async {
    final s = LedgerStore.memory();
    final book = _AgeFixture(s.book);
    await s.replace(book, expected: s.book);
    await t.start(s);
    _see('1 天');
    t.summary('总账单', '0 笔');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    book.daysAgo = 1;
    _see('1 天');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    t.settingsFor(_family);
    _gone('1 天');
    _see('2 天');
    t.summary('总账单', '0 笔');
  });

  testWidgets('E07 创建日在未来时账龄保底一天', (t) async {
    final d = DateTime.now();
    await t.start(
      LedgerStore.memory(now: DateTime(d.year, d.month, d.day + 3)),
    );
    _see('1 天');
  });

  for (final (id, from, back) in [('E08', '明细', '箭头'), ('E09', '统计', '系统返回')]) {
    testWidgets('$id 从$from进设置用$back回到当前账本概览', (t) async {
      final s = LedgerStore.memory();
      await s.create('旅行');
      await t.start(s, settings: false);
      await t.tapLabel(from);
      _see(from == '明细' ? '账单明细' : '统计分析');
      await t.tapLabel('设置');
      t.settingsFor('旅行');
      if (back == '箭头') {
        await t.click(find.byType(BackButton));
      } else {
        await t.systemBack();
      }
      t.overviewFor('旅行');
      expect(t.binding.lifecycleState, AppLifecycleState.resumed);
    });
  }

  testWidgets('E10 总账单可打开按创建顺序排列的账本面板', (t) async {
    await t.start(await _pair());
    await t.tapLabel('总账单');
    t.books({_family: 2, '旅行': 1}, _family);
    expect(
      t.widget<TextField>(_field.hitTestable()).decoration?.hintText,
      '输入新账本名称',
    );
    expect(find.text('输入新账本名称'), findsOneWidget);
    t.fieldIs('');
    _see('新建');
    expect(
      t.getTopLeft(_field).dy,
      greaterThan(t.getBottomLeft(find.text('旅行')).dy),
    );
  });

  testWidgets('E11 重选家庭账本收起面板且笔数和勾选不变', (t) async {
    final s = await _pair();
    await t.start(s);
    await t.tapLabel(_family);
    await t.click(_inSheet(find.text(_family)));
    t.settingsFor(_family);
    t.summary('总账单', '2 笔');
    await t.tapLabel(_family);
    t.books({_family: 2, '旅行': 1}, _family);
    expect(s.books.where((b) => b.name == _family), hasLength(1));
  });

  testWidgets('E12 切换后笔数分类预算和面板勾选都属于旅行', (t) async {
    await t.start(await _pair());
    await t.steps([_family, '旅行']);
    t.settingsFor('旅行');
    t.summary('总账单', '1 笔');
    t.summary('子分类数', '145 项');
    t.summary(_budget, '¥800 ›');
    await t.tapLabel('旅行');
    t.books({_family: 2, '旅行': 1}, '旅行');
  });

  testWidgets('E13 切换后概览只汇总当前账本的支出预算和近期流水', (t) async {
    final s = LedgerStore.memory();
    await s.addRow(5000);
    await s.create('旅行');
    await s.addRow(2000, name: '地铁');
    await s.setBudget(10000);
    await s.selectFirst();
    await t.start(s);
    await t.steps([_family, '旅行', '概览']);
    t.overviewFor('旅行');
    _see('1 笔 ›');
    final spend = find
        .ancestor(
          of: find.textContaining('月累计支出'),
          matching: find.byType(Column),
        )
        .first;
    expect(
      find.descendant(of: spend, matching: find.text('¥20.00')).hitTestable(),
      findsOneWidget,
    );
    t.remaining('100', '剩余 ¥80.00', .2);
    _see('地铁');
    final row = find.byKey(ValueKey(s.book.rows.single.id));
    expect(
      find.descendant(of: row, matching: find.text('¥20.00')).hitTestable(),
      findsNWidgets(2),
    );
    _gone('早餐');
    _gone('¥50.00');
  });

  testWidgets('E14 切账清空明细的收支分类月份和搜索条件', (t) async {
    final s = LedgerStore.memory();
    await s.addRow(500, note: '豆浆');
    await s.create('旅行');
    await s.addRow(30000, name: '工资收入', date: _previousMonth);
    await s.selectFirst();
    await t.start(s, settings: false);
    await t.steps(['明细', '支出']);
    await chooseBillPeriod(t, '本月');
    await showBillFilters(t);
    await t.tapLabel('一日三餐');
    await t.enterText(billSearch.hitTestable(), '豆浆');
    await t.pumpAndSettle();
    for (final label in ['支出', '一日三餐', '本月至今']) {
      t.selected(label);
    }
    final month = monthToDate(DateTime.now());
    expectBillPeriod(month.days == 1 ? isoDay(month.start) : month.label, 1);
    expect(t.widget<TextField>(billSearch).controller!.text, '豆浆');
    _see('早餐');
    await t.steps(['设置', _family, '旅行', '明细']);
    _see('全部日期');
    expectBillPeriod('全部日期', 1);
    t.selected('全部');
    expect(t.widget<TextField>(billSearch).controller!.text, isEmpty);
    await showBillFilters(t);
    t.selected('全部分类');
    _gone('重置筛选');
    _see('工资收入');
    _seeBillSummary('共 1 笔 · 支出 ¥0.00 · 收入 +¥300.00');
    _gone('早餐');
  });

  testWidgets('E15 切账后统计不继承上本一日三餐的二级筛选', (t) async {
    final s = LedgerStore.memory();
    await s.addRow(500);
    await s.addRow(300, name: '地铁');
    await s.create('旅行');
    await s.addRow(2500, name: '电影');
    await s.selectFirst();
    await t.start(s, settings: false);
    await t.steps(['统计', '二级分类统计', '一日三餐']);
    t.selected('一日三餐');
    _see('共 1 个子类');
    _see('早餐');
    _gone('地铁');
    await t.steps(['设置', _family, '旅行', '统计']);
    t.selected('支出结构');
    _see('期间总支出');
    expect(
      find
          .descendant(
            of: find
                .ancestor(
                  of: find.text('期间总支出'),
                  matching: find.byType(InkWell),
                )
                .first,
            matching: find.text('¥25.00'),
          )
          .hitTestable(),
      findsOneWidget,
    );
    _see('休闲娱乐');
    _gone('一日三餐');
    await t.tapLabel('二级分类统计');
    t.selected('全部二级');
    _see('电影');
    _gone('早餐');
  });

  testWidgets('E16 切账后记早餐归入旅行且原账本团建和空流水保留', (t) async {
    final s = LedgerStore.memory();
    await s.addTeam();
    await s.create('旅行');
    await s.selectFirst();
    await t.start(s);
    await t.steps([_family, '旅行', '记一笔', '一日三餐 · 4']);
    _gone('团建');
    await t.click(
      find.descendant(of: find.byType(GridView), matching: find.text('早餐')),
    );
    await t.steps(['2', '保存', '返回', '明细', '早餐']);
    _see('账单详情');
    _see('一日三餐 / 早餐');
    _see('¥2.00');
    t.summary('所属账本', '旅行');
    await t.click(find.byType(BackButton));
    await t.steps(['设置', '旅行', _family]);
    t.settingsFor(_family);
    t.summary('总账单', '0 笔');
    await t.tapLabel('分类与图标管理');
    _see('团建');
    expect(s.book.rows, isEmpty);
    expect(s.books.last.rows.single.cents, 200);
    await t.pump(const Duration(seconds: 2));
  });

  _creationTests();
  _budgetTests();
  _storageTests();
}

void _creationTests() {
  testWidgets('E19 从家庭账本新建项目收支后卡片显示零笔', (t) async {
    final s = LedgerStore.memory();
    await t.start(s);
    await t.tapLabel(_family);
    await t.input('项目收支');
    await t.tapLabel('新建');
    t.settingsFor('项目收支');
    t.summary('总账单', '0 笔');
    expect(s.book.rows, isEmpty);
    await t.tapLabel('项目收支');
    t.books({_family: 0, '项目收支': 0}, '项目收支');
  });

  testWidgets('E21 定制账本新建周末恢复预置分类且不改原账本', (t) async {
    final s = LedgerStore.memory();
    await s.addRow(880);
    await s.setBudget(200000);
    final breakfast = s.book.cat('group0.0');
    final living = s.book.cat('group1');
    await s.setCategories([
      living,
      for (final c in s.book.categories.where((c) => c != living))
        if (c == breakfast)
          Category.fromJson({...c.toJson(), 'name': '早饭', 'icon': 'group2.1'})
        else
          c,
    ]);
    final before = s.book.toJson();
    await t.start(s);
    await t.tapLabel(_family);
    await t.input('周末');
    await t.tapLabel('新建');
    t.settingsFor('周末');
    _see('1 天');
    t.summary('总账单', '0 笔');
    t.summary('子分类数', '144 项');
    t.summary(_budget, '未设置 ›');

    Future<void> checkCategories(String first, String meal, String icon) async {
      await t.tapLabel('分类与图标管理');
      final titles = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Text),
      );
      expect(t.widget<Text>(titles.first).data, first);
      await t.reveal(find.text(meal));
      final row = find
          .ancestor(of: find.text(meal), matching: find.byType(Row))
          .first;
      final image = find.descendant(of: row, matching: find.byType(CatIcon));
      expect(t.widget<CatIcon>(image).code, icon);
      _gone(meal == '早餐' ? '早饭' : '早餐');
      await t.click(find.byType(BackButton));
    }

    await checkCategories('一日三餐', '早餐', 'group0.0');
    await t.steps(['周末', _family]);
    t.settingsFor(_family);
    t.summary(_budget, '¥2,000 ›');
    t.summary('总账单', '1 笔');
    await checkCategories('生活开支', '早饭', 'group2.1');
    await t.tapLabel('明细');
    _seeBillSummary('共 1 笔 · 支出 ¥8.80');
    _see('早饭');
    expect(s.book.toJson(), before);
  });

  testWidgets('E22 粘贴名称并用键盘完成只移除首尾空格', (t) async {
    await t.start(LedgerStore.memory());
    await t.tapLabel(_family);
    await t.paste('  周末 出行  ');
    t.fieldIs('  周末 出行  ');
    await t.done();
    t.settingsFor('周末 出行');
    await t.tapLabel('周末 出行');
    t.books({_family: 0, '周末 出行': 0}, '周末 出行');
  });

  for (final (label, input) in [('空名称', ''), ('纯空格', '   ')]) {
    testWidgets('E23 新建账本拒绝$label并保留原选中项', (t) async {
      final s = LedgerStore.memory();
      await t.start(s);
      await t.tapLabel(_family);
      await t.input(input);
      await t.tapLabel('新建');
      _see('请检查账本名称和月预算');
      t.books({_family: 0}, _family);
      expect(s.books.single.name, _family);
    });
  }

  testWidgets('E25 拒绝忽略大小写的重名后改名重试成功', (t) async {
    final s = LedgerStore.memory();
    await s.create('Trip');
    await s.selectFirst();
    await t.start(s);
    await t.tapLabel(_family);
    await t.input(' trip ');
    await t.tapLabel('新建');
    _see('该账本名称已存在');
    t.books({_family: 0, 'Trip': 0}, _family);
    expect(s.book.name, _family);
    await t.input('Trip 2');
    await t.tapLabel('新建');
    t.settingsFor('Trip 2');
    await t.tapLabel('Trip 2');
    t.books({_family: 0, 'Trip': 0, 'Trip 2': 0}, 'Trip 2');
  });

  for (final (id, extra, name) in [
    ('E26', '', '窄屏长名在两处单行省略而面板完整显示'),
    ('E27', '乙', '粘贴超长账本名只保留前二十四个字'),
  ]) {
    testWidgets('$id $name', (t) async {
      final s = LedgerStore.memory();
      final title = '甲' * 24;
      await t.start(s, size: const Size(320, 640));
      await t.tapLabel(_family);
      await t.paste('$title$extra');
      t.fieldIs(title);
      await t.tapLabel('新建');
      t.settingsFor(title);
      void truncated() {
        final text = t.widget<Text>(find.text(title));
        expect(text.maxLines, 1);
        expect(text.overflow, TextOverflow.ellipsis);
        expect(
          t.renderObject<RenderParagraph>(find.text(title)).didExceedMaxLines,
          isTrue,
        );
      }

      truncated();
      await t.tapLabel('概览');
      t.overviewFor(title);
      truncated();
      await t.tapLabel(title);
      await t.tapLabel(title);
      t.books({_family: 0, title: 0}, title);
      expect(
        t
            .renderObject<RenderParagraph>(_inSheet(find.text(title)))
            .didExceedMaxLines,
        isFalse,
      );
      expect(_inSheet(find.textContaining('乙')), findsNothing);
      expect(s.book.name, title);
    });
  }

  for (final method in ['关闭', '下拉', '遮罩', '系统返回']) {
    testWidgets('E28 用$method放弃新建后草稿清空且未切账', (t) async {
      final s = LedgerStore.memory();
      await t.start(s);
      await t.tapLabel(_family);
      await t.input('临时');
      await t.dismissBy(method);
      t.settingsFor(_family);
      await t.tapLabel(_family);
      t.books({_family: 0}, _family);
      t.fieldIs('');
      _gone('临时');
      expect(s.books.single.name, _family);
    });
  }

  testWidgets('E29 输入临时后改点已有账本只切换不创建', (t) async {
    final s = await _pair();
    await t.start(s);
    await t.tapLabel(_family);
    await t.input('临时');
    await t.tapLabel('旅行');
    t.settingsFor('旅行');
    await t.tapLabel('旅行');
    t.books({_family: 2, '旅行': 1}, '旅行');
    _gone('临时');
    t.fieldIs('');
    expect(s.books, hasLength(2));
  });

  testWidgets('E31 窄屏长列表滚到底用模拟键盘新建并逐本切回', (t) async {
    final s = LedgerStore.memory();
    for (int i = 2; i <= 10; i++) {
      await s.create('账本$i');
    }
    final originals = s.books.map((book) => book.name).toList();
    await t.start(s, size: const Size(320, 568));
    await t.tapLabel('账本10');
    expect(_field.hitTestable(), findsNothing);
    await t.drag(find.text(_picker), const Offset(0, -900));
    await t.pumpAndSettle();
    await t.click(_field);
    expect(t.testTextInput.isVisible, isTrue);
    t.view.viewInsets = const FakeViewPadding(bottom: 260);
    await t.pumpAndSettle();
    await t.input('第十一本');
    await t.reveal(find.text('新建'));
    expect(t.getBottomLeft(_field).dy, lessThanOrEqualTo(308));
    expect(t.getBottomLeft(find.text('新建')).dy, lessThanOrEqualTo(308));
    await t.tapLabel('新建');
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    t.settingsFor('第十一本');
    expect(s.books.map((b) => b.name), [...originals, '第十一本']);
    for (final name in originals) {
      await t.tapLabel('总账单');
      await t.click(_inSheet(find.text(name)));
      t.settingsFor(name);
    }
  });
}

// 与账龄用例相同，模拟跨月时移动合成流水相对于今天的日期。
class _ExpenseFixture extends Tx {
  _ExpenseFixture()
    : super(
        id: 'month',
        categoryId: 'group0.0',
        income: false,
        cents: 50000,
        date: DateTime.now(),
      );
  bool previous = false;
  @override
  DateTime get date => previous ? _previousMonth : super.date;
}

void _budgetTests() {
  testWidgets('E34 首次设置预算居中展示空金额和全部操作', (t) async {
    await t.start(LedgerStore.memory());
    t.summary(_budget, '未设置 ›');
    await t.tapLabel(_budget);
    final panel = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(Panel),
    );
    expect(t.getCenter(panel).dx, closeTo(195, 1));
    expect(t.getCenter(panel).dy, closeTo(422, 1));
    for (final text in [_dialog, '¥6,000', '¥10,000', '¥15,000', '取消', _save]) {
      _see(text);
    }
    t.fieldIs('');
    expect(
      t.widget<TextField>(_field.hitTestable()).decoration!.labelText,
      '每月预算金额（元）',
    );
  });

  testWidgets('E35 概览首次保存一百元后进度为空且设置同步', (t) async {
    final s = LedgerStore.memory();
    await t.start(s, settings: false);
    await t.tapLabel('设置月度预算');
    _see(_dialog);
    t.fieldIs('');
    await t.input('100');
    await t.tapLabel(_save);
    t.remaining('100', '剩余 ¥100.00', 0);
    await t.tapLabel('设置');
    t.summary(_budget, '¥100 ›');
    expect(s.book.budget, 10000);
  });

  testWidgets('E36 点概览预算进度回填原值并按分重算剩余', (t) async {
    final s = LedgerStore.memory();
    await s.setBudget(100000);
    await s.addRow(2000);
    await t.start(s, settings: false);
    t.remaining('1,000', '剩余 ¥980.00', .02);
    await t.click(_progress);
    _see(_dialog);
    t.fieldIs('1000.00');
    await t.input('250.05');
    await t.tapLabel(_save);
    t.remaining('250.05', '剩余 ¥230.05', 2000 / 25005);
    expect(s.book.budget, 25005);
  });

  testWidgets('E37 小屏选择六千元后设置和重开预算框都显示新值', (t) async {
    final s = LedgerStore.memory();
    await t.start(s, size: const Size(320, 640));
    await t.steps([_budget, '¥6,000', _save]);
    t.summary(_budget, '¥6,000 ›');
    expect(s.book.budget, 600000);
    await t.tapLabel(_budget);
    t.fieldIs('6000.00');
  });

  testWidgets('E38 快捷一万元替换错误输入同时清除报错', (t) async {
    await t.start(LedgerStore.memory());
    await t.tapLabel(_budget);
    await t.input('99');
    await t.tapLabel(_save);
    _see(_invalid);
    await t.tapLabel('¥10,000');
    t.fieldIs('10000');
    _gone(_invalid);
    await t.tapLabel(_save);
    _gone(_dialog);
    t.summary(_budget, '¥10,000 ›');
  });

  testWidgets('E39 连选快捷金额保存最后一次且重开回填两位小数', (t) async {
    final s = LedgerStore.memory();
    await s.setBudget(600000);
    await t.start(s);
    await t.steps([_budget, '¥10,000']);
    t.fieldIs('10000');
    await t.tapLabel('¥15,000');
    t.fieldIs('15000');
    await t.tapLabel(_save);
    t.summary(_budget, '¥15,000 ›');
    await t.tapLabel(_budget);
    t.fieldIs('15000.00');
    expect(s.book.budget, 1500000);
  });

  for (final (id, label, input, cents, display, reopened) in [
    (
      'E40',
      '粘贴带首尾空格和前导零的预算由键盘完成提交',
      ' 00100.5  ',
      10050,
      '¥100.50 ›',
      '100.50',
    ),
    ('E41', '只输末尾小数点按整数保存', '100.', 10000, '¥100 ›', '100.00'),
    (
      'E42',
      '最高预算保存和回填不丢位',
      '999999999.99',
      99999999999,
      '¥999,999,999.99 ›',
      '999999999.99',
    ),
  ]) {
    testWidgets('$id $label', (t) async {
      final s = LedgerStore.memory();
      await t.start(s);
      await t.tapLabel(_budget);
      if (id == 'E40') {
        await t.paste(input);
        t.fieldIs(input);
        await t.done();
      } else {
        await t.input(input);
        await t.tapLabel(_save);
      }
      _gone(_dialog);
      t.summary(_budget, display);
      expect(
        t.renderObject<RenderParagraph>(find.text(display)).didExceedMaxLines,
        isFalse,
      );
      expect(s.book.budget, cents);
      await t.tapLabel(_budget);
      t.fieldIs(reopened);
    });
  }

  testWidgets('E43 和 E44 项目收支拒绝九十九元后原框纠正为两位小数', (t) async {
    final s = LedgerStore.memory();
    await s.create('项目收支');
    await t.start(s);
    t.summary(_budget, '未设置 ›');
    await t.tapLabel(_budget);
    await t.input('99');
    await t.tapLabel(_save);
    _see(_invalid);
    t.fieldIs('99');
    expect(s.book.budget, 0);
    await t.input('1280.55');
    await t.tapLabel(_save);
    t.settingsFor('项目收支');
    t.summary(_budget, '¥1,280.55 ›');
    expect(s.book.budget, 128055);
  });

  for (final (id, label, inputs) in [
    ('E45', '低于下限一分保留无效输入', ['99.99']),
    ('E46', '空白或零不能清除已有预算', ['', '   ', '0', '0.00']),
    ('E47', '十位整数含前导零均无效', ['1000000000', '0000000100']),
    (
      'E48',
      '多余小数和非法符号均无效',
      ['100.001', '100..1', '-100', '+100', '1,000', '¥100', '1e3', '1 00'],
    ),
  ]) {
    testWidgets('$id $label且取消后仍回填原金额', (t) async {
      final s = LedgerStore.memory();
      final original = id == 'E45' ? 600000 : 80000;
      final display = id == 'E45' ? '¥6,000 ›' : '¥800 ›';
      final value = id == 'E45' ? '6000.00' : '800.00';
      await s.setBudget(original);
      await t.start(s);
      await t.tapLabel(_budget);
      for (final input in inputs) {
        t.fieldIs(value);
        if (id == 'E47' || id == 'E48') {
          await t.paste(input);
        } else {
          await t.input(input);
        }
        await t.tapLabel(_save);
        _see(_dialog);
        // 光标手柄可能截获文字中点的点击。校验实际报错内容、两端位置和截断。
        final error = find.text(_invalid);
        expect(error, findsOneWidget, reason: '输入「$input」后应在原框报错');
        expect(
          t.renderObject<RenderParagraph>(error).didExceedMaxLines,
          isFalse,
        );
        final area = t.getRect(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.byType(Panel),
          ),
        );
        expect(area.contains(t.getTopLeft(error)), isTrue);
        expect(area.contains(t.getBottomRight(error)), isTrue);
        expect(
          find.descendant(of: _field.hitTestable(), matching: error),
          findsOneWidget,
        );
        t.fieldIs(input);
        expect(s.book.budget, original, reason: '不应保存「$input」');
        await t.tapLabel('取消');
        t.summary(_budget, display);
        await t.tapLabel(_budget);
        _gone(_invalid);
        t.fieldIs(value);
      }
    });
  }

  testWidgets('E50 键盘提交一元后提示下限且预算未设置', (t) async {
    final s = LedgerStore.memory();
    await t.start(s);
    await t.tapLabel(_budget);
    await t.input('1');
    await t.done();
    _see(_dialog);
    _see(_invalid);
    t.fieldIs('1');
    expect(s.book.budget, 0);
    await t.tapLabel('取消');
    t.summary(_budget, '未设置 ›');
  });

  testWidgets('E51 首次设置选快捷金额后取消重开仍空白', (t) async {
    final s = LedgerStore.memory();
    await t.start(s);
    await t.steps([_budget, '¥6,000']);
    t.fieldIs('6000');
    await t.tapLabel('取消');
    t.summary(_budget, '未设置 ›');
    expect(s.book.budget, 0);
    await t.tapLabel(_budget);
    t.fieldIs('');
  });

  for (final method in ['关闭', '遮罩', '系统返回']) {
    testWidgets('E52 用$method退出预算修改只关弹窗并丢弃草稿', (t) async {
      final s = LedgerStore.memory();
      await s.setBudget(600000);
      await t.start(s);
      await t.tapLabel(_budget);
      await t.input('1200');
      await t.dismissBy(method);
      _gone(_dialog);
      t.settingsFor(_family);
      t.summary(_budget, '¥6,000 ›');
      await t.tapLabel(_budget);
      t.fieldIs('6000.00');
      expect(s.book.budget, 600000);
    });
  }

  testWidgets('E53 小屏模拟键盘占位仍能滚动读错纠正保存并使用底栏', (t) async {
    // 默认测试字体 Ahem 将数字、空格也按全角计算。Windows 上使用
    // 本机 Noto Sans SC 验证中英混排宽度，不安装字体、不修改产品主题。
    final systemRoot = Platform.environment['SystemRoot'];
    final font = File('$systemRoot/Fonts/NotoSansSC-VF.ttf');
    if (Platform.isWindows && font.existsSync()) {
      await t.runAsync(() async {
        final bytes = await font.readAsBytes();
        await (FontLoader(
          'Roboto',
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      });
    }
    final s = LedgerStore.memory();
    await t.start(s, size: const Size(320, 568));
    await t.tapLabel(_budget);
    await t.click(_field);
    expect(t.testTextInput.isVisible, isTrue);
    t.view.viewInsets = const FakeViewPadding(bottom: 280);
    await t.pumpAndSettle();
    await t.input('1');
    await t.tapLabel(_save);
    final error = find.text(_invalid);
    await t.reveal(error);
    final clipped = t.renderObject<RenderParagraph>(error).didExceedMaxLines;
    expect(t.getTopLeft(error).dy, greaterThanOrEqualTo(0));
    expect(t.getBottomLeft(error).dy, lessThanOrEqualTo(288));
    await t.drag(find.text('¥6,000'), const Offset(0, -140));
    await t.pumpAndSettle();
    for (final label in ['取消', _save]) {
      _see(label);
      expect(t.getBottomLeft(find.text(label)).dy, lessThanOrEqualTo(288));
    }
    await t.input('100');
    await t.tapLabel(_save);
    _gone(_dialog);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    t.settingsFor(_family);
    t.summary(_budget, '¥100 ›');
    await t.tapLabel('概览');
    t.remaining('100', '剩余 ¥100.00', 0);
    expect(clipped, isFalse, reason: '小屏错误提示需完整可读');
  });

  for (final (id, label, spent, text, fraction) in [
    ('E54', '只扣本月支出排除收入和上月底支出', 2500, '剩余 ¥75.00', .25),
    ('E55', '用完预算显示绿色零余额和蓝色满格', 10000, '剩余 ¥0.00', 1.0),
    ('E56', '超支一分显示橙色且进度封顶', 10001, '超出 ¥0.01', 1.0),
  ]) {
    testWidgets('$id $label', (t) async {
      final s = LedgerStore.memory();
      if (id == 'E54') {
        await s.addRow(30000, name: '工资收入');
        await s.addRow(4000, date: _previousMonth);
      }
      await s.addRow(spent);
      await t.start(s);
      await t.tapLabel(_budget);
      await t.input('100');
      await t.steps([_save, '概览']);
      t.remaining('100', text, fraction, over: id == 'E56');
    });
  }

  testWidgets('E57 明细改账从超支变为剩余八十元和五分之一进度', (t) async {
    final s = LedgerStore.memory();
    await s.setBudget(10000);
    await s.addRow(12000);
    await t.start(s, settings: false);
    t.remaining('100', '超出 ¥20.00', 1, over: true);
    await t.steps(['明细', '早餐', '编辑这笔', '2', '0', '保存', '返回']);
    _see('账单详情');
    _see('¥20.00');
    expect(s.book.rows.single.cents, 2000);
    await t.click(find.byType(BackButton));
    await t.tapLabel('概览');
    expect(find.textContaining('超出'), findsNothing);
    t.remaining('100', '剩余 ¥80.00', .2);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('E58 确认删除唯一支出后保留预算且进度清零', (t) async {
    final s = LedgerStore.memory();
    await s.setBudget(10000);
    await s.addRow(2000);
    await t.start(s, settings: false);
    t.remaining('100', '剩余 ¥80.00', .2);
    await t.steps(['明细', '早餐', '删除账单']);
    _see('删除这笔支出？');
    await t.steps(['确认删除', '概览']);
    _see('这个账本还没有记录');
    t.remaining('100', '剩余 ¥100.00', 0);
    expect(s.book.rows, isEmpty);
    expect(s.book.budget, 10000);
  });

  testWidgets('E59 模拟跨月后回到概览沿用预算并清零已用进度', (t) async {
    final s = LedgerStore.memory(now: _previousMonth);
    final row = _ExpenseFixture();
    await s.save(row);
    await t.start(s);
    await t.tapLabel(_budget);
    await t.input('800');
    await t.steps([_save, '概览']);
    t.remaining('800', '剩余 ¥300.00', .625);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    row.previous = true;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    t.remaining('800', '剩余 ¥800.00', 0);
    _see('0 笔 ›');
    _see('早餐');
    await t.tapLabel('设置');
    t.summary(_budget, '¥800 ›');
    t.summary('总账单', '1 笔');
  });
}

void _storageTests() {
  for (final (id, label) in [('E193', '新账本名称'), ('E194', '快捷预算')]) {
    testWidgets('$id 未提交$label就卸载页面再从主文件重开不保留草稿', (t) async {
      final s = await t.disk(
        seed: (s) async {
          if (id == 'E194') await s.setBudget(600000);
        },
      );
      final before = s.book.toJson();
      await t.start(s);
      if (id == 'E193') {
        await t.tapLabel(_family);
        await t.input('临时');
        t.fieldIs('临时');
      } else {
        t.summary(_budget, '¥6,000 ›');
        await t.steps([_budget, '¥15,000']);
        t.fieldIs('15000');
      }
      // 模拟未按取消或保存就退出，重建应用和实际存储，不杀设备进程。
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
      final restarted = await t.readBack(s);
      expect(restarted.books.single.toJson(), before);
      await t.start(restarted);
      t.settingsFor(_family);
      if (id == 'E193') {
        await t.tapLabel(_family);
        t.books({_family: 0}, _family);
        t.fieldIs('');
        _gone('临时');
      } else {
        t.summary(_budget, '¥6,000 ›');
        await t.tapLabel(_budget);
        t.fieldIs('6000.00');
        expect(restarted.book.budget, 600000);
      }
    });
  }

  testWidgets('E196 预算写盘未完成时连点保存只关闭一次并能重开', (t) async {
    final s = await t.disk(seed: (s) => s.setBudget(600000));
    await t.start(s);
    final root = ModalRoute.of(t.element(find.text('账本与设置')))!;
    expect(root.isCurrent, isTrue);
    int writes = 0;
    s.addListener(() => writes++);
    await t.tapLabel(_budget);
    t.fieldIs('6000.00');
    await t.input('8000');
    final button = find.text(_save).hitTestable();
    await t.tap(button);
    expect(s.book.budget, 600000);
    _see(_dialog);
    await t.tap(button);
    // 真实磁盘的回调与退出动画并行。逐帧给 IO 执行机会，避免在
    // 第二次写入返回前由 pumpAndSettle 一次跳完所有动画。
    final clock = Stopwatch()..start();
    while (find.text(_dialog).evaluate().isNotEmpty &&
        clock.elapsed < const Duration(seconds: 5)) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await t.pump(const Duration(milliseconds: 8));
    }
    await t.pumpAndSettle();
    _gone(_dialog);
    expect((await t.readBack(s)).book.budget, 800000);
    expect(writes, 1, reason: '写入未完成时连点保存，只应提交一次预算');
    expect(
      root.isCurrent,
      isTrue,
      reason:
          '保存后须仍停在设置页。预算成功写盘 $writes 次，原路由仍在栈中 ${root.isActive}，设置页标题数量 ${find.text('账本与设置').evaluate().length}',
    );
    t.settingsFor(_family);
    t.summary(_budget, '¥8,000 ›');
    await t.tapLabel(_budget);
    t.fieldIs('8000.00');
  });

  testWidgets('E30 首次实际写盘未完成时连点新建只提交一本采购', (t) async {
    final s = await t.disk();
    await t.start(s);
    await t.tapLabel(_family);
    await t.input('采购');
    final button = find.text('新建').hitTestable();
    // 两次点击都在异步文件写入返回前送达，随后才等待真实 IO 完成。
    await t.tap(button);
    expect(s.book.name, _family);
    _see(_picker);
    await t.tap(button);
    await t.pumpAndSettle();
    await t.waitFor('采购', saved: true);
    t.settingsFor('采购');
    await t.steps(['概览', '设置', '采购']);
    t.books({_family: 0, '采购': 0}, '采购');
    final after = await t.readBack(s);
    expect(after.book.name, '采购');
    expect(after.books.map((b) => b.name), [_family, '采购']);
  });

  for (final (id, action, result) in [
    ('E32', '新建失败保留名称和勾选', '备用'),
    ('E33', '切换失败保留原账本', '旅行'),
    ('E61', '预算写入失败保留九百元草稿', '¥900 ›'),
  ]) {
    testWidgets('$id $action，恢复写入后原地重试并核对落盘', (t) async {
      final s = await t.disk(
        seed: (s) async {
          if (id == 'E33') {
            await s.create('旅行');
            await s.selectFirst();
          }
          if (id == 'E61') await s.setBudget(80000);
        },
      );
      final original = s.book.toJson();
      final file = File('${s.directory!.path}/ledger.json');
      final before = file.readAsStringSync();
      // 用同名目录阻止原子写入临时文件，保留旧主文件供逐字节核对。
      final blocker = Directory('${file.path}.new')..createSync();
      await t.start(s);
      await t.tapLabel(id == 'E61' ? _budget : _family);
      if (id != 'E33') await t.input(id == 'E61' ? '900' : '备用');
      final submit = switch (id) {
        'E32' => '新建',
        'E33' => '旅行',
        _ => _save,
      };
      await t.tapLabel(submit);
      await t.waitFor(_ioError);
      expect(s.book.toJson(), original);
      expect(file.readAsStringSync(), before);
      if (id == 'E61') {
        _see(_dialog);
        t.fieldIs('900');
        expect(s.book.budget, 80000);
      } else if (id == 'E32') {
        t.books({_family: 0}, _family);
        t.fieldIs('备用');
      } else {
        t.books({_family: 0, '旅行': 0}, _family);
      }
      blocker.deleteSync();
      await t.tapLabel(submit);
      await t.waitFor(result, saved: true);
      _gone(_ioError);
      _gone(_dialog);
      final after = await t.readBack(s);
      if (id == 'E61') {
        t.settingsFor(_family);
        t.summary(_budget, result);
        expect(after.book.budget, 90000);
        await t.tapLabel(_budget);
        t.fieldIs('900.00');
      } else {
        t.settingsFor(result);
        await t.tapLabel(result);
        t.books({_family: 0, result: 0}, result);
        expect(after.books.map((b) => b.name), [_family, result]);
        expect(after.book.name, result);
      }
    });
  }
}
