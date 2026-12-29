// Flutter Widget 验收。按键、剪贴板通道、输入法、生命周期和视窗由测试环境模拟。
// 日期取应用使用的本地系统时间，推进测试帧不会修改 DateTime.now()。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bill_checks.dart';
import 'navigation.dart';

import 'package:shunshou_ledger/domain/backup.dart';
import 'package:shunshou_ledger/data/local/backup_files.dart';
import 'package:shunshou_ledger/presentation/bills/bills_page.dart';
import 'package:shunshou_ledger/presentation/bills/studio_bills.dart';
import 'package:shunshou_ledger/presentation/entry/entry_page.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/presentation/overview/overview_page.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/presentation/shared/ui.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  late WidgetTester t;
  late LedgerStore store;
  late DateTime today;
  const quick = ['今天', '昨天', '前天'];
  const compact = Size(360, 616);
  const defaults = [
    '早餐',
    '中餐',
    '晚餐',
    '日常用品',
    '买菜',
    '打车',
    '零食',
    '医疗',
    '地铁',
    '水果',
    '超市购物',
    '手机话费',
  ];
  const emptyMessage = '请先在分类管理中添加二级分类';
  const writeError = '操作失败，请检查文件和可用空间后重试';
  final page = find.byType(EntryPage);
  final dialog = find.byType(Dialog);
  final sheet = find.byType(BottomSheet);
  final amount = find.byKey(const ValueKey('entry-amount'));
  final note = find.byKey(const ValueKey('entry-note'));
  final backspace = find.byIcon(Icons.backspace_outlined);
  Finder under(Finder parent, Finder child) =>
      find.descendant(of: parent, matching: child);
  // 文本键与金额可能相同，只在 Text 上找键面，避免误点 EditableText。
  Finder label(String text) => find.byWidgetPredicate(
    (w) => w is Text && w.data == text,
    description: '文字「$text」',
  );
  final grid = under(page, find.byType(GridView));
  final cells = under(grid, find.byType(Panel));
  final queue = under(page, find.byKey(const ValueKey('entry-receipt')));
  final allReceipts = find.byKey(const ValueKey('all-receipts'));
  final header = under(
    page,
    find.byWidgetPredicate((w) => w is Panel && w.hero),
  );
  final strip = under(page, find.byType(Strip));
  final field = under(amount, find.byType(EditableText));
  final noteField = under(note, find.byType(EditableText));
  TextEditingController controller([Finder? editor]) =>
      t.widget<EditableText>(editor ?? field).controller;
  List<Tx> rows() => store.book.rows;
  Category category(String name) =>
      store.book.categories.singleWhere((c) => c.name == name);
  DateTime ago(int n) => DateTime(today.year, today.month, today.day - n);
  String md(DateTime d) => '${two(d.month)}/${two(d.day)}';
  DateTime lastMonth() =>
      DateTime(today.year, today.month - 1, 8, 12, 34, 56, 123, 456);
  Tx bill(
    String name,
    int cents, {
    DateTime? date,
    String note = '',
    String? id,
  }) {
    final c = category(name);
    return Tx(
      id: id ?? uid(),
      categoryId: c.id,
      income: c.income,
      cents: cents,
      date: date ?? today,
      note: note,
    );
  }

  Future<void> seed(
    String name,
    int cents, {
    DateTime? date,
    String note = '',
  }) => store.save(bill(name, cents, date: date, note: note));
  Future<void> setRows(List<Tx> list) =>
      store.replace(store.book.copyWith(rows: list), expected: store.book);
  void checkBill(
    Tx row,
    String name,
    int cents, {
    DateTime? date,
    String note = '',
  }) {
    final c = category(name);
    expect(
      (row.categoryId, row.income, row.cents, day(row.date), row.note),
      (c.id, c.income, cents, date ?? today, note),
    );
  }

  Future<void> hit(Finder target) async {
    expect(target.hitTestable(), findsOneWidget);
    await t.tap(target.hitTestable());
    await t.pumpAndSettle();
  }

  Future<void> tap(String text, {Finder? inView}) =>
      hit(inView == null ? label(text) : under(inView, label(text)));
  Future<void> back() async {
    await systemBack();
    await t.pumpAndSettle();
  }

  Future<void> launch() async {
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
  }

  Future<void> detail(Tx row) async {
    final name = store.book.cat(row.categoryId).name;
    await tap(name, inView: find.byKey(ValueKey(row.id)));
    expect(find.byType(DetailPage), findsOneWidget);
  }

  Future<void> fromEntryToBills() async {
    await hit(find.byType(RoundBack));
    await tap('明细');
    expect(find.byType(BillsPage), findsOneWidget);
  }

  Future<void> showSaved() async {
    await fromEntryToBills();
    await detail(rows().single);
  }

  void scenario(
    String title,
    Future<void> Function() body, {
    String? via = '记一笔',
    Future<void> Function()? prepare,
    Size size = const Size(480, 920),
    bool disk = false,
    bool semantics = false,
    TargetPlatform platform = TargetPlatform.android,
  }) {
    testWidgets(
      title,
      (tester) async {
        t = tester;
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = size;
        addTearDown(t.view.reset);
        today = day(DateTime.now());
        if (disk) {
          final dir = Directory.systemTemp.createTempSync('record-test-');
          addTearDown(() => dir.deleteSync(recursive: true));
          store = (await t.runAsync(() => LedgerStore.open(dir)))!;
        } else {
          store = LedgerStore.memory();
        }
        await prepare?.call();
        await launch();
        if (via == '编辑这笔' || via == '再记一笔') {
          await tap('明细');
          await detail(rows().single);
        }
        if (via != null) {
          await tap(via);
          expect(page, findsOneWidget);
        }
        try {
          await body();
        } finally {
          // 让本页短提示自行移除，卸载应用以释放跨日定时器。
          await t.pump(const Duration(seconds: 2));
          await t.pumpWidget(const SizedBox.shrink());
        }
      },
      variant: TargetPlatformVariant.only(platform),
      semanticsEnabled: semantics,
    );
  }

  Future<void> type(String text) async {
    await t.enterText(amount, text);
    await t.pumpAndSettle();
  }

  Future<void> keys(String sequence) async {
    for (final key in sequence.split('')) {
      final target = key == '<' ? backspace : label(key == '-' ? '−' : key);
      await t.tap(target.hitTestable());
      await t.pump();
    }
    await t.pumpAndSettle();
  }

  Future<void> save(String sequence) async {
    await keys(sequence);
    await tap('保存');
  }

  void value(String text, [String? action]) {
    expect(controller().text, text);
    if (action != null) expect(label(action).hitTestable(), findsOneWidget);
  }

  void blank() {
    value('', '返回');
    expect(under(amount, label('0.00')), findsOneWidget);
  }

  Future<void> select(int start, [int? end]) async {
    controller().selection = TextSelection(
      baseOffset: start,
      extentOffset: end ?? start,
    );
    await t.pumpAndSettle();
  }

  Future<void> addNote(String text, {bool edit = false}) async {
    await tap(edit ? '已备注' : '备注');
    await t.enterText(note, text);
    await tap('完成', inView: dialog);
    expect(dialog, findsNothing);
  }

  Future<void> checkNote(String text) async {
    await tap('已备注');
    expect(controller(noteField).text, text);
    await hit(find.byTooltip('关闭'));
  }

  bool active(String text) => t
      .widget<Pill>(find.ancestor(of: label(text), matching: find.byType(Pill)))
      .active;
  void checkDate(DateTime date) {
    expect(label(md(date)).hitTestable(), findsOneWidget);
    for (final (i, name) in quick.indexed) {
      final button = find.ancestor(
        of: label(name),
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.selected != null,
        ),
      );
      expect(
        t.widget<Semantics>(button).properties.selected,
        date == ago(i),
        reason: name,
      );
    }
  }

  List<String> names() => t
      .widgetList<Text>(under(grid, find.byType(Text)))
      .map((e) => e.data!)
      .toList();
  Future<void> group(String title) async {
    final target = under(strip, find.textContaining('$title · '));
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await hit(target);
    expect(
      t
          .widget<Pill>(find.ancestor(of: target, matching: find.byType(Pill)))
          .active,
      isTrue,
    );
  }

  Future<void> choose(String name) => tap(name, inView: grid);
  void selected(String parent, String name, {String? icon}) {
    expect(under(header, label(parent)), findsOneWidget);
    expect(under(header, label(name)), findsOneWidget);
    final chosen = under(
      grid,
      find.byWidgetPredicate((w) => w is Panel && w.border == blue),
    );
    expect(chosen, findsOneWidget);
    expect(under(chosen, label(name)), findsOneWidget);
    final check = find.byIcon(Icons.check_rounded);
    expect(under(grid, check), findsOneWidget);
    expect(under(chosen, check), findsOneWidget);
    for (final scope in [chosen, header]) {
      expect(
        t.widget<CatIcon>(under(scope, find.byType(CatIcon))).code,
        icon ?? category(name).icon,
      );
    }
  }

  const undoNotice = '离开记账页前，可以撤销最近一次删除。';
  Future<void> requestDelete(Finder more) async {
    await hit(more);
    expect(under(sheet, label('账单操作')), findsOneWidget);
    await tap('删除这笔账单', inView: sheet);
    expect(under(dialog, label(undoNotice)), findsOneWidget);
  }

  Future<void> remove(String name) async {
    await requestDelete(under(queue, find.byTooltip('更多操作，$name')).first);
    await tap('确认删除', inView: dialog);
  }

  scenario('B01 历史账单不会带入新草稿或本次已记', () async {
    expect(active('支出'), isTrue);
    expect(active('常用 · 12'), isTrue);
    checkDate(today);
    blank();
    expect(label('备注').hitTestable(), findsOneWidget);
    expect(label('清零').hitTestable(), findsOneWidget);
    expect(queue, findsNothing);
  }, prepare: () => seed('打车', 600, date: ago(1), note: '原账'));
  scenario('B02 空概览第一笔保存后回原账本', () async {
    final original = store.book.id;
    expect(find.byType(Overview), findsOneWidget);
    expect(label('这个账本还没有记录'), findsOneWidget);
    await tap('记录第一笔');
    await save('6');
    await tap('返回');
    expect(find.byType(Overview), findsOneWidget);
    expect(store.book.id, original);
    expect(label('这个账本还没有记录'), findsNothing);
    expect(label('记录第一笔'), findsNothing);
    expect((rows().single.income, rows().single.cents), (false, 600));
    expect(label('¥6.00'), findsWidgets);
  }, via: null);
  // 新建记账页固定预选早餐，与本地时间无关。
  String meal() => '早餐';
  scenario('默认预选早餐，手选中餐补记前天', () async {
    selected('一日三餐', '早餐');
    await choose('中餐');
    await tap('前天');
    selected('一日三餐', '中餐');
    await save('5');
    checkBill(rows().single, '中餐', 500, date: ago(2));
  });
  scenario(
    '删除默认餐别后直接记入高频买菜',
    () async {
      selected('生活开支', '买菜');
      await save('3');
      checkBill(rows().first, '买菜', 300);
      expect(rows(), hasLength(2));
      expect(store.book.leaves.map((e) => e.name), isNot(contains(meal())));
    },
    prepare: () async {
      await store.setCategories(
        store.book.categories.where((e) => e.name != meal()).toList(),
      );
      await seed('买菜', 100, date: ago(1));
    },
  );
  scenario('B11 空账本常用十二格顺序及去重', () async {
    expect(names(), defaults);
    expect(cells.hitTestable(), findsNWidgets(12));
  });
  test('B13 同次同刻先导入中餐仍按分类编号排序', () async {
    store = LedgerStore.memory();
    final at = DateTime(2026, 1, 2, 12);
    final source = store.book.copyWith(
      rows: [
        bill('中餐', 200, date: at),
        bill('早餐', 100, date: at),
      ],
    );
    await store.replace(
      Backup.preview(store.book, Backup.encode(source, csv: false)).merged,
      expected: store.book,
    );
    expect(rows().map((r) => r.categoryId), ['group0.1', 'group0.0']);
    expect(store.book.commonExpenses.take(2).map((c) => c.name), ['早餐', '中餐']);
  });
  scenario(
    'B14 手机话费缺失时仅末格补入宵夜',
    () async {
      expect(names(), [...defaults.take(11), '宵夜']);
    },
    prepare: () => store.setCategories(
      store.book.categories.where((c) => c.name != '手机话费').toList(),
    ),
  );
  const ranked = [
    '打车',
    '燃气费',
    '理发',
    '外出美食',
    '厨房用品',
    '牛奶',
    '水果',
    '饮料酒水',
    '零食',
    '柴米油盐',
    '买菜',
    '日常用品',
  ];
  scenario(
    'B18 默认餐别只替换末格，原末项可在大类中选中',
    () async {
      expect(store.book.commonExpenses.map((c) => c.name), ranked);
      expect(names(), [...ranked.take(11), meal()]);
      selected('一日三餐', meal());
      await group('生活开支');
      await choose(ranked.last);
      selected('生活开支', ranked.last);
    },
    prepare: () => setRows([
      for (final (i, name) in ranked.indexed) bill(name, 100, date: ago(i)),
    ]),
  );
  scenario('B20 连记手机话费不重排，重进后升至首格', () async {
    expect(names(), defaults);
    await choose('手机话费');
    for (final n in ['1', '2']) {
      await save(n);
      expect(names(), defaults);
    }
    expect(rows().map((e) => e.categoryId), [
      category('手机话费').id,
      category('手机话费').id,
    ]);
    await tap('返回');
    await tap('记一笔');
    expect(names().first, '手机话费');
  });
  scenario('B21 删除两笔打车后重进仅买菜获得排名', () async {
    await choose('打车');
    await save('2');
    await save('3');
    expect(rows(), hasLength(3));
    await remove('打车');
    await remove('打车');
    checkBill(rows().single, '买菜', 100);
    await tap('返回');
    await tap('记一笔');
    expect(names(), ['买菜', ...defaults.where((e) => e != '买菜')]);
  }, prepare: () => seed('买菜', 100));
  scenario('B22 横滑大类选意外丢失，图标及两级名称同步', () async {
    final last = label('其他杂项 · 3');
    expect(last.hitTestable(), findsNothing);
    final original = t.getRect(grid);
    await t.drag(strip, const Offset(-2200, 0));
    await t.pumpAndSettle();
    expect(t.getRect(grid), original);
    expect(names(), defaults);
    await hit(last);
    expect(names(), ['其他支出', '意外丢失', '烂账损失']);
    expect(under(header, label(meal())), findsOneWidget);
    expect(under(grid, find.byIcon(Icons.check_rounded)), findsNothing);
    await choose('意外丢失');
    selected('其他杂项', '意外丢失');
  });
  scenario('B24 重选生活开支保留买菜和金额', () async {
    await group('生活开支');
    await choose('买菜');
    await keys('6');
    await tap('生活开支 · 11');
    selected('生活开支', '买菜');
    value('6');
  });
  scenario('B25 重选常用后只有水果有勾选和边框', () async {
    await choose('水果');
    selected('生活开支', '水果');
    await tap('常用 · 12');
    selected('生活开支', '水果');
    for (final (i, cell) in t.widgetList<Panel>(cells).indexed) {
      expect(cell.border, defaults[i] == '水果' ? blue : Colors.transparent);
    }
  });
  scenario(
    'B26 改名换图标并跨组移至首位的菜场可入账',
    () async {
      await group('购物消费');
      expect(names().first, '菜场');
      await choose('菜场');
      selected('购物消费', '菜场', icon: category('水果').icon);
      await save('7');
      checkBill(rows().single, '菜场', 700);
      await showSaved();
      expect(label('购物消费 / 菜场'), findsOneWidget);
      expect(t.widget<CatIcon>(find.byType(CatIcon)).code, category('水果').icon);
    },
    prepare: () async {
      final c = category('买菜');
      final groupId = category('购物消费').id;
      await store.setCategories([
        for (final item in store.book.categories) ...[
          if (item != c) item,
          if (item.id == groupId)
            Category(
              id: c.id,
              name: '菜场',
              icon: category('水果').icon,
              income: false,
              parentId: groupId,
            ),
        ],
      ]);
    },
  );
  const shops = ['生活开支', '购物消费'];
  scenario(
    'B27 两组同名杂货分别保存并从详情核对',
    () async {
      for (final (i, parent) in shops.indexed) {
        await group(parent);
        await choose('杂货');
        selected(parent, '杂货', icon: category(parent).icon);
        await save('${i + 1}');
      }
      expect(rows(), hasLength(2));
      await fromEntryToBills();
      for (final (i, parent) in shops.indexed) {
        final row = rows().singleWhere((r) => r.cents == (i + 1) * 100);
        expect(store.book.parent(row).name, parent);
        await detail(row);
        expect(label('$parent / 杂货'), findsOneWidget);
        expect(label('¥${i + 1}.00'), findsOneWidget);
        await back();
      }
    },
    prepare: () => store.setCategories([
      for (final c in store.book.categories) ...[
        c,
        if (shops.contains(c.name))
          Category(
            id: 'shop-${c.id}',
            name: '杂货',
            icon: c.icon,
            income: false,
            parentId: c.id,
          ),
      ],
    ]),
  );
  scenario('B28 八个常用分类的提示逐项切换', () async {
    for (final (name, hint) in [
      ('早餐', '早饭'),
      ('中餐', '犒劳自己'),
      ('晚餐', '热乎的'),
      ('买菜', '烟火气'),
      ('日常用品', '小家'),
      ('零食', '甜'),
      ('打车', '到家'),
      ('医疗', '身体'),
    ]) {
      await choose(name);
      expect(
        under(header, find.textContaining(hint)),
        findsOneWidget,
        reason: name,
      );
    }
  });
  scenario('B29 地铁使用普通支出提示', () async {
    await group('行车交通');
    await choose('地铁');
    expect(under(header, label('记下这一笔，把日子过得更清晰')), findsOneWidget);
  });
  scenario('B31 收入默认工资、绿色正号和专属提示', () async {
    await tap('收入');
    expect(active('职业收入 · 6'), isTrue);
    selected('职业收入', '工资收入');
    expect(t.widget<Text>(label('+¥')).style!.color, green);
    expect(under(header, find.textContaining('认真生活')), findsOneWidget);
  });
  scenario('B32 婚嫁收礼使用普通收入提示并显示正金额', () async {
    await tap('收入');
    await group('人情收礼');
    await choose('婚嫁收礼');
    expect(under(header, find.textContaining('每一份收获')), findsOneWidget);
    await save('88');
    checkBill(rows().single, '婚嫁收礼', 8800);
    expect(under(queue, label('婚嫁收礼')), findsOneWidget);
    expect(under(queue, label('+¥88.00')), findsOneWidget);
  });
  scenario('B33 买菜算式切换收入后保留日期和备注', () async {
    await choose('买菜');
    await keys('8+2');
    await tap('昨天');
    await addNote('补贴');
    await tap('收入');
    await group('人情收礼');
    await hit(find.byTooltip('搜索分类'));
    final search = find.byKey(const ValueKey('entry-category-search'));
    await t.enterText(search, '买菜');
    await t.pumpAndSettle();
    expect(under(sheet, label('没有匹配的分类')), findsOneWidget);
    await t.enterText(search, '奖金');
    await t.pumpAndSettle();
    expect(under(sheet, label('职业收入')), findsOneWidget);
    await tap('奖金收入', inView: sheet);
    expect(sheet, findsNothing);
    selected('职业收入', '奖金收入');
    value('8+2', '=');
    await save('=');
    checkBill(rows().single, '奖金收入', 1000, date: ago(1), note: '补贴');
  });
  scenario('B34 收入切回支出恢复首项买菜及橙色前缀', () async {
    expect(names().first, '买菜');
    await choose('打车');
    await tap('收入');
    await keys('8');
    await tap('支出');
    expect(active('常用 · 12'), isTrue);
    selected('生活开支', '买菜');
    expect(t.widget<Text>(label('¥')).style!.color, orange);
    value('8');
  }, prepare: () => seed('买菜', 100));
  scenario('B35 重按收入不重置奖金收入和金额', () async {
    await tap('收入');
    await choose('奖金收入');
    await keys('20');
    await tap('收入');
    selected('职业收入', '奖金收入');
    value('20');
  });
  Future<void> travel() => store.setCategories([
    ...store.book.categories,
    Category(id: 'trip', name: '旅行', icon: category('飞机').icon, income: false),
  ]);
  scenario('B36 空大类保留分类摘要并显示添加引导', () async {
    final original = meal();
    selected('一日三餐', original);
    await keys('6');
    await group('旅行');
    expect(active('旅行 · 0'), isTrue);
    expect(under(header, label('一日三餐')), findsOneWidget);
    expect(under(header, label(original)), findsOneWidget);
    expect(
      t.widget<CatIcon>(under(header, find.byType(CatIcon))).code,
      category(original).icon,
    );
    expect(grid, findsNothing);
    expect(label(emptyMessage), findsOneWidget);
    value('6');
  }, prepare: travel);
  Future<void> rejectUnselected(String text) async {
    await tap('保存');
    expect(label('请选择二级分类'), findsOneWidget);
    expect(rows(), isEmpty);
    expect(queue, findsNothing);
    value(text, '保存');
  }

  scenario('B37 空大类保存被拒，补选地铁后只记一笔', () async {
    await group('旅行');
    await keys('6');
    await addNote('车票');
    await rejectUnselected('6');
    await checkNote('车票');
    await group('行车交通');
    await choose('地铁');
    await tap('保存');
    checkBill(rows().single, '地铁', 600, note: '车票');
  }, prepare: travel);
  scenario(
    'B38 只保留收入分类时支出为空且不能保存',
    () async {
      expect(active('常用 · 0'), isTrue);
      expect(label(emptyMessage), findsOneWidget);
      expect(grid, findsNothing);
      await keys('5');
      await rejectUnselected('5');
    },
    prepare: () => store.setCategories(
      store.book.categories.where((c) => c.income).toList(),
    ),
  );
  scenario(
    'B39 清空收入子类后切收入应提示添加且不显示支出项',
    () async {
      expect(names(), defaults);
      await tap('收入');
      expect(active('收入'), isTrue);
      final displayed = names();
      final promptCount = label(emptyMessage).evaluate().length;
      await keys('5');
      await rejectUnselected('5');
      expect(
        {'可见子类': displayed, '添加引导数': promptCount},
        {'可见子类': <String>[], '添加引导数': 1},
      );
    },
    prepare: () => store.setCategories(
      store.book.categories.where((c) => !c.income || c.primary).toList(),
    ),
  );

  scenario('B220 空大类先求值再拦截保存', () async {
    await group('旅行');
    await keys('5+2=');
    value('7.00', '保存');
    expect(label('请选择二级分类'), findsNothing);
    expect(rows(), isEmpty);
    await rejectUnselected('7.00');
  }, prepare: travel);
  scenario(
    'B222 调序后收入默认选中并记入奖金',
    () async {
      await tap('收入');
      selected('职业收入', '奖金收入');
      await save('9');
      checkBill(rows().single, '奖金收入', 900);
    },
    prepare: () async {
      final list = store.book.categories.toList();
      final bonus = category('奖金收入');
      list.remove(bonus);
      list.insert(list.indexOf(category('工资收入')), bonus);
      await store.setCategories(list);
    },
  );
  scenario(
    'B223 空收入组拒绝保存，改选工资后恢复',
    () async {
      await tap('收入');
      await group('待分类');
      expect(label(emptyMessage), findsOneWidget);
      await keys('20');
      await rejectUnselected('20');
      await group('职业收入');
      await choose('工资收入');
      await tap('保存');
      checkBill(rows().single, '工资收入', 2000);
    },
    prepare: () => store.setCategories([
      ...store.book.categories,
      Category(
        id: 'misc',
        name: '待分类',
        icon: category('工资收入').icon,
        income: true,
      ),
    ]),
  );

  for (final (title, input, shown, cents, queueLabel) in [
    ('B45 最小正金额补零记一分', '.01', '0.01', 1, '¥0.01'),
    ('B47 尾随小数点可按整元保存', '6.', '6.', 600, '¥6.00'),
    (
      'B58 九位整数两位小数可保存到上限',
      '999999999.99',
      '999999999.99',
      99999999999,
      '¥999,999,999.99',
    ),
    (
      'B81 上限以内精确求和并入账',
      '999999999.98+0.01=',
      '999999999.99',
      99999999999,
      '¥999,999,999.99',
    ),
  ]) {
    scenario(title, () async {
      await keys(input);
      value(shown, '保存');
      expect(rows(), isEmpty);
      await tap('保存');
      expect(rows().single.cents, cents);
      expect(under(queue, label(queueLabel)), findsOneWidget);
    });
  }
  for (final (title, steps) in [
    ('B48 前导零被数字替换', [('007', '7', '保存')]),
    ('B49 第二项前导零被替换而首项不变', [('8+', '8+', '='), ('03', '8+3', '=')]),
    ('B50 退格至空再退格保持占位', [('8', '8', '保存'), ('<', '', '返回'), ('<', '', '返回')]),
    (
      'B59 拒绝第十位整数后仍可输小数',
      [
        ('123456789', '123456789', '保存'),
        ('0', '123456789', '保存'),
        ('.5', '123456789.5', '保存'),
      ],
    ),
    ('B64 空金额忽略加减号', [('+', '', '返回'), ('-', '', '返回')]),
    (
      'B65 等号仅求值，确认保存前没有记录',
      [('9+', '9+', '='), ('2', '9+2', '='), ('=', '11.00', '保存')],
    ),
    ('B66 空第二项相减保留首项', [('12.5-', '12.5-', '='), ('=', '12.50', '保存')]),
    (
      'B67 连点加减号切换运算符',
      [('12+', '12+', '='), ('-', '12.00-', '='), ('3=', '9.00', '保存')],
    ),
    (
      'B68 连算先出中间值再求差',
      [('8+3', '8+3', '='), ('-', '11.00-', '='), ('2=', '9.00', '保存')],
    ),
    ('B72 两项相抵清空并显示返回', [('5-5', '5-5', '='), ('=', '', '返回')]),
    (
      'B73 负数结果清空后重新输入',
      [('3-8', '3-8', '='), ('=', '', '返回'), ('6', '6', '保存')],
    ),
    (
      'B78 第二项及运算符依次退格',
      [('8+3', '8+3', '='), ('<', '8+', '='), ('<', '8', '保存')],
    ),
  ]) {
    scenario(title, () async {
      for (final (input, text, action) in steps) {
        await keys(input);
        value(text, action);
        if (text.isEmpty) blank();
        expect(rows(), isEmpty);
        expect(queue, findsNothing);
      }
    });
  }
  for (final (title, initial, start, end, key, result, caret, button) in [
    ('B51 开头退格不动光标', '13.45', 0, 0, '<', '13.45', 0, '保存'),
    ('B54 退格只删除选中的整数位', '123.45', 1, 3, '<', '1.45', 1, '保存'),
    ('B75 页面加号只替换选中的减号', '12-3', 2, 3, '+', '12+3', 3, '='),
    ('B76 删除运算符合并两项', '12+34', 2, 3, '<', '1234', 2, '保存'),
    ('B77 删除会产生双小数点时保留算式', '1.20+3.40', 4, 5, '<', '1.20+3.40', 5, '='),
  ]) {
    scenario(title, () async {
      await type(initial);
      await select(start, end);
      await keys(key);
      value(result, button);
      expect(controller().selection.extentOffset, caret);
    });
  }
  scenario('B55 删除第二项个位补零且可直接替换', () async {
    await type('8+3.50');
    await select(3);
    await keys('<');
    value('8+0.50');
    expect(
      controller().selection,
      const TextSelection(baseOffset: 2, extentOffset: 3),
    );
    await keys('2');
    value('8+2.50', '=');
  });
  scenario('B56 清零只清算式并保留昨天买菜和水果备注', () async {
    await tap('昨天');
    await choose('买菜');
    await addNote('水果');
    await keys('12+3');
    await tap('清零');
    blank();
    checkDate(ago(1));
    selected('生活开支', '买菜');
    await checkNote('水果');
    await save('4');
    checkBill(rows().single, '买菜', 400, date: ago(1), note: '水果');
  });
  scenario('B82 超限求和保留原式，换减号后可继续', () async {
    await type('999999999.99+0.01');
    await tap('=');
    expect(label('金额超出上限'), findsOneWidget);
    value('999999999.99+0.01', '=');
    await select(12, 13);
    await keys('-=');
    value('999999999.98', '保存');
    expect(rows(), isEmpty);
  });
  scenario('B83 连算超限不追加符号且清零可恢复', () async {
    await type('999999999+1');
    await tap('+');
    expect(label('金额超出上限'), findsOneWidget);
    value('999999999+1', '=');
    await tap('清零');
    blank();
    await keys('2');
    value('2', '保存');
    expect(rows(), isEmpty);
  });

  // 替换的是系统剪贴板通道。通过真实文本菜单或硬件快捷键触发 Flutter 粘贴。
  void clipboard(String initial) {
    var text = initial;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        switch (call.method) {
          case 'Clipboard.hasStrings':
            return {'value': text.isNotEmpty};
          case 'Clipboard.getData':
            return {'text': text};
          case 'Clipboard.setData':
            text = call.arguments['text'] as String;
        }
        return null;
      },
    );
  }

  Future<void> menu(
    String action, {
    Finder? target,
    bool longPress = false,
  }) async {
    final editor = target ?? field;
    if (longPress) {
      await t.longPress(editor);
    } else {
      t.state<EditableTextState>(editor).showToolbar();
    }
    await t.pumpAndSettle();
    await tap(action);
  }

  Future<void> paste(
    String text, {
    Finder? target,
    bool longPress = false,
  }) async {
    clipboard(text);
    await menu('粘贴', target: target, longPress: longPress);
  }

  scenario('B84 模拟剪贴板长按粘贴金额只入账一次', () async {
    await paste('35.60', longPress: true);
    value('35.60', '保存');
    await tap('保存');
    expect(rows().single.cents, 3560);
  });
  scenario('B85 模拟剪贴板菜单粘贴到选区后光标正确', () async {
    await type('123.45');
    await select(1, 3);
    await paste('89');
    value('189.45');
    expect(controller().selection, const TextSelection.collapsed(offset: 3));
  });
  scenario('B86 模拟剪贴板长按粘贴特殊减号及小数', () async {
    await paste('.8−.05', longPress: true);
    value('0.8-0.05', '=');
    await tap('=');
    value('0.75', '保存');
  });
  for (final (title, invalid) in [
    ('B87 模拟剪贴板拒绝币种千分位全角和空格', ['¥12', '1,234.56', '１２', ' 8 ']),
    ('B88 模拟剪贴板拒绝所有非法算式', ['-1', '3.456', '1+2-3', '1++2', '3×4', '1e3']),
  ]) {
    scenario(title, () async {
      await type('6.50');
      for (final text in invalid) {
        await select(0, 4);
        await paste(text);
        value('6.50', '保存');
        expect(rows(), isEmpty);
      }
    });
  }
  scenario('B89 模拟剪贴板过长粘贴保留选区供下一次输入', () async {
    await type('6.50');
    await select(0, 1);
    await paste('9' * 26);
    value('6.50');
    expect(
      controller().selection,
      const TextSelection(baseOffset: 0, extentOffset: 1),
    );
    await keys('7');
    value('7.50');
  });
  scenario('B90 模拟剪贴板剪切金额后再粘贴', () async {
    clipboard('');
    await type('32.10');
    await select(0, 5);
    await menu('剪切');
    blank();
    await menu('粘贴', longPress: true);
    value('32.10', '保存');
  });
  scenario('B224 模拟剪贴板粘贴到算式第二项并保存', () async {
    await type('13+4');
    await select(3, 4);
    clipboard('.75');
    final render = t.state<EditableTextState>(field).renderEditable;
    final start = render
        .getLocalRectForCaret(const TextPosition(offset: 3))
        .center;
    final end = render
        .getLocalRectForCaret(const TextPosition(offset: 4))
        .center;
    // 长按选词按最近的光标位置定位，右半格会命中字符串末尾。
    final point = render.localToGlobal(Offset.lerp(start, end, .25)!);
    expect(render.getPositionForPoint(point).offset, 3);
    await t.longPressAt(point);
    await t.pumpAndSettle();
    expect(controller().selection.textInside(controller().text), '4');
    await tap('粘贴');
    value('13+0.75', '=');
    await save('=');
    expect(rows().single.cents, 1375);
  });

  Future<void> hardware(LogicalKeyboardKey key, [String? char]) async {
    await t.sendKeyEvent(key, character: char);
    await t.pumpAndSettle();
  }

  const ctrl = LogicalKeyboardKey.controlLeft;
  Future<void> chord(
    LogicalKeyboardKey key,
    String char, [
    LogicalKeyboardKey modifier = ctrl,
  ]) async {
    await t.sendKeyDownEvent(modifier);
    try {
      await hardware(key, char);
    } finally {
      await t.sendKeyUpEvent(modifier);
      await t.pumpAndSettle();
    }
  }

  scenario('B42 模拟硬件键点货币符号聚焦后可输入', () async {
    await tap('¥');
    final edit = t.widget<EditableText>(field);
    expect(edit.focusNode.hasFocus, isTrue);
    expect(edit.showCursor, isTrue);
    expect(edit.keyboardType, TextInputType.none);
    await hardware(LogicalKeyboardKey.digit5, '5');
    value('5', '保存');
    expect(backspace.hitTestable(), findsOneWidget);
    expect(sheet, findsNothing);
  });
  scenario('B94 模拟硬件和剪贴板全选复制再粘贴', () async {
    clipboard('');
    await type('12.34');
    await chord(LogicalKeyboardKey.keyA, 'a');
    await chord(LogicalKeyboardKey.keyC, 'c');
    expect((await Clipboard.getData(Clipboard.kTextPlain))!.text, '12.34');
    await hardware(LogicalKeyboardKey.digit7, '7');
    value('7');
    await chord(LogicalKeyboardKey.keyA, 'a');
    await chord(LogicalKeyboardKey.keyV, 'v');
    value('12.34');
  });
  scenario('B95 模拟苹果键盘全选金额再替换', () async {
    await type('56');
    await chord(LogicalKeyboardKey.keyA, 'a', LogicalKeyboardKey.metaLeft);
    expect(
      controller().selection,
      const TextSelection(baseOffset: 0, extentOffset: 2),
    );
    await hardware(LogicalKeyboardKey.digit3, '3');
    value('3');
  }, platform: TargetPlatform.macOS);
  scenario('B96 模拟无关组合键和字母不改变金额', () async {
    await type('8');
    await chord(LogicalKeyboardKey.digit2, '2', LogicalKeyboardKey.altLeft);
    value('8');
    await chord(LogicalKeyboardKey.digit3, '3');
    value('8');
    await hardware(LogicalKeyboardKey.keyA, 'a');
    value('8', '保存');
    expect(rows(), isEmpty);
  });
  scenario('B97 模拟左方向键定位退格删除小数点', () async {
    await type('12.35');
    await hardware(LogicalKeyboardKey.arrowLeft);
    await hardware(LogicalKeyboardKey.arrowLeft);
    expect(controller().selection.extentOffset, 3);
    await hardware(LogicalKeyboardKey.backspace);
    value('1235');
  });
  scenario('B98 模拟按住退格逐位删空，松开后单次输入', () async {
    const text = '123456';
    await type(text);
    const key = LogicalKeyboardKey.backspace;
    await t.sendKeyDownEvent(key);
    try {
      for (var n = 5; n >= 0; n--) {
        if (n < 5) await t.sendKeyRepeatEvent(key);
        await t.pump();
        value(text.substring(0, n));
      }
    } finally {
      await t.sendKeyUpEvent(key);
    }
    await hardware(LogicalKeyboardKey.digit9, '9');
    value('9');
  });
  scenario('B99 模拟硬件数字仅在金额框聚焦时生效', () async {
    await hit(amount);
    await hardware(LogicalKeyboardKey.digit5, '5');
    await choose('打车');
    expect(t.widget<EditableText>(field).focusNode.hasFocus, isFalse);
    await hardware(LogicalKeyboardKey.digit6, '6');
    value('5');
    await hit(amount);
    await hardware(LogicalKeyboardKey.digit6, '6');
    value('56');
  });
  scenario('B100 模拟等号和回车不保存普通金额', () async {
    await type('8.5');
    await hardware(LogicalKeyboardKey.equal, '=');
    await hardware(LogicalKeyboardKey.enter);
    value('8.5', '保存');
    expect(rows(), isEmpty);
    await tap('保存');
    expect(rows().single.cents, 850);
  });
  scenario('B225 模拟快捷键非法粘贴保留全选范围', () async {
    clipboard('8.251');
    await type('8.25');
    await chord(LogicalKeyboardKey.keyA, 'a');
    await chord(LogicalKeyboardKey.keyV, 'v');
    value('8.25');
    expect(
      controller().selection,
      const TextSelection(baseOffset: 0, extentOffset: 4),
    );
    await hardware(LogicalKeyboardKey.digit6, '6');
    value('6');
  });

  String monthTitle(DateTime d) => '${d.year}年 ${d.month}月';
  Finder dayCell(DateTime d) => under(
    sheet,
    find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == isoDay(d),
    ),
  );
  Future<void> calendar(DateTime d) async {
    await tap(md(d), inView: page);
    expect(under(sheet, label('选择日期')), findsOneWidget);
    expect(under(sheet, label(monthTitle(d))), findsOneWidget);
    expect(t.widget<Semantics>(dayCell(d)).properties.selected, isTrue);
  }

  Future<void> month(int step) => hit(find.byTooltip(step < 0 ? '上个月' : '下个月'));
  Future<void> pickDay(DateTime d) async {
    await hit(dayCell(d));
    expect(sheet, findsNothing);
    checkDate(d);
  }

  Future<void> checkDetailDate(DateTime d) async {
    expect(find.byType(DetailPage), findsOneWidget);
    expect(find.textContaining('${isoDay(d)} '), findsOneWidget);
    expect(day(rows().single.date), d);
  }

  Future<void> closeModal(String way) async {
    switch (way) {
      case '关闭':
        await hit(find.byTooltip('关闭'));
      case '遮罩':
        await t.tapAt(const Offset(5, 5));
      case '下滑':
        await t.dragFrom(
          t.getTopLeft(sheet) + Offset(t.getSize(sheet).width / 2, 15),
          const Offset(0, 600),
        );
      case '返回':
        await back();
    }
    await t.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(sheet, findsNothing);
  }

  // 覆盖保存时刻及前天的通用逻辑，指定早上九点停留、元旦跨年仍保留手验。
  scenario('今天入账取点击保存时刻，详情显示相同时分', () async {
    await keys('6');
    final before = DateTime.now();
    await tap('保存');
    final after = DateTime.now();
    final stamp = rows().single.date;
    expect(stamp.isBefore(before), isFalse);
    expect(stamp.isAfter(after), isFalse);
    expect(rows().single.cents, 600);
    await showSaved();
    expect(label('${isoDay(stamp)} ${clock(stamp)}'), findsOneWidget);
  });
  scenario('前天高亮与月日按钮、详情完整日期一致', () async {
    await keys('8');
    await tap('前天');
    checkDate(ago(2));
    await tap('保存');
    await showSaved();
    await checkDetailDate(ago(2));
    expect(rows().single.cents, 800);
  });
  scenario('B104 快捷日期来回切换高亮同步且保留算式', () async {
    await tap('前天');
    await keys('3+4');
    for (final n in [2, 1, 0]) {
      if (n != 2) await tap(quick[n]);
      checkDate(ago(n));
      value('3+4', '=');
    }
  });
  scenario('B105 单日历定位昨天且没有范围确认', () async {
    await tap('昨天');
    await calendar(ago(1));
    for (final text in [...quick, '上周日']) {
      expect(under(sheet, label(text)).hitTestable(), findsOneWidget);
    }
    expect(under(sheet, label('确认范围')), findsNothing);
    expect(under(sheet, label('开始日期')), findsNothing);
  });
  // 用旧账的原日期定位到指定年月，独立于执行测试时的系统日期。
  for (final (title, anchor, chosen, n) in [
    (
      'B106 一月日历上翻跨年直接选十二月八日',
      DateTime(2025, 1, 15),
      DateTime(2024, 12, 8),
      '9',
    ),
    ('B107 三月日历上翻可选择二月闰日', DateTime(2024, 3, 1), DateTime(2024, 2, 29), '4'),
  ]) {
    scenario(
      title,
      () async {
        await keys(n);
        await calendar(anchor);
        await month(-1);
        expect(label(monthTitle(chosen)), findsOneWidget);
        await pickDay(chosen);
        await tap('保存');
        expect(rows().single.cents, int.parse(n) * 100);
        await tap('返回');
        await checkDetailDate(chosen);
      },
      via: '编辑这笔',
      prepare: () => seed('早餐', 100, date: anchor),
    );
  }
  scenario(
    'B108 平年二月只有二十八天，三月可选三十一日',
    () async {
      await calendar(DateTime(2025, 3));
      await month(-1);
      expect(label('2025年 2月'), findsOneWidget);
      expect(dayCell(DateTime(2025, 2, 28)).hitTestable(), findsOneWidget);
      for (final n in ['29', '30', '31']) {
        expect(under(sheet, label(n)), findsNothing);
      }
      await month(1);
      await pickDay(DateTime(2025, 3, 31));
    },
    via: '编辑这笔',
    prepare: () => seed('地铁', 200, date: DateTime(2025, 3)),
  );
  scenario('B109 下月一日支出可在明细找到且日期未变', () async {
    final first = DateTime(today.year, today.month + 1);
    await keys('6');
    await calendar(today);
    await month(1);
    await pickDay(first);
    await tap('保存');
    expect(rows().single.cents, 600);
    await showSaved();
    await checkDetailDate(first);
  });
  for (final (title, boundary, step) in [
    ('B110 最早月份止于一九零零年一月', DateTime(1900, 1, 1), -1),
    ('B111 最晚月份止于二一零零年十二月', DateTime(2100, 12, 31), 1),
  ]) {
    scenario(
      title,
      () async {
        await calendar(boundary);
        await month(step);
        expect(label(monthTitle(boundary)), findsOneWidget);
        expect(
          t.widget<Semantics>(dayCell(boundary)).properties.selected,
          isTrue,
        );
        await month(-step);
        expect(
          label(monthTitle(DateTime(boundary.year, boundary.month - step))),
          findsOneWidget,
        );
      },
      via: '编辑这笔',
      prepare: () => seed('地铁', 200, date: boundary),
    );
  }
  scenario(
    'B112 日历前天昨天今天逐次选中即收起',
    () async {
      var prior = lastMonth();
      for (final n in [2, 1, 0]) {
        await calendar(prior);
        await tap(quick[n], inView: sheet);
        expect(sheet, findsNothing);
        prior = ago(n);
        checkDate(prior);
      }
    },
    via: '编辑这笔',
    prepare: () => seed('早餐', 500, date: lastMonth()),
  );
  scenario('日历上周日始终选到严格早于今天的星期日', () async {
    await calendar(today);
    await tap('上周日', inView: sheet);
    expect(sheet, findsNothing);
    final sunday = ago(today.weekday);
    checkDate(sunday);
    await save('2');
    final actual = day(rows().single.date);
    expect(actual, sunday);
    expect(actual.weekday, DateTime.sunday);
    expect(actual.isBefore(today), isTrue);
  });
  scenario(
    'B115 远月点回到今天直接返回并重置快捷日',
    () async {
      await calendar(lastMonth());
      await month(-1);
      await tap('回到今天', inView: sheet);
      expect(sheet, findsNothing);
      checkDate(today);
    },
    via: '编辑这笔',
    prepare: () => seed('买菜', 500, date: lastMonth()),
  );
  scenario('B116 翻月后关闭遮罩下滑返回均保留原草稿', () async {
    await tap('昨天');
    await keys('6');
    await addNote('原备注');
    for (final way in ['关闭', '遮罩', '下滑', '返回']) {
      await calendar(ago(1));
      await month(-1);
      expect(label(monthTitle(ago(1))), findsNothing);
      await closeModal(way);
      checkDate(ago(1));
      value('6');
      await checkNote('原备注');
    }
    await calendar(ago(1));
    expect(rows(), isEmpty);
  });

  Future<void> keyboard(int height) async {
    t.view.viewInsets = FakeViewPadding(bottom: height.toDouble());
    await t.pumpAndSettle();
  }

  Future<void> resume() async {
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
  }

  scenario('B122 新备注自动聚焦并显示提示动作和计数', () async {
    await tap('备注');
    expect(t.widget<EditableText>(noteField).focusNode.hasFocus, isTrue);
    for (final text in ['添加备注', '写下这笔账的备注…', '取消', '完成', '0/2000']) {
      expect(under(dialog, label(text)), findsOneWidget);
    }
  });
  scenario('B124 取消新备注后原金额保留且重开为空', () async {
    await keys('8');
    await tap('备注');
    await t.enterText(note, '临时');
    await tap('取消', inView: dialog);
    await tap('备注');
    expect(label('添加备注'), findsOneWidget);
    expect(controller(noteField).text, isEmpty);
    value('8');
  });
  scenario('B127 模拟收起输入法并系统返回只放弃新草稿', () async {
    await addNote('车费');
    await tap('已备注');
    await keyboard(280);
    await t.enterText(note, '临时');
    t.testTextInput.hide();
    await keyboard(0);
    await back();
    expect(page, findsOneWidget);
    await checkNote('车费');
  });
  for (final (title, old, text, finalText) in [
    ('B128 修改备注并保留内部空格', '车费', '去程 车费', '去程 车费'),
    ('B130 纯空格清除备注后详情显示无', '旧备注', '   ', ''),
  ]) {
    scenario(title, () async {
      await keys('3');
      await addNote(old);
      await tap('已备注');
      expect(label('编辑备注'), findsOneWidget);
      expect(controller(noteField).text, old);
      controller(noteField).selection = TextSelection(
        baseOffset: 0,
        extentOffset: old.length,
      );
      await t.enterText(note, text);
      await tap('完成', inView: dialog);
      expect(label(finalText.isEmpty ? '备注' : '已备注'), findsOneWidget);
      await tap('保存');
      expect(rows().single.note, finalText);
      await showSaved();
      expect(label('备注说明'), findsOneWidget);
      expect(label(finalText.isEmpty ? '无' : finalText), findsOneWidget);
    });
  }
  scenario('B129 输入法完成去除备注首尾空格且不提前记账', () async {
    await keys('9');
    await tap('备注');
    await t.enterText(note, '  午饭  ');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(dialog, findsNothing);
    await checkNote('午饭');
    value('9');
    expect(rows(), isEmpty);
  });
  scenario('B132 模拟粘贴六行备注滚动修改末行并查看详情', () async {
    const lines = '地铁\n早餐\n书店\n午餐\n超市\n车票';
    const modified = '$lines报销';
    await keys('2');
    await tap('备注');
    await paste(lines, target: noteField, longPress: true);
    expect(controller(noteField).text, lines);
    final scroll = t
        .state<ScrollableState>(under(noteField, find.byType(Scrollable)))
        .position;
    expect(scroll.maxScrollExtent, greaterThan(0));
    await t.drag(noteField, const Offset(0, 100));
    await t.pumpAndSettle();
    expect(scroll.pixels, 0);
    await t.drag(noteField, const Offset(0, -100));
    await t.pumpAndSettle();
    expect(scroll.pixels, scroll.maxScrollExtent);
    controller(noteField).selection = const TextSelection.collapsed(
      offset: lines.length,
    );
    await t.enterText(note, modified);
    await tap('完成');
    await tap('保存');
    expect(rows().single.note, modified);
    await showSaved();
    expect(label(modified), findsOneWidget);
  });
  final full = '首${'中' * 1998}尾';
  scenario('B133 模拟粘贴两千个汉字可完整保存再编辑', () async {
    await keys('3');
    await tap('备注');
    await paste(full, target: noteField, longPress: true);
    expect(label('2000/2000'), findsOneWidget);
    expect(controller(noteField).text, full);
    await tap('完成');
    await tap('保存');
    expect(rows().single.note, full);
    await tap('¥3.00', inView: queue);
    await checkNote(full);
  });
  scenario('B134 模拟组词结束后超限汉字不能挤掉原文', () async {
    await tap('备注');
    await t.enterText(note, full);
    await t.pumpAndSettle();
    expect(controller(noteField).selection.extentOffset, 2000);
    final extra = TextEditingValue(
      text: '$full新',
      selection: const TextSelection.collapsed(offset: 2001),
      composing: const TextRange(start: 2000, end: 2001),
    );
    t.testTextInput.updateEditingValue(extra);
    await t.pump();
    t.testTextInput.updateEditingValue(
      extra.copyWith(composing: TextRange.empty),
    );
    await t.pumpAndSettle();
    expect(controller(noteField).text, full);
    expect(label('2000/2000'), findsOneWidget);
    await tap('完成');
    await checkNote(full);
  });
  scenario('B135 生僻字按可见字符保存，回填后缩短再存', () async {
    final text = '𠮷' * 1001;
    await keys('3');
    await tap('备注');
    await paste(text, target: noteField, longPress: true);
    expect(label('1001/2000'), findsOneWidget);
    await tap('完成');
    await tap('保存');
    expect((rows().single.note, rows().single.cents), (text, 300));
    final id = rows().single.id;
    await tap('¥3.00', inView: queue);
    await tap('已备注');
    expect(controller(noteField).text, text);
    final shortened = '𠮷' * 1000;
    await t.enterText(note, shortened);
    await tap('完成');
    await tap('保存');
    expect(rows().single.id, id);
    expect((rows().single.note, rows().single.cents), (shortened, 300));
  });
  scenario('B136 模拟后台恢复保留草稿，关闭后恢复原备注', () async {
    await addNote('原文');
    await tap('已备注');
    await t.enterText(note, '草稿');
    await resume();
    expect(controller(noteField).text, '草稿');
    await t.enterText(note, '草稿续写');
    await t.pump();
    expect(controller(noteField).text, '草稿续写');
    await closeModal('关闭');
    await checkNote('原文');
  });

  Finder receiptLine(String price, {Finder? inView}) {
    final scope = inView ?? queue;
    return find.ancestor(
      of: under(scope, label(price)),
      matching: under(scope, find.byType(Panel)),
    );
  }

  Future<void> recall(String price, {Finder? inView}) =>
      tap('修改', inView: receiptLine(price, inView: inView));
  void highlighted(String price, [bool yes = true]) {
    final target = receiptLine(price);
    final p = t.widget<Panel>(target);
    expect((p.border, p.color), yes ? (blue, mist) : (line, white));
    expect(under(target, label(yes ? '取消修改' : '修改')), findsOneWidget);
  }

  Future<void> openReceipts(int count) async {
    await tap('已记 $count 笔', inView: queue);
    expect(under(sheet, label('本次已记')), findsOneWidget);
    expect(allReceipts, findsOneWidget);
    expect(t.widget<ListView>(allReceipts).semanticChildCount, count);
  }

  Future<void> breakfast({String amount = '8', bool yesterday = false}) async {
    if (yesterday) await tap('昨天');
    await choose('早餐');
    await save(amount);
  }

  Future<void> pair({bool yesterday = false}) async {
    await breakfast(yesterday: yesterday);
    if (yesterday) await tap('今天');
    await choose('打车');
    await save('12');
    expect(label('已记 2 笔'), findsOneWidget);
  }

  Future<void> tempEdit() async {
    await breakfast();
    await recall('¥8.00');
    await keys('9');
    await addNote('临时');
    highlighted('¥8.00');
  }

  void checkSummary(Tx row) {
    final incoming = row.income;
    for (final text in [
      '删除这笔${incoming ? '收入' : '支出'}？',
      store.book.cat(row.categoryId).name,
      money(row.cents, signed: incoming),
      '${isoDay(row.date)}  ${clock(row.date)}',
      if (row.note.isNotEmpty) row.note,
      undoNotice,
    ]) {
      expect(under(dialog, label(text)), findsOneWidget);
    }
  }

  void checkRow(Tx row, String price) {
    // 同一天只有一笔时，日期栏合计和流水金额相同；只查分类图标所在行。
    final icon = under(find.byKey(ValueKey(row.id)), find.byType(CatIcon));
    final item = find.ancestor(of: icon, matching: find.byType(Row)).first;
    expect(
      under(item, label(store.book.cat(row.categoryId).name)),
      findsOneWidget,
    );
    expect(under(item, label(price)), findsOneWidget);
  }

  scenario('B137 连记保留昨天奖金收入，清除金额及备注', () async {
    await tap('昨天');
    await tap('收入');
    await choose('奖金收入');
    await keys('80');
    await addNote('季度奖');
    await tap('保存');
    blank();
    expect(label('备注'), findsOneWidget);
    expect(active('收入'), isTrue);
    selected('职业收入', '奖金收入');
    checkDate(ago(1));
    await save('20');
    expect(rows(), hasLength(2));
    checkBill(rows().last, '奖金收入', 8000, date: ago(1), note: '季度奖');
    checkBill(rows().first, '奖金收入', 2000, date: ago(1));
  });
  scenario('B139 同额早餐两次保存各自入账并合计十六元', () async {
    await breakfast();
    await save('8');
    expect(label('已记 2 笔'), findsOneWidget);
    expect(under(queue, label('¥8.00')), findsNWidgets(2));
    await fromEntryToBills();
    expect(rows().map((r) => r.id).toSet(), hasLength(2));
    for (final r in rows()) {
      checkBill(r, '早餐', 800);
      checkRow(r, '¥8.00');
    }
    expectBillSummary('共 2 笔 · 支出 ¥16.00');
  });
  scenario('B140 新增短提示期间可继续输入且提示会消失', () async {
    await choose('买菜');
    await save('1234.5');
    final message = label('已记下「买菜 ¥1,234.50」');
    expect(message, findsOneWidget);
    await keys('7');
    value('7', '保存');
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(message, findsNothing);
    checkBill(rows().single, '买菜', 123450);
  });
  scenario('今日和补记条目按新旧排列并区分日期与收支颜色', () async {
    await breakfast();
    await tap('昨天');
    await tap('收入');
    await save('1000');
    final y = ago(1);
    final salary = receiptLine('+¥1,000.00');
    final breakfastLine = receiptLine('¥8.00');
    expect(under(queue, label('已记 2 笔')), findsOneWidget);
    expect(under(queue, label('支出 ¥8.00')), findsOneWidget);
    expect(under(queue, label('收入 +¥1,000.00')), findsOneWidget);
    expect(under(salary, label('${y.month}/${y.day}·工资收入')), findsOneWidget);
    expect(under(breakfastLine, label('早餐')), findsOneWidget);
    expect(t.getRect(salary).bottom, lessThan(t.getRect(breakfastLine).top));
    expect(
      t.widget<Text>(under(queue, label('+¥1,000.00'))).style!.color,
      green,
    );
    expect(t.widget<Text>(under(queue, label('¥8.00'))).style!.color, orange);
  });
  Future<void> scrollOldest() async {
    await choose('早餐');
    for (var i = 1; i <= 8; i++) {
      await save('$i');
    }
    expect(under(queue, label('¥8.00')).hitTestable(), findsOneWidget);
    expect(under(queue, label('¥1.00')), findsNothing);
    await openReceipts(8);
    expect(under(sheet, label('支出 ¥36.00')), findsOneWidget);
    final oldest = under(allReceipts, label('¥1.00')).hitTestable();
    expect(oldest, findsNothing);
    await t.drag(allReceipts, const Offset(0, -350));
    await t.pumpAndSettle();
    expect(oldest, findsOneWidget);
    expect(under(allReceipts, label('¥8.00')).hitTestable(), findsNothing);
  }

  scenario('B142 展开八笔上滑修改最早一笔，其他流水不变', () async {
    await scrollOldest();
    final original = rows().map((r) => r.toJson()).toList();
    await recall('¥1.00', inView: allReceipts);
    expect(sheet, findsNothing);
    value('1.00');
    highlighted('¥1.00');
    expect(rows().map((r) => r.toJson()), original);
    expect(rows().map((r) => r.cents), [
      800,
      700,
      600,
      500,
      400,
      300,
      200,
      100,
    ]);
  }, size: compact);
  scenario('B143 滑到最早再新增自动回首显示九笔及最新金额', () async {
    await scrollOldest();
    await closeModal('关闭');
    await save('99');
    final count = label('已记 9 笔').hitTestable();
    expect(count, findsOneWidget);
    expect(under(queue, label('¥99.00')).hitTestable(), findsOneWidget);
    final preview = t.getRect(receiptLine('¥99.00'));
    final counter = t.getRect(
      find.ancestor(of: count, matching: find.byType(Pill)),
    );
    expect(preview.left, closeTo(counter.right + 5, 1));
    expect(preview.center.dy, closeTo(counter.center.dy, 1));
    expect(rows(), hasLength(9));
    expect(rows().first.cents, 9900);
    await openReceipts(9);
    expect(under(sheet, label('支出 ¥135.00')), findsOneWidget);
    final latest = receiptLine('¥99.00', inView: allReceipts);
    expect(t.getRect(latest).top, closeTo(t.getRect(allReceipts).top, 1));
    expect(under(allReceipts, label('¥1.00')).hitTestable(), findsNothing);
  }, size: compact);
  scenario('B144 回填前天奖金收入和月奖备注', () async {
    await tap('前天');
    await tap('收入');
    await choose('奖金收入');
    await addNote('月奖');
    await save('26.50');
    await tap('支出');
    await tap('今天');
    await recall('+¥26.50');
    expect(active('收入'), isTrue);
    selected('职业收入', '奖金收入');
    checkDate(ago(2));
    value('26.50', '取消');
    await checkNote('月奖');
  });
  scenario('B146 点入回填金额中间只改一位', () async {
    await save('12.30');
    final original = rows().single.id;
    await recall('¥12.30');
    final render = t.state<EditableTextState>(field).renderEditable;
    final caret = render.getLocalRectForCaret(const TextPosition(offset: 2));
    await t.tapAt(render.localToGlobal(caret.center));
    await t.pumpAndSettle();
    expect(controller().selection.extentOffset, 2);
    await keys('<5');
    value('15.30', '保存');
    await tap('保存');
    expect((rows().single.id, rows().single.cents), (original, 1530));
  });
  scenario('B147 旧早餐改九元后置顶且原条目消失', () async {
    await pair();
    final old = rows().last;
    await recall('¥8.00');
    await save('9');
    expect(label('已保存「早餐 ¥9.00」'), findsOneWidget);
    expect(label('已记 2 笔'), findsOneWidget);
    expect(under(queue, label('¥8.00')), findsNothing);
    expect(under(queue, label('支出 ¥21.00')), findsOneWidget);
    expect(
      t.getRect(receiptLine('¥9.00')).bottom,
      lessThan(t.getRect(receiptLine('¥12.00')).top),
    );
    expect(rows(), hasLength(2));
    expect(rows().first.id, old.id);
    checkBill(rows().first, '早餐', 900);
    selected('行车交通', '打车');
  });
  scenario('B148 点取消修改退出高亮，重填仍是原值', () async {
    await tempEdit();
    await tap('取消修改', inView: receiptLine('¥8.00'));
    highlighted('¥8.00', false);
    blank();
    expect(label('备注'), findsOneWidget);
    await recall('¥8.00');
    highlighted('¥8.00');
    value('8.00', '取消');
    expect(label('备注'), findsOneWidget);
    checkBill(rows().single, '早餐', 800);
  });
  scenario('B149 从未提交编辑切换条目重新加载原账', () async {
    await pair(yesterday: true);
    final original = rows().map((r) => r.toJson()).toList();
    await recall('¥8.00');
    await keys('7');
    await recall('¥12.00');
    expect(under(dialog, label('切换修改的账单？')), findsOneWidget);
    await tap('继续填写', inView: dialog);
    value('7', '保存');
    highlighted('¥8.00');
    checkDate(ago(1));
    await recall('¥12.00');
    await tap('切换修改', inView: dialog);
    value('12.00');
    checkDate(today);
    selected('行车交通', '打车');
    await keys('7');
    await recall('¥8.00');
    await tap('切换修改', inView: dialog);
    value('8.00');
    checkDate(ago(1));
    selected('一日三餐', '早餐');
    expect(rows().map((r) => r.cents), [1200, 800]);
    expect(rows().map((r) => r.toJson()), original);
  });
  scenario('B150 取消或保存回执修改均恢复未存打车草稿，明细只留买菜', () async {
    await choose('买菜');
    await save('5');
    final id = rows().single.id;
    await choose('打车');
    await tap('昨天');
    await keys('7');
    await addNote('未存');
    for (final action in ['取消', '保存']) {
      await recall('¥5.00');
      value('5.00');
      selected('生活开支', '买菜');
      checkDate(today);
      expect(label('备注'), findsOneWidget);
      await tap(action);
      value('7', '保存');
      selected('行车交通', '打车');
      checkDate(ago(1));
      await checkNote('未存');
      expect(rows().single.id, id);
      checkBill(rows().single, '买菜', 500);
    }
    await hit(find.byType(RoundBack));
    await tap('放弃填写', inView: dialog);
    await tap('明细');
    expect(find.byType(BillsPage), findsOneWidget);
    checkBill(rows().single, '买菜', 500);
    checkRow(rows().single, '¥5.00');
    expect(label('打车'), findsNothing);
  });
  scenario('B152 同额工资收入确认框可辨日期时分和备注', () async {
    await tap('收入');
    await addNote('第一笔');
    await save('500');
    await tap('昨天');
    await addNote('第二笔');
    await save('500');
    final y = ago(1);
    final target = find.ancestor(
      of: label('${y.month}/${y.day}·工资收入'),
      matching: under(queue, find.byType(Panel)),
    );
    await requestDelete(under(target, find.byTooltip('更多操作，工资收入')));
    checkSummary(rows().first);
    expect(under(dialog, label('第二笔')), findsOneWidget);
    expect(under(dialog, label('第一笔')), findsNothing);
    await closeModal('关闭');
    expect(rows(), hasLength(2));
  });
  scenario('B153 无备注地铁支出确认框只显示该笔摘要', () async {
    await choose('地铁');
    await save('2');
    await requestDelete(find.byTooltip('更多操作，地铁'));
    final row = rows().single;
    checkBill(row, '地铁', 200);
    checkSummary(row);
    expect(
      t.widgetList<Text>(under(dialog, find.byType(Text))).map((e) => e.data),
      [
        '删除这笔支出？',
        '地铁',
        '¥2.00',
        '${isoDay(today)}  ${clock(row.date)}',
        undoNotice,
        '取消',
        '确认删除',
      ],
    );
  });
  scenario('B155 中断删除三种方式都保留未保存编辑', () async {
    await breakfast();
    await recall('¥8.00');
    await keys('9');
    for (final way in ['关闭', '遮罩', '返回']) {
      await requestDelete(find.byTooltip('更多操作，早餐'));
      checkSummary(rows().single);
      await closeModal(way);
      expect(page, findsOneWidget);
      highlighted('¥8.00');
      value('9', '取消');
      checkBill(rows().single, '早餐', 800);
    }
  });
  scenario('B157 删除正在修改的唯一账单，确认原值并清空编辑态', () async {
    await tempEdit();
    await requestDelete(find.byTooltip('更多操作，早餐'));
    checkSummary(rows().single);
    expect(under(dialog, label('¥8.00')), findsOneWidget);
    expect(under(dialog, label('临时')), findsNothing);
    await tap('确认删除');
    expect(rows(), isEmpty);
    expect(queue, findsNothing);
    blank();
    expect(label('备注'), findsOneWidget);
    expect(label('清零'), findsOneWidget);
    expect(label('取消'), findsNothing);
  });
  scenario('B158 编辑早餐时删除打车不丢失早餐修改', () async {
    await pair();
    final id = rows().last.id;
    await recall('¥8.00');
    await keys('9');
    await remove('打车');
    highlighted('¥8.00');
    value('9', '取消');
    await tap('保存');
    expect(rows().single.id, id);
    checkBill(rows().single, '早餐', 900);
  });
  scenario('B159 删除已记不影响买菜新草稿和备注', () async {
    await breakfast();
    await choose('买菜');
    await keys('6');
    await addNote('青菜');
    await remove('早餐');
    expect(rows(), isEmpty);
    value('6', '保存');
    selected('生活开支', '买菜');
    await checkNote('青菜');
    await tap('保存');
    checkBill(rows().single, '买菜', 600, note: '青菜');
  });
  scenario('B160 两笔同额买菜核对备注只删晚市', () async {
    await choose('买菜');
    for (final note in ['早市', '晚市']) {
      await addNote(note);
      await save('10');
    }
    final morning = rows().last;
    final evening = rows().first;
    expect(label('已记 2 笔'), findsOneWidget);
    final buttons = under(queue, find.byTooltip('更多操作，买菜'));
    expect(buttons, findsNWidgets(2));
    await requestDelete(buttons.last);
    expect(under(dialog, label('早市')), findsOneWidget);
    await tap('取消', inView: dialog);
    await requestDelete(buttons.first);
    expect(under(dialog, label('晚市')), findsOneWidget);
    await tap('确认删除');
    expect(label('已记 1 笔'), findsOneWidget);
    expect(rows().single.id, morning.id);
    checkBill(rows().single, '买菜', 1000, note: '早市');
    await tap('撤销');
    expect(label('撤销'), findsNothing);
    expect(under(queue, label('已记 2 笔')), findsOneWidget);
    expect(under(queue, label('支出 ¥20.00')), findsOneWidget);
    expect(rows().map((r) => r.toJson()), [evening.toJson(), morning.toJson()]);
    await requestDelete(buttons.first);
    expect(under(dialog, label('晚市')), findsOneWidget);
    await tap('确认删除');
    expect(rows().single.toJson(), morning.toJson());
    expect(under(queue, label('支出 ¥10.00')), findsOneWidget);
  });
  scenario('B218 回填后直接运算使用原金额替换同一笔', () async {
    await breakfast(amount: '19');
    final id = rows().single.id;
    await recall('¥19.00');
    expect(
      controller().selection,
      const TextSelection(baseOffset: 0, extentOffset: 5),
    );
    await keys('+');
    value('19.00+', '=');
    await keys('2=');
    value('21.00', '保存');
    await tap('保存');
    expect(rows().single.id, id);
    checkBill(rows().single, '早餐', 2100);
  });
  scenario('B219 取消地铁编辑恢复原分类日期，再选前天打车新记', () async {
    await choose('地铁');
    await save('3');
    await recall('¥3.00');
    await keys('5+2');
    await tap('前天');
    await choose('打车');
    await addNote('临时');
    value('5+2', '=');
    selected('行车交通', '打车');
    checkDate(ago(2));
    await tap('取消');
    highlighted('¥3.00', false);
    blank();
    expect(active('常用 · 12'), isTrue);
    selected('行车交通', '地铁');
    checkDate(today);
    expect(label('备注'), findsOneWidget);
    checkBill(rows().single, '地铁', 300);
    await tap('前天');
    await choose('打车');
    await save('1');
    expect(rows(), hasLength(2));
    checkBill(rows().first, '打车', 100, date: ago(2));
    checkBill(rows().last, '地铁', 300);
  });

  scenario(
    'B161 从详情编辑完整回填上月买菜且本次已记为空',
    () async {
      expect(active('支出'), isTrue);
      selected('生活开支', '买菜');
      value('5.80', '保存');
      expect(label('取消'), findsOneWidget);
      expect(queue, findsNothing);
      checkDate(lastMonth());
      await calendar(lastMonth());
      await closeModal('关闭');
      await checkNote('菜钱');
    },
    via: '编辑这笔',
    prepare: () => seed('买菜', 580, date: lastMonth(), note: '菜钱'),
  );
  scenario(
    'B165 日期改前天保留原八点三十五分和账单身份',
    () async {
      final before = rows().single;
      final expected = ago(2).add(const Duration(hours: 8, minutes: 35));
      await tap('前天');
      await tap('保存');
      await tap('返回');
      expect(find.byType(DetailPage), findsOneWidget);
      expect(label('${isoDay(ago(2))} 08:35'), findsOneWidget);
      expect(rows().single.toJson(), {
        ...before.toJson(),
        'date': wallStamp(expected),
      });
    },
    via: '编辑这笔',
    prepare: () => seed(
      '地铁',
      200,
      date: ago(1).add(const Duration(hours: 8, minutes: 35)),
    ),
  );
  for (final (title, old, cents, target, groupName, price, expense, income) in [
    ('B166 买菜支出改奖金收入同一笔且支出归零', '买菜', 5000, '奖金收入', '职业收入', '+¥50.00', 0, 5000),
    ('B167 工资改打车并换金额同一笔且收入归零', '工资收入', 3000, '打车', '行车交通', '¥20.00', 2000, 0),
  ]) {
    scenario(
      title,
      () async {
        final id = rows().single.id;
        await tap(income > 0 ? '收入' : '支出');
        await choose(target);
        if (expense > 0) await keys('20');
        await tap('保存');
        await tap('返回');
        expect(label('$groupName / $target'), findsOneWidget);
        expect(label(price), findsOneWidget);
        expect(rows().single.id, id);
        checkBill(rows().single, target, expense + income);
        expect((rows().total(false), rows().total(true)), (expense, income));
      },
      via: '编辑这笔',
      prepare: () => seed(old, cents),
    );
  }
  Future<void> yesterdayGroceries() => seed('买菜', 900, date: ago(1));
  scenario(
    'B168 修改后继续新记，原详情只更新原账',
    () async {
      final id = rows().single.id;
      await save('8');
      expect(page, findsOneWidget);
      expect(label('已记 1 笔'), findsOneWidget);
      await save('6');
      expect(label('已记 2 笔'), findsOneWidget);
      await tap('返回');
      expect(label('¥8.00'), findsOneWidget);
      expect(t.widget<DetailPage>(find.byType(DetailPage)).id, id);
      expect(rows(), hasLength(2));
      checkBill(rows().first, '买菜', 600, date: ago(1));
      checkBill(rows().last, '买菜', 800, date: ago(1));
    },
    via: '编辑这笔',
    prepare: yesterdayGroceries,
  );
  scenario(
    'B169 取消详情修改后保留分类日期新记且原值不变',
    () async {
      final original = rows().single.toJson();
      await tap('前天');
      await group('行车交通');
      await choose('打车');
      await addNote('放弃');
      await tap('取消');
      blank();
      expect(label('备注'), findsOneWidget);
      checkDate(ago(2));
      selected('行车交通', '打车');
      await save('4');
      expect(rows(), hasLength(2));
      expect(rows().last.toJson(), original);
      checkBill(rows().first, '打车', 400, date: ago(2));
    },
    via: '编辑这笔',
    prepare: yesterdayGroceries,
  );
  scenario(
    'B170 编辑删空金额再返回原详情不删除原账',
    () async {
      final original = rows().single.toJson();
      await hit(backspace);
      blank();
      await tap('返回');
      expect(find.byType(DetailPage), findsOneWidget);
      expect(label('¥8.00'), findsOneWidget);
      expect(rows().single.toJson(), original);
    },
    via: '编辑这笔',
    prepare: () => seed('早餐', 800),
  );
  scenario(
    'B171 编辑已保存后从队列删除，原详情与明细同步',
    () async {
      final id = rows().single.id;
      await save('8');
      expect(rows().single.id, id);
      await remove('买菜');
      await tap('返回');
      expect(label('这笔账单已删除'), findsOneWidget);
      await back();
      expect(label('账单明细'), findsOneWidget);
      expect(find.byKey(ValueKey(id)), findsNothing);
      expect(label('这个账本还没有记录'), findsOneWidget);
      expect(rows(), isEmpty);
    },
    via: '编辑这笔',
    prepare: yesterdayGroceries,
  );
  scenario(
    'B173 复用历史工资带备注预选今天且原账时间不变',
    () async {
      final before = rows().single;
      expect(active('收入'), isTrue);
      selected('职业收入', '工资收入');
      value('3000.00', '清零');
      checkDate(today);
      await checkNote('工资');
      await tap('保存');
      expect(rows(), hasLength(2));
      expect(rows().last.toJson(), before.toJson());
      expect(rows().first.id, isNot(before.id));
      checkBill(rows().first, '工资收入', 300000, note: '工资');
    },
    via: '再记一笔',
    prepare: () => seed('工资收入', 300000, date: lastMonth(), note: '工资'),
  );
  Future<void> outbound() => seed('打车', 1800, date: lastMonth(), note: '去程');
  scenario(
    'B174 复用打车改回程和昨天，原去程未变',
    () async {
      final before = rows().single;
      await keys('9');
      await addNote('回程', edit: true);
      await tap('昨天');
      await tap('保存');
      expect(rows(), hasLength(2));
      expect(rows().last.toJson(), before.toJson());
      checkBill(rows().first, '打车', 900, date: ago(1), note: '回程');
    },
    via: '再记一笔',
    prepare: outbound,
  );
  scenario(
    'B175 复用清零后仍有备注，返回未改原账',
    () async {
      final before = rows().single;
      await tap('清零');
      blank();
      selected('行车交通', '打车');
      await checkNote('去程');
      await tap('返回');
      expect(t.widget<DetailPage>(find.byType(DetailPage)).id, before.id);
      expect(label('¥18.00'), findsOneWidget);
      expect(rows().single.toJson(), before.toJson());
    },
    via: '再记一笔',
    prepare: outbound,
  );
  Future<void> mergeConflict() async {
    final original = bill('打车', 100, date: lastMonth(), id: 'same', note: '本地');
    final incoming = bill(
      '打车',
      200,
      date: lastMonth(),
      id: original.id,
      note: '导入',
    );
    final local = store.book.copyWith(rows: [original]);
    final source = local.copyWith(rows: [incoming]);
    await store.replace(
      Backup.preview(local, Backup.encode(source, csv: false)).merged,
      expected: store.book,
    );
  }

  Future<List<Json>> exported() async {
    final book = store.book;
    final bytes = Backup.encode(book, csv: false);
    final dir = Directory.systemTemp.createTempSync('record-export-');
    try {
      final file = await t.runAsync(
        () => BackupFiles.snapshot(
          dir,
          book,
          Backup.filename(book, csv: false),
          bytes,
        ),
      );
      final json = jsonDecode(file!.readAsStringSync()) as Json;
      return (json['book']['rows'] as List).cast<Json>();
    } finally {
      dir.deleteSync(recursive: true);
    }
  }

  for (final (title, edit) in [
    ('B179 编辑合并副本保留冲突来源和编号', true),
    ('B180 再记合并副本生成独立且无冲突来源的新账', false),
  ]) {
    scenario(
      title,
      () async {
        final original = rows().first;
        final copy = rows().last;
        expect(copy.conflictOf, original.id);
        expect(copy.id, isNot(original.id));
        await tap('明细');
        await detail(copy);
        await tap(edit ? '编辑这笔' : '再记一笔');
        if (edit) await keys('9');
        await tap('保存');
        await tap('返回');
        await back();
        expect(find.byType(BillsPage), findsOneWidget);
        checkRow(original, '¥1.00');
        checkRow(copy, edit ? '¥9.00' : '¥2.00');
        final data = await exported();
        expect(data, hasLength(edit ? 2 : 3));
        expect(
          data.singleWhere((r) => r['id'] == original.id),
          original.toJson(),
        );
        expect(data.singleWhere((r) => r['id'] == copy.id), {
          ...copy.toJson(),
          if (edit) 'cents': 900,
        });
        if (!edit) {
          final item = data.singleWhere(
            (r) => r['id'] != copy.id && r['id'] != original.id,
          );
          expect(item.containsKey('conflictOf'), isFalse);
          expect(item['id'], isNotEmpty);
          expect(rows().first.id, item['id']);
          checkBill(rows().first, '打车', 200, note: '导入');
        }
      },
      via: null,
      prepare: mergeConflict,
    );
  }
  scenario('B181 明细进入仅改日期备注，返回后重开无草稿', () async {
    await tap('明细');
    await tap('记一笔');
    await tap('前天');
    await addNote('临时');
    await tap('返回');
    expect(label('放弃这笔记录？'), findsOneWidget);
    await tap('放弃填写');
    expect(find.byType(BillsPage), findsOneWidget);
    expect(rows(), isEmpty);
    await tap('记一笔');
    checkDate(today);
    blank();
    expect(label('备注'), findsOneWidget);
    expect(queue, findsNothing);
  }, via: null);
  scenario('B182 零元主键返回不保存', () async {
    await keys('0.00');
    value('0.00', '返回');
    await tap('返回');
    expect(page, findsNothing);
    expect(rows(), isEmpty);
  });
  scenario('B184 设置进入填金额备注再点左上返回可继续或放弃', () async {
    await tap('设置');
    await tap('记一笔');
    await keys('6');
    await addNote('未存');
    await hit(find.byType(RoundBack));
    expect(label('放弃这笔记录？'), findsOneWidget);
    await tap('继续填写');
    value('6', '保存');
    await checkNote('未存');
    await hit(find.byType(RoundBack));
    await tap('放弃填写');
    expect(dialog, findsNothing);
    expect(page, findsNothing);
    expect(label('账本与设置'), findsOneWidget);
    expect(rows(), isEmpty);
  }, via: null);
  scenario(
    'B185 系统返回中断算式并保留收入来源与季度',
    () async {
      await tap('统计');
      await tap('收入来源');
      await tap('季度');
      await tap('记一笔');
      await keys('6+2');
      value('6+2', '=');
      await back();
      expect(label('期间总收入'), findsOneWidget);
      for (final text in ['收入来源', '季度']) {
        expect(
          find.ancestor(
            of: label(text),
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.selected == true,
            ),
          ),
          findsOneWidget,
        );
      }
      checkBill(rows().single, '工资收入', 900);
    },
    via: null,
    prepare: () => seed('工资收入', 900),
  );
  scenario(
    'B186 编辑后系统返回原详情仍为昨天六元和原备注',
    () async {
      final before = rows().single;
      await keys('8');
      await addNote('新备注', edit: true);
      await back();
      expect(label('放弃这笔记录？'), findsOneWidget);
      await tap('放弃填写');
      await checkDetailDate(ago(1));
      expect(label('¥6.00'), findsOneWidget);
      expect(label('原备注'), findsOneWidget);
      expect(rows().single.toJson(), before.toJson());
    },
    via: '编辑这笔',
    prepare: () => seed('买菜', 600, date: ago(1), note: '原备注'),
  );
  scenario('B187 连记后放弃下一笔，重新进入没有队列和草稿', () async {
    await save('6');
    await save('8');
    await keys('9');
    await fromEntryToBills();
    expect(rows().map((e) => e.cents), [800, 600]);
    checkRow(rows().first, '¥8.00');
    checkRow(rows().last, '¥6.00');
    expect(label('¥9.00'), findsNothing);
    await tap('记一笔');
    blank();
    expect(queue, findsNothing);
  });
  scenario(
    'B188 新记支出后明细仍保留收起的本月收入与奖金搜索',
    () async {
      await tap('明细');
      await tap('收入');
      await chooseBillPeriod(t, '本月');
      await showBillFilters(t);
      final editor = under(billSearch, find.byType(EditableText));
      await t.enterText(billSearch, '奖金');
      await t.pumpAndSettle();
      await hideBillFilters(t);
      await tap('记一笔');
      await choose('打车');
      await save('6');
      await tap('返回');
      expect(active('收入'), isTrue);
      expect(find.byTooltip('筛选').hitTestable(), findsOneWidget);
      expect(label('全部分类'), findsNothing);
      expect(label('按时间 ↓'), findsNothing);
      expect(
        under(find.byTooltip('移除日期筛选'), label('本月至今')).hitTestable(),
        findsOneWidget,
      );
      expect(
        under(find.byTooltip('移除收支筛选'), label('仅收入')).hitTestable(),
        findsOneWidget,
      );
      expect(billSearch.hitTestable(), findsOneWidget);
      expect(controller(editor).text, '奖金');
      expectBillSummary('共 1 笔 · 收入 +¥8.00');
      expect(label('奖金收入'), findsOneWidget);
      expect(label('打车'), findsNothing);
      await showBillFilters(t);
      await hit(find.byTooltip('选择范围'));
      final choices = t.widgetList<StudioRangeChoice>(
        find.byType(StudioRangeChoice),
      );
      expect(choices.where((c) => c.selected).map((c) => c.title), ['本月']);
      await back();
      expect(controller(editor).text, '奖金');
      await tap('重置筛选');
      expectBillPeriod('全部日期', 4);
      expectBillSummary('共 4 笔 · 支出 ¥6.00 · 收入 +¥22.00');
      expect(controller(editor).text, isEmpty);
      expect(find.byTooltip('移除日期筛选'), findsNothing);
      expect(find.byTooltip('移除收支筛选'), findsNothing);
      checkRow(rows().first, '¥6.00');
      checkBill(rows().first, '打车', 600);
    },
    via: null,
    prepare: () => setRows([
      bill('奖金收入', 800),
      bill('工资收入', 900),
      bill('奖金收入', 500, date: lastMonth()),
    ]),
  );
  scenario('B189 模拟后台恢复后已记及未存买菜算式均保留', () async {
    await breakfast(amount: '2');
    await tap('昨天');
    await choose('买菜');
    await keys('8+3');
    await addNote('市场');
    await resume();
    expect(under(queue, label('¥2.00')), findsOneWidget);
    checkDate(ago(1));
    selected('生活开支', '买菜');
    value('8+3', '=');
    await checkNote('市场');
    await save('=');
    expect(rows(), hasLength(2));
    checkBill(rows().last, '早餐', 200);
    checkBill(rows().first, '买菜', 1100, date: ago(1), note: '市场');
  });

  // 仅在临时目录使用真实的 LedgerStore.open。Flutter 测试时钟与文件 I/O
  // 分离，先在未交付写入结果的帧内交互，再分段让出事件循环等待落盘。
  Future<void> waitFile(bool Function() finished) async {
    for (var i = 0; i < 100 && !finished(); i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(finished(), isTrue, reason: '临时账本写入没有结束');
  }

  Future<void> checkDisk() async {
    final reopened = (await t.runAsync(
      () => LedgerStore.open(store.directory!),
    ))!;
    expect(reopened.book.toJson(), store.book.toJson());
  }

  Future<void> diskSave(String n, int count) async {
    await save(n);
    await waitFile(() => rows().length == count);
    await checkDisk();
  }

  Future<void> failWrite(Future<void> Function() action) async {
    // 同名目录让原子替换的临时文件无法创建，解除后真实重试。
    final blocker = Directory('${store.directory!.path}/ledger.json.new')
      ..createSync();
    try {
      await action();
      await waitFile(() => label(writeError).evaluate().isNotEmpty);
      expect(label(writeError), findsOneWidget);
      await checkDisk();
    } finally {
      blocker.deleteSync();
    }
  }

  scenario('卸载应用树重开临时账本保留已记八元且不留草稿', () async {
    await choose('早餐');
    await diskSave('8', 1);
    expect(label('已记下「早餐 ¥8.00」'), findsOneWidget);
    await keys('12');
    value('12');
    await t.pump(const Duration(seconds: 2));
    await t.pumpWidget(const SizedBox.shrink());
    store = (await t.runAsync(() => LedgerStore.open(store.directory!)))!;
    await launch();
    await tap('明细');
    checkBill(rows().single, '早餐', 800);
    checkRow(rows().single, '¥8.00');
    await tap('记一笔');
    expect(queue, findsNothing);
    blank();
  }, disk: true);
  Future<void> beginSave(String n) async {
    await keys(n);
    await t.tap(label('保存'));
    await t.pump();
    expect(t.widget<TextField>(amount).enabled, isFalse);
  }

  scenario('B191 交付写入前重复保存数字退格均被阻止', () async {
    await beginSave('6');
    for (final button in [label('保存'), label('9'), backspace]) {
      await t.tapAt(t.getCenter(button));
      await t.pump();
      value('6');
      expect(rows(), isEmpty);
      expect(t.widget<TextField>(amount).enabled, isFalse);
    }
    await waitFile(() => rows().isNotEmpty);
    expect(rows().single.cents, 600);
    expect(label('已记 1 笔'), findsOneWidget);
    await checkDisk();
  }, disk: true);
  scenario('B192 写入七元尚未结束就退出仍只入账一次', () async {
    await beginSave('7');
    expect(rows(), isEmpty);
    await hit(find.byType(RoundBack));
    expect(find.byType(Overview), findsOneWidget);
    expect(page, findsNothing);
    await waitFile(() => rows().isNotEmpty);
    expect(dialog, findsNothing);
    expect(page, findsNothing);
    expect(label(writeError), findsNothing);
    await tap('明细');
    expect(rows().single.cents, 700);
    checkRow(rows().single, '¥7.00');
    await checkDisk();
  }, disk: true);
  scenario('B193 新记写入失败保留草稿，恢复后只记一笔', () async {
    await choose('买菜');
    await tap('昨天');
    await keys('6');
    await addNote('菜场');
    await failWrite(() => tap('保存'));
    expect(rows(), isEmpty);
    expect(queue, findsNothing);
    expect(find.textContaining('已记下'), findsNothing);
    value('6', '保存');
    selected('生活开支', '买菜');
    checkDate(ago(1));
    await checkNote('菜场');
    await tap('保存');
    await waitFile(() => rows().isNotEmpty);
    checkBill(rows().single, '买菜', 600, date: ago(1), note: '菜场');
    await checkDisk();
  }, disk: true);
  scenario('B194 编辑写入失败后可取消并再次回填原值', () async {
    await diskSave('6', 1);
    await recall('¥6.00');
    await keys('9');
    await failWrite(() => tap('保存'));
    value('9', '保存');
    highlighted('¥6.00');
    expect(find.textContaining('已保存'), findsNothing);
    await tap('取消');
    await recall('¥6.00');
    value('6.00', '取消');
    expect(rows().single.cents, 600);
  }, disk: true);
  scenario('B195 删除写入失败保留条目及笔数，重试后移除', () async {
    await choose('早餐');
    await diskSave('8', 1);
    await failWrite(() => remove('早餐'));
    expect(label('已记 1 笔'), findsOneWidget);
    expect(under(queue, label('¥8.00')), findsOneWidget);
    checkBill(rows().single, '早餐', 800);
    await remove('早餐');
    await waitFile(() => rows().isEmpty);
    expect(queue, findsNothing);
    await checkDisk();
  }, disk: true);
  scenario('B196 新增写入中查看上一笔不覆盖两笔账', () async {
    await diskSave('8', 1);
    final before = rows().single;
    await beginSave('9');
    // 写入期间回执会吸收点击，仍向上一笔金额的位置派发一次真实点击。
    await t.tapAt(t.getCenter(under(queue, label('¥8.00'))));
    await t.pump();
    value('9');
    expect(under(queue, label('取消修改')), findsNothing);
    expect(rows().single.id, before.id);
    await waitFile(() => rows().length > 1);
    blank();
    expect(under(queue, label('修改')).hitTestable(), findsNWidgets(2));
    expect(label('已记 2 笔'), findsOneWidget);
    expect(rows(), hasLength(2));
    expect(rows().last.toJson(), before.toJson());
    expect(rows().first.cents, 900);
    await checkDisk();
    await fromEntryToBills();
    checkRow(rows().first, '¥9.00');
    checkRow(rows().last, '¥8.00');
    expectBillSummary('共 2 笔 · 支出 ¥17.00');
  }, disk: true);

  // 使用逻辑像素的模拟视窗核对布局和交互。字体观感及系统读屏另需设备验收。
  void columns(int n) {
    final rects = [
      for (var i = 0; i < cells.evaluate().length; i++) t.getRect(cells.at(i)),
    ];
    expect(rects.map((r) => r.left).toSet(), hasLength(n));
    expect(
      rects.map((r) => r.top).toSet(),
      hasLength((rects.length / n).ceil()),
    );
    for (var i = 0; i < rects.length; i++) {
      expect(rects[i].left, rects[i % n].left);
      expect(rects[i].top, rects[i - i % n].top);
    }
  }

  void sameLine(List<Finder> elements) {
    final rects = elements.map(t.getRect).toList();
    for (var i = 1; i < rects.length; i++) {
      expect(rects[i].center.dy, closeTo(rects.first.center.dy, 1));
      expect(rects[i].left, greaterThan(rects[i - 1].right));
    }
  }

  Future<void> detailsRow() async {
    final buttons = [
      for (final text in [...quick, md(today), '备注']) label(text),
    ];
    for (final f in buttons) {
      expect(f.hitTestable(), findsOneWidget);
    }
    sameLine(buttons);
    expect(find.byIcon(Icons.calendar_month_outlined), findsNothing);
    expect(find.byIcon(Icons.edit_note_rounded), findsNothing);
    await tap('前天');
    checkDate(ago(2));
    await calendar(ago(2));
    await closeModal('关闭');
    await tap('备注');
    expect(note, findsOneWidget);
  }

  scenario('B200 小屏键面位置和每个按键响应', () async {
    final rows = [
      for (final digits in ['123', '456', '789', '.0'])
        digits.split('').map(label).toList(),
    ];
    rows.last.add(backspace);
    final right = [label('清零'), label('+'), label('−'), label('返回')];
    for (final row in rows) {
      sameLine(row);
    }
    for (var i = 1; i < 4; i++) {
      for (var col = 0; col < 3; col++) {
        expect(
          t.getCenter(rows[i][col]).dx,
          closeTo(t.getCenter(rows[0][col]).dx, 1),
        );
        expect(
          t.getCenter(rows[i][col]).dy,
          greaterThan(t.getCenter(rows[i - 1][col]).dy),
        );
      }
    }
    sameLine([...rows[0], right[0]]);
    sameLine([...rows[1], right[1], right[2]]);
    Rect panel(Finder child) =>
        t.getRect(find.ancestor(of: child, matching: find.byType(Panel)).first);
    final main = panel(right.last);
    expect(main.left, greaterThan(panel(backspace).right));
    expect(main.top, closeTo(panel(rows[2].first).top, 1));
    expect(main.bottom, closeTo(panel(rows[3].first).bottom, 1));
    var entered = '';
    for (final key in '123456789.0'.split('')) {
      await keys(key);
      entered += key;
      value(entered);
    }
    await hit(backspace);
    value('123456789.');
    await tap('清零');
    blank();
    await keys('3+2-1=');
    value('4.00', '保存');
    await tap('保存');
    expect(store.book.rows.single.cents, 400);
  }, size: compact);
  Finder prompt() => under(header, find.textContaining('记下这一笔，把日子过得更清晰'));
  scenario('B201 紧凑页有队列时隐藏提示，删空后恢复', () async {
    await choose('地铁');
    expect(prompt(), findsOneWidget);
    await save('2');
    expect(prompt(), findsNothing);
    expect(label('已记 1 笔').hitTestable(), findsOneWidget);
    expect(cells.hitTestable(), findsNWidgets(12));
    columns(4);
    await remove('地铁');
    expect(queue, findsNothing);
    expect(prompt(), findsOneWidget);
  }, size: compact);
  scenario('B202 大屏连记同时显示提示队列及同行日期备注', () async {
    await choose('地铁');
    await save('2');
    await keys('3');
    value('3', '保存');
    expect(prompt(), findsOneWidget);
    expect(label('已记 1 笔').hitTestable(), findsOneWidget);
    sameLine([
      for (final text in [...quick, md(today), '备注']) label(text),
    ]);
    expect(backspace.hitTestable(), findsOneWidget);
  }, size: const Size(390, 844));
  scenario('B204 极窄窗口三列常用可滑至末格并保存手机话费', () async {
    columns(3);
    await t.drag(grid, const Offset(0, -220));
    await t.pumpAndSettle();
    await choose('手机话费');
    await save('9');
    checkBill(rows().single, '手机话费', 900);
  }, size: const Size(280, 590));
  scenario('B205 交通组独立上滑选违章罚款不带动表单', () async {
    await keys('7');
    await group('行车交通');
    expect(active('行车交通 · 16'), isTrue);
    final fixed = [amount, label('前天'), label('备注'), label('1'), backspace];
    final before = fixed.map(t.getRect).toList();
    expect(under(grid, label('违章罚款')).hitTestable(), findsNothing);
    await t.drag(grid, const Offset(0, -170));
    await t.pumpAndSettle();
    expect(fixed.map(t.getRect), before);
    await choose('违章罚款');
    selected('行车交通', '违章罚款');
    value('7');
    // 选中更长的名称时金额框的右边界可以自适应，左上角和其他控件应原地不动。
    expect(t.getTopLeft(amount), before.first.topLeft);
    expect(fixed.skip(1).map(t.getRect), before.skip(1));
    for (final target in fixed) {
      expect(target.hitTestable(), findsOneWidget);
    }
  }, size: compact);
  scenario('B206 模拟超短窗口和底部手势区，外层滚动可连记两笔', () async {
    t.view.padding = const FakeViewPadding(bottom: 22);
    t.view.systemGestureInsets = const FakeViewPadding(bottom: 22);
    await t.pumpAndSettle();
    Future<void> edge(double dy) async {
      await t.dragFrom(const Offset(6, 220), Offset(0, dy));
      await t.pumpAndSettle();
    }

    for (final n in ['1', '2']) {
      expect(find.byType(RoundBack).hitTestable(), findsOneWidget);
      await edge(-200);
      await keys(n);
      final saveButton = find
          .ancestor(of: label('保存'), matching: find.byType(Panel))
          .first;
      expect(t.getRect(saveButton).bottom, lessThanOrEqualTo(458));
      await tap('保存');
      await edge(200);
      expect(label('已记 $n 笔').hitTestable(), findsOneWidget);
    }
    expect(rows().map((r) => r.cents), [200, 100]);
    expect(under(queue, label('¥2.00')).hitTestable(), findsOneWidget);
    expect(under(queue, label('¥1.00')), findsNothing);
    await openReceipts(2);
    expect(under(sheet, label('支出 ¥3.00')), findsOneWidget);
    for (final text in ['¥1.00', '¥2.00']) {
      expect(under(allReceipts, label(text)).hitTestable(), findsOneWidget);
    }
  }, size: const Size(360, 480));
  scenario('B207 窄屏快捷日期月日备注同行且隐藏图标可点', detailsRow, size: const Size(320, 640));
  final longGroup = '长' * 40, longLeaf = '类' * 40;
  scenario(
    'B208 模拟大字号长分类省略且不遮挡金额与日期',
    () async {
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpAndSettle();
      await choose(longLeaf);
      await type('999999999.99');
      value('999999999.99', '保存');
      for (final name in [longGroup, longLeaf]) {
        final text = under(header, label(name));
        expect(t.widget<Text>(text).overflow, TextOverflow.ellipsis);
        expect(t.renderObject<RenderParagraph>(text).didExceedMaxLines, isTrue);
        expect(t.getRect(amount).overlaps(t.getRect(text)), isFalse);
      }
      expect(
        t.getRect(amount).bottom,
        lessThan(t.getRect(label(md(today))).top),
      );
      await detailsRow();
    },
    size: const Size(390, 844),
    prepare: () => store.setCategories([
      for (final c in store.book.categories)
        Category(
          id: c.id,
          icon: c.icon,
          income: c.income,
          parentId: c.parentId,
          name: switch (c.name) {
            '生活开支' => longGroup,
            '买菜' => longLeaf,
            _ => c.name,
          },
        ),
    ]),
  );
  scenario('B210 模拟系统键盘遮挡时隐藏队列和数字键，收起恢复', () async {
    await save('8');
    await keys('7');
    await tap('备注');
    await keyboard(280);
    expect(queue, findsNothing);
    expect(backspace, findsNothing);
    expect(under(page, label('1')), findsNothing);
    await t.enterText(note, '草稿');
    await tap('完成');
    await keyboard(0);
    expect(under(queue, label('¥8.00')).hitTestable(), findsOneWidget);
    expect(backspace.hitTestable(), findsOneWidget);
    value('7', '保存');
    await checkNote('草稿');
  }, size: compact);
  scenario('B211 模拟键盘上方不足三百像素可滚到完成并保存', () async {
    await keys('6');
    await tap('备注');
    await keyboard(240);
    const lines = '第一行\n第二行\n第三行\n第四行';
    await t.enterText(note, lines);
    await t.pumpAndSettle();
    await t.drag(
      under(dialog, find.byType(SingleChildScrollView)).first,
      const Offset(0, -220),
    );
    await t.pumpAndSettle();
    await tap('完成');
    await keyboard(0);
    final viewport = under(page, find.byType(SingleChildScrollView)).first;
    final start = t.getTopLeft(viewport) + const Offset(6, 200);
    final before = t.getRect(label('保存'));
    await t.dragFrom(start, const Offset(0, -180));
    await t.pumpAndSettle();
    expect(t.getRect(label('保存')).top, lessThan(before.top));
    await tap('保存');
    expect((rows().single.cents, rows().single.note), (600, lines));
  }, size: const Size(640, 470));
  scenario('B212 模拟横竖切换保留已记和正在填写的第二笔', () async {
    await breakfast();
    await choose('买菜');
    await tap('昨天');
    await keys('7');
    await tap('备注');
    await t.enterText(note, '草稿');
    for (final size in [const Size(844, 390), const Size(390, 844)]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(controller(noteField).text, '草稿');
      expect(label('已记 1 笔'), findsOneWidget);
      selected('生活开支', '买菜');
      value('7');
    }
    await t.enterText(note, '修改后');
    await tap('完成');
    checkDate(ago(1));
    await tap('保存');
    expect(rows(), hasLength(2));
    checkBill(rows().first, '买菜', 700, date: ago(1), note: '修改后');
    checkBill(rows().last, '早餐', 800);
  }, size: const Size(390, 844));
  scenario('语义树标明金额输入、日期和分类选中状态及退格删除目标', () async {
    await tap('昨天');
    await choose('早餐');
    expect(find.bySemanticsLabel(RegExp('金额输入')), findsOneWidget);
    for (final element in [label('昨天'), under(grid, label('早餐'))]) {
      expect(
        t.semantics.find(element),
        isSemantics(
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          hasTapAction: true,
          label: t.widget<Text>(element).data!,
        ),
      );
    }
    expect(find.bySemanticsLabel('退格'), findsOneWidget);
    await save('5');
    final more = find.byTooltip('更多操作，早餐');
    expect(t.semantics.find(more).tooltip, '更多操作，早餐');
    await hit(more);
    expect(find.bySemanticsLabel(RegExp('删除这笔账单')), findsOneWidget);
  }, semantics: true);

  Future<void> lunchSalary() async {
    await group('一日三餐');
    await choose('中餐');
    await keys('18');
    await addNote('Lunch');
    await tap('保存');
    await tap('收入');
    await choose('工资收入');
    await save('200');
    expect(label('已记 2 笔'), findsOneWidget);
    checkBill(rows().last, '中餐', 1800, note: 'Lunch');
    checkBill(rows().first, '工资收入', 20000);
  }

  Future<void> monthly(int count, int expense, int balance, {int? left}) async {
    expect(find.byType(Overview), findsOneWidget);
    expect(label('$count 笔 ›'), findsOneWidget);
    expect(rows(), hasLength(count));
    expect(rows().total(false), expense * 100);
    expect(rows().total(true), 20000);
    if (left != null) expect(label('剩余 ¥$left.00'), findsOneWidget);
    await tap('统计');
    await tap('收支结余');
    await tap('本月');
    expect(label('净结余（收入减支出）'), findsOneWidget);
    expect(label('+¥$balance.00'), findsWidgets);
    expect(label('¥$expense.00'), findsWidgets);
    expect(label('+¥200.00'), findsWidgets);
  }

  scenario('B214 午餐与工资连记后核对本月收支结余和预算', () async {
    await lunchSalary();
    await tap('返回');
    await monthly(2, 18, 182, left: 82);
  }, prepare: () => store.setBudget(10000));
  scenario('B215 队列更正午餐后本月仍两笔且结余更新', () async {
    await lunchSalary();
    final id = rows().last.id;
    await recall('¥18.00');
    await save('15');
    expect(rows().first.id, id);
    checkBill(rows().first, '中餐', 1500, note: 'Lunch');
    await tap('返回');
    await monthly(2, 15, 185);
  });
  scenario(
    'B216 详情复用午餐后本月三笔并扣减预算',
    () async {
      await tap('明细');
      await detail(rows().first);
      await tap('再记一笔');
      await tap('保存');
      await tap('返回');
      await back();
      await tap('概览');
      await monthly(3, 30, 170, left: 70);
    },
    via: null,
    prepare: () async {
      await store.setBudget(10000);
      await setRows([bill('中餐', 1500), bill('工资收入', 20000)]);
    },
  );
  scenario('B217 队列改至上月末，同一笔支出离开本月明细', () async {
    await choose('中餐');
    await save('18');
    final id = rows().single.id;
    await recall('¥18.00');
    await calendar(today);
    await month(-1);
    final prior = DateTime(today.year, today.month, 0);
    await pickDay(prior);
    await tap('保存');
    expect(label('已记 1 笔'), findsOneWidget);
    expect(
      under(queue, label('${prior.month}/${prior.day}·中餐')),
      findsOneWidget,
    );
    expect(rows().single.id, id);
    checkBill(rows().single, '中餐', 1800, date: prior);
    await fromEntryToBills();
    checkRow(rows().single, '¥18.00');
    await detail(rows().single);
    await checkDetailDate(prior);
    await back();
    await chooseBillPeriod(t, '本月');
    expectBillSummary('共 0 笔 · 支出 ¥0.00');
    expect(find.byKey(ValueKey(id)), findsNothing);
  });
}
