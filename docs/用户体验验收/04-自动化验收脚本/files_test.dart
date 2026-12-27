// Flutter Widget 验收。文件选择器用替身，账本、快照和另存副本都在临时目录。
// 读取失败、空间不足和断网用例在各自的 Zone 内模拟故障。
// 重开指卸载 Widget 再从磁盘打开 LedgerStore，不模拟操作系统杀进程。
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'navigation.dart';

import 'package:shunshou_ledger/domain/backup.dart';
import 'package:shunshou_ledger/data/local/backup_files.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/presentation/shared/ui.dart';

const _json = 'JSON 完整账本';
const _csv = 'CSV 账单明细';
const _merge = '合并去重（推荐）';
const _replace = '覆盖当前账本';
const _confirm = '确认覆盖当前账本？';
const _csvInfo = '将替换全部流水，保留现有预算和分类，并补充缺少的分类。';
const _ioError = '操作失败，请检查文件和可用空间后重试';
const _header = '交易类型,日期,分类,子分类,金额,备注,流水编号';
const _simple = '交易类型,日期,分类,金额,备注';
const _limit = 32 * 1024 * 1024;
final _today = DateTime.now();
final _year = _today.year;
final _thisMonth = DateTime(_year, _today.month, 1, 8, 15);
final _last = DateTime(_year - 1, 12, 31, 23, 59, 59);
String _annual(int n) => '仅 $_year 年（$n 笔）';
String _all(int n) => '全部记录（$n 笔）';
String _jsonInfo(String change) => '将替换全部流水、分类和图标。月预算：$change。';

Category _cat(
  String id,
  String name, {
  String? parent,
  bool income = false,
  String icon = 'group0.0',
}) =>
    Category(id: id, name: name, parentId: parent, income: income, icon: icon);
final _meals = [
  _cat('g', '一日三餐'),
  _cat('b', '早餐', parent: 'g'),
  _cat('l', '中餐', parent: 'g', icon: 'group0.1'),
  _cat('d', '晚餐', parent: 'g', icon: 'group0.2'),
  _cat('i', '工作', income: true),
  _cat('s', '工资', income: true, parent: 'i'),
];
final _camp = [
  _cat('camp', '露营', icon: 'group0.1'),
  _cat('tent', '帐篷', parent: 'camp', icon: 'group0.2'),
];
final _custom = [
  ..._camp,
  _cat('extra', '旅行用品'),
  for (final c in _meals.reversed)
    if (c.id == 'b') _cat('b', '早餐', parent: 'g', icon: 'group0.1') else c,
];
Tx _tx(
  String id, {
  DateTime? at,
  int cents = 1000,
  String? cat,
  bool income = false,
  String note = '',
}) => Tx(
  id: id,
  categoryId: cat ?? (income ? 's' : 'b'),
  income: income,
  cents: cents,
  date: at ?? _thisMonth,
  note: note,
);
Book _book({
  String id = 'home',
  String name = '家庭账本',
  int budget = 80000,
  List<Category>? cats,
  List<Tx> rows = const [],
}) => Book(
  id: id,
  name: name,
  created: DateTime(2020, 2, 1),
  budget: budget,
  categories: cats ?? _meals,
  rows: rows,
);
final _old = _tx('old', note: '本地');
final _pay = _tx('pay', income: true, cents: 10000);
final _local = _book(rows: [_old]);
final _other = _book(
  id: 'other',
  name: '乙',
  budget: 90000,
  cats: _custom,
  rows: [_tx('other', cat: 'tent', note: '双人帐')],
);
Uint8List _bytes(Book b, {bool csv = false}) => Backup.encode(b, csv: csv);
String _name(File f) => f.uri.pathSegments.last;
Json _read(File f) => jsonDecode(f.readAsStringSync()) as Json;
void _full(File f, Book expected) {
  expect(_read(f), {'version': 1, 'book': expected.toJson()});
}

Finder _inSheet(Finder f) =>
    find.descendant(of: find.byType(BottomSheet), matching: f);
void _selected(String label) {
  final row = find.ancestor(of: find.text(label), matching: find.byType(Panel));
  expect(
    find.descendant(of: row, matching: find.byIcon(Icons.radio_button_checked)),
    findsOneWidget,
  );
}

class _Picker extends FilePicker {
  _Picker(this.root);
  final Directory root;
  PlatformFile? next;
  int picks = 0, saves = 0;
  bool? multiple, withBytes;
  FileType? type;
  Completer<void>? hold;
  final copies = <File>[];

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    picks++;
    multiple = allowMultiple;
    withBytes = withData;
    this.type = type;
    return next == null ? null : FilePickerResult([next!]);
  }

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    saves++;
    if (hold != null) await hold!.future;
    final dir = root.createTempSync('copy-');
    final file = File('${dir.path}/$fileName')..writeAsBytesSync(bytes!);
    copies.add(file);
    return file.path;
  }
}

class _Flow {
  _Flow(this.t);
  final WidgetTester t;
  final root = Directory.systemTemp.createTempSync('ledger-files-');
  late final dir = Directory('${root.path}/app')..createSync();
  late final picker = _Picker(root);
  late LedgerStore store;
  Book get book => store.book;
  File get ledger => File('${dir.path}/ledger.json');

  Future<void> start({
    Book? local,
    List<Book> others = const [],
    Map<String, Uint8List> snapshots = const {},
  }) async {
    final current = local ?? _local;
    ledger.writeAsStringSync(
      jsonEncode({
        'version': 2,
        'active': current.id,
        'books': [current.toJson(), for (final b in others) b.toJson()],
      }),
    );
    await t.runAsync(() async {
      for (final e in snapshots.entries) {
        await BackupFiles.snapshot(dir, current, e.key, e.value);
      }
    });
    await reopen();
  }

  Future<void> reopen() async {
    await t.pumpWidget(const SizedBox.shrink());
    store = (await t.runAsync(() => LedgerStore.open(dir)))!;
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
    await tap('设置');
    await count((await history()).length);
  }

  Future<List<File>> history([Book? owner]) async =>
      (await t.runAsync(() => BackupFiles.history(dir, owner ?? book)))!;

  // pumpAndSettle 只推进 Flutter 时钟。真实文件操作完成后再等动画结束。
  Future<void> advanceUntil(bool Function() ready) async {
    for (var i = 0; i < 250 && !ready(); i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 4)),
      );
      await t.pump();
    }
  }

  Future<void> wait(Finder finder) async {
    await advanceUntil(() => finder.evaluate().isNotEmpty);
    if (finder.evaluate().isEmpty) {
      debugPrint(
        '当前页面 ${t.widgetList<Text>(find.byType(Text)).map((w) => w.data)}',
      );
      debugPrint(
        '内存流水 ${book.rows.map((v) => v.id)}，磁盘流水 ${_read(ledger)['books'][0]['rows']}',
      );
    }
    expect(finder, findsWidgets);
    await t.pumpAndSettle();
  }

  Future<void> count(int n) async {
    await wait(find.text('$n 份'));
    expect(await history(), hasLength(n));
  }

  Future<void> visible(Finder f) async {
    if (f.hitTestable().evaluate().isEmpty) {
      await t.ensureVisible(f.first);
      await t.pumpAndSettle();
    }
    expect(f.hitTestable(), findsWidgets);
  }

  Future<void> press(Finder f) async {
    await visible(f);
    await t.tap(f.hitTestable().first);
    await t.pumpAndSettle();
  }

  Future<void> tap(String label) => press(find.text(label));
  Future<void> toast(String message) async {
    await wait(find.text(message));
    expect(find.text(message), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(find.text(message), findsNothing);
  }

  Future<void> dismiss(String method) async {
    switch (method) {
      case '关闭':
        await press(find.byTooltip('关闭'));
      case '遮罩':
        await t.tapAt(const Offset(6, 8));
      case '返回':
        await systemBack();
      case '下滑':
        final top = t.getTopLeft(find.byType(BottomSheet));
        await t.flingFrom(
          top + const Offset(125, 16),
          const Offset(0, 600),
          1500,
        );
    }
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing, reason: method);
    expect(find.byType(BottomSheet), findsNothing, reason: method);
    expect(find.text('账本与设置'), findsOneWidget);
  }

  Future<void> change(Future<void> Function(LedgerStore) action) async {
    await t.runAsync(() => action(store));
    await t.pumpAndSettle();
  }

  Future<void> switchTo(String name, int n) async {
    await tap('当前账本 · 点击切换或新建 ›');
    await press(_inSheet(find.text(name)));
    await wait(find.text('当前账本 · 点击切换或新建 ›').hitTestable());
    await count(n);
    expect(book.name, name);
  }

  Future<void> pick(PlatformFile? file) async {
    picker.next = file;
    final before = picker.picks;
    await tap('从本地文件导入');
    expect(picker.picks, before + 1);
    expect(
      (picker.type, picker.multiple, picker.withBytes),
      (FileType.any, false, false),
    );
  }

  Future<void> choose(Uint8List bytes, {String name = '账单.json'}) =>
      pick(PlatformFile(name: name, size: bytes.length, bytes: bytes));
  Future<void> fromFile(File file) async {
    await pick(
      PlatformFile(name: _name(file), path: file.path, size: file.lengthSync()),
    );
    await preview(_name(file));
  }

  Future<void> preview(String name) async {
    await wait(find.text('导入预览'));
    expect(_inSheet(find.text(name)), findsOneWidget);
    _selected(_merge);
  }

  Future<void> external(Book source, {bool csv = false}) async {
    final name = csv ? '账单.csv' : '账单.json';
    await choose(_bytes(source, csv: csv), name: name);
    await preview(name);
  }

  Future<void> table(String text) async {
    await choose(utf8.encode(text), name: '流水.csv');
    await preview('流水.csv');
  }

  Future<void> snapshot(String name) async {
    await tap(name);
    await preview(name);
  }

  void numbers(int added, int duplicates, int categories) {
    _selected(_merge);
    expect(find.text('识别到 $added 笔新记录 · 跳过 $duplicates 笔重复'), findsOneWidget);
    expect(find.text('新增 $categories 个分类，现有预算与流水保持不变。'), findsOneWidget);
  }

  Future<void> merge(
    int added, {
    int duplicates = 0,
    int categories = 0,
  }) async {
    numbers(added, duplicates, categories);
    await tap('确认导入');
    expect(find.text(_confirm), findsNothing);
    await toast('已导入 $added 笔新记录，新增 $categories 个分类');
  }

  Future<void> replacePreview(int n, String info) async {
    await tap(_replace);
    _selected(_replace);
    expect(
      find.text('将用 $n 笔记录覆盖「${book.name}」的 ${book.rows.length} 笔记录'),
      findsOneWidget,
    );
    expect(find.text(info), findsOneWidget);
  }

  Future<void> second(String info) async {
    await tap('确认导入');
    expect(find.text(_confirm), findsOneWidget);
    expect(find.text('「${book.name}」$info\n覆盖前会保留完整快照。'), findsOneWidget);
    expect(find.text('确认覆盖'), findsOneWidget);
  }

  Future<void> restore(int n, String info) async {
    final before = book;
    final countBefore = (await history()).length;
    await replacePreview(n, info);
    await second(info);
    expect(book, same(before));
    expect(await history(), hasLength(countBefore));
    await tap('确认覆盖');
    await toast('已恢复 $n 笔流水');
    await count(countBefore + 1);
    _full((await history()).first, before);
  }

  Future<void> rejected(String message, {int backups = 0}) async {
    await toast(message);
    expect(find.text('导入预览'), findsNothing);
    expect(find.text(_replace), findsNothing);
    expect(find.text('确认导入'), findsNothing);
    unchanged(_local, backups);
    await count(backups);
  }

  Future<void> invalid(
    Uint8List bytes,
    String message, {
    String name = '坏账单.json',
    int backups = 0,
  }) async {
    final original = ledger.readAsBytesSync();
    await choose(bytes, name: name);
    await rejected(message, backups: backups);
    expect(ledger.readAsBytesSync(), original);
  }

  Future<void> badCsv(String text, String error, {int backups = 0}) =>
      invalid(utf8.encode(text), error, name: '坏账单.csv', backups: backups);
  void unchanged(Book before, int backups) {
    expect(book.toJson(), before.toJson());
    expect(
      (_read(ledger)['books'] as List).singleWhere((b) => b['id'] == before.id),
      before.toJson(),
    );
    expect(find.text('$backups 份'), findsOneWidget);
    expect(find.textContaining('已恢复 '), findsNothing);
    expect(find.textContaining('已导入 '), findsNothing);
  }

  String filename({bool csv = false, bool annual = false}) {
    _selected(csv ? _csv : _json);
    final scope = annual
        ? _annual(book.rows.where((r) => r.date.year == _year).length)
        : _all(book.rows.length);
    expect(t.widget<Pill>(find.widgetWithText(Pill, scope)).active, isTrue);
    final f = _inSheet(find.textContaining('顺手记_'));
    final name = t.widget<Text>(f).data!;
    final prefix = '顺手记_${book.name}_${annual ? _year : '全部'}_';
    expect(name, startsWith(prefix));
    expect(
      name.substring(prefix.length),
      matches(
        RegExp(r'^\d{4}-\d{2}-\d{2}_\d{6}\.' + (csv ? 'csv' : 'json') + r'$'),
      ),
    );
    return name;
  }

  Future<String> generate({bool csv = false, bool annual = false}) async {
    await tap('生成本地备份');
    if (csv) await tap(_csv);
    if (annual) {
      await tap(_annual(book.rows.where((r) => r.date.year == _year).length));
    }
    final name = filename(csv: csv, annual: annual);
    final size = t.widget<Text>(find.textContaining(' KB · ')).data!;
    await tap('立即备份');
    await wait(find.text('已生成本地快照'));
    expect(_inSheet(find.text(name)), findsOneWidget);
    expect(find.text('卸载应用会移除本机快照，建议另存一份。文件内含原始账目，请妥善保管。'), findsOneWidget);
    expect(find.text('另存到文件夹').hitTestable(), findsOneWidget);
    expect(find.text('完成').hitTestable(), findsOneWidget);
    final saved = (await history()).first;
    expect(_name(saved), name);
    expect(
      size,
      '${(saved.lengthSync() / 1024).toStringAsFixed(1)} KB · 生成后可另存到设备文件夹',
    );
    return name;
  }

  Future<File> export({bool csv = false, bool annual = false}) async {
    final name = await generate(csv: csv, annual: annual);
    await tap('另存到文件夹');
    await toast('已保存到所选位置');
    final file = picker.copies.last;
    expect(_name(file), name);
    expect(file.readAsBytesSync(), (await history()).first.readAsBytesSync());
    return file;
  }
}

void _case(String title, Future<void> Function(_Flow) body) {
  testWidgets(title, (t) async {
    final f = _Flow(t);
    addTearDown(() => f.root.deleteSync(recursive: true));
    FilePicker.platform = f.picker;
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(420, 1100);
    addTearDown(t.view.reset);
    await body(f);
  });
}

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  _storage();
  _exports();
  _selections();
  _previews();
  _merges();
  _restores();
  _csvRules();
  _invalidFormats();
}

void _exports() {
  _case('首次进入设置引导生成第一份快照', (f) async {
    await f.start();
    await f.count(0);
    f.t.view.physicalSize = const Size(390, 760);
    await f.t.pumpAndSettle();
    await f.t.drag(find.byType(ListView), const Offset(0, -450));
    await f.t.pumpAndSettle();
    expect(find.text('最近本地快照').hitTestable(), findsOneWidget);
    expect(find.text('暂无手动或保护快照，点「生成本地备份」可另存一份').hitTestable(), findsOneWidget);
  });
  _case('筛选只看收入后备份仍按当前账本全量统计', (f) async {
    final a = _book(
      name: '甲',
      rows: [
        _old,
        _pay,
        _tx('去年', at: _last),
      ],
    );
    await f.start(local: a, others: [_other]);
    await f.tap('明细');
    await f.tap('收入');
    expect(find.text('共 1 笔 · 收入 +¥100.00'), findsOneWidget);
    await f.tap('设置');
    await f.tap('生成本地备份');
    f.filename();
    expect(find.text(_all(3)), findsOneWidget);
    expect(find.text(_annual(2)), findsOneWidget);
  });
  _case('切到空年再回全部仍为 JSON，必须重新选 CSV', (f) async {
    await f.start(
      local: _book(rows: [_tx('去年', at: _last)]),
    );
    await f.tap('生成本地备份');
    await f.tap(_csv);
    f.filename(csv: true);
    await f.tap(_annual(0));
    await f.tap(_csv);
    f.filename(annual: true);
    expect(find.text('所选范围没有流水，可备份 JSON'), findsOneWidget);
    expect(find.textContaining('.csv'), findsNothing);
    await f.tap(_all(1));
    f.filename();
    await f.tap(_csv);
    f.filename(csv: true);
  });
  _case('跨年切换保留 CSV，改选 JSON 保留本年，取消后重置', (f) async {
    await f.start(
      local: _book(
        rows: [
          _old,
          _tx('去年', at: _last),
        ],
      ),
      snapshots: {'原件.json': _bytes(_local)},
    );
    await f.tap('生成本地备份');
    await f.tap(_csv);
    await f.tap(_annual(1));
    f.filename(csv: true, annual: true);
    await f.tap(_json);
    f.filename(annual: true);
    await f.tap(_csv);
    f.filename(csv: true, annual: true);
    await f.tap('取消');
    await f.count(1);
    expect(_name((await f.history()).single), '原件.json');
    await f.tap('生成本地备份');
    f.filename();
    expect(f.picker.saves, 0);
  });
  _case('关闭遮罩下滑返回均可退出生成面板及结果面板', (f) async {
    await f.start();
    const exits = ['关闭', '遮罩', '下滑', '返回'];
    for (final method in exits) {
      await f.tap('生成本地备份');
      f.filename();
      await f.dismiss(method);
      await f.count(0);
      expect(f.picker.saves, 0);
    }
    for (final (i, method) in exits.indexed) {
      final name = await f.generate();
      await f.dismiss(method);
      await f.count(i + 1);
      expect(find.text(name), findsWidgets);
      expect(f.picker.saves, 0);
      _full((await f.history()).first, _local);
    }
  });
  for (final width in [320.0, 280.0]) {
    _case('${width.toInt()} 宽小屏备份横滑切范围并滚动到文件名、大小和操作按钮', (f) async {
      await f.start(
        local: _book(name: '很长的账本名称' * 3, rows: [_old]),
      );
      await f.tap('生成本地备份');
      final t = f.t;
      t.view.physicalSize = Size(width, 390);
      await t.pumpAndSettle();
      final strip = _inSheet(find.byType(Strip));
      await f.visible(find.text(_all(1)));
      await t.drag(strip, const Offset(-160, 0));
      await t.pumpAndSettle();
      await f.tap(_annual(1));
      final name = f.filename(annual: true);
      await t.drag(find.text(_json), const Offset(0, -230));
      await t.pumpAndSettle();
      for (final label in [
        find.text(name),
        find.textContaining(' KB · '),
        find.text('取消'),
        find.text('立即备份'),
      ]) {
        expect(label.hitTestable(), findsOneWidget);
      }
      await t.drag(find.text(name), const Offset(0, 180));
      await t.pumpAndSettle();
      expect(find.text(_json).hitTestable(), findsOneWidget);
      await f.tap('取消');
      expect(find.byType(BottomSheet), findsNothing);
    });
  }
  _case('旅行账本全部 JSON 与本年 CSV 的文件名和实际大小', (f) async {
    final source = _book(
      name: '旅行',
      cats: _custom,
      rows: [
        _tx('last', at: _last),
        _tx('long', income: true, note: '三日行程' * 480),
      ],
    );
    await f.start(local: source, others: [_other]);
    _full(await f.export(), source);
    final csv = await f.export(csv: true, annual: true);
    expect(csv.readAsStringSync(), contains('三日行程' * 480));
    expect(csv.readAsStringSync(), isNot(contains('last')));
  });
  _case('全部 JSON 仅含甲账本跨年账目和完整配置，完成后重开仍可预览', (f) async {
    final a = _book(
      name: '甲',
      cats: _custom,
      rows: [
        _old,
        _pay,
        _tx('去年', at: _last, note: '甲的旧账'),
      ],
    );
    await f.start(
      local: a,
      others: [_other],
      snapshots: {'历史.json': _bytes(_local)},
    );
    await f.count(1);
    final name = await f.generate();
    await f.tap('完成');
    await f.reopen();
    await f.count(2);
    expect(f.picker.saves, 0);
    expect(_name((await f.history()).first), name);
    await f.snapshot(name);
    f.numbers(0, 3, 0);
    await f.tap('取消');
    final copy = await f.export();
    _full(copy, a);
    expect(copy.readAsStringSync(), isNot(contains('双人帐')));
    expect(copy.readAsStringSync(), isNot(contains('历史.json')));
  });
  _case('没有流水的 JSON 副本仍含八百元预算与旅行用品', (f) async {
    final empty = _book(cats: _custom);
    await f.start(local: empty);
    final copy = await f.export();
    _full(copy, empty);
    final data = _read(copy)['book'];
    expect(data['rows'], isEmpty);
    expect(data['budget'], 80000);
    expect(data['categories'].map((c) => c['name']), contains('旅行用品'));
  });
  _case('空年份快照覆盖预览写明零笔和预算，取消后保留去年账目', (f) async {
    final source = _book(rows: [_tx('去年', at: _last)]);
    await f.start(local: source);
    final name = await f.generate(annual: true);
    await f.tap('完成');
    _full((await f.history()).single, source.copyWith(rows: []));
    await f.snapshot(name);
    await f.replacePreview(0, _jsonInfo('¥800 → ¥800'));
    await f.tap('取消');
    f.unchanged(source, 1);
  });
  _case('本年首秒、末秒在 JSON 和 CSV 中均保留，前后年排除', (f) async {
    final first = _tx('start', at: DateTime(_year));
    final last = _tx(
      'end',
      at: DateTime(_year, 12, 31, 23, 59, 59),
      income: true,
    );
    final source = _book(
      cats: _custom,
      rows: [
        _tx('past', at: _last),
        first,
        last,
        _tx('next', at: DateTime(_year + 1)),
      ],
    );
    await f.start(local: source);
    _full(await f.export(annual: true), source.copyWith(rows: [first, last]));
    final csv = await f.export(annual: true, csv: true);
    expect(
      csv.readAsStringSync(),
      '$_header\r\n支出,$_year-01-01 00:00:00.000,一日三餐,早餐,10.00,,start\r\n收入,$_year-12-31 23:59:59.000,工作,工资,10.00,,end',
    );
    f.unchanged(source, 2);
  });
  _case('全部 CSV 原始字节含 BOM 和七列跨年收支，不含配置', (f) async {
    final source = _book(
      cats: _custom,
      rows: [
        for (final y in [_year - 1, _year]) ...[
          _tx('e$y', at: DateTime(y, 2), cents: 310, note: '地铁'),
          _tx(
            'i$y',
            at: DateTime(y, 3),
            income: true,
            cents: 10001,
            note: '月薪',
          ),
        ],
      ],
    );
    await f.start(local: source);
    final bytes = (await f.export(csv: true)).readAsBytesSync();
    expect(bytes.take(3), [0xef, 0xbb, 0xbf]);
    expect(utf8.decode(bytes).split('\r\n'), [
      _header,
      for (final y in [_year - 1, _year]) ...[
        '支出,$y-02-01 00:00:00.000,一日三餐,早餐,3.10,地铁,e$y',
        '收入,$y-03-01 00:00:00.000,工作,工资,100.01,月薪,i$y',
      ],
    ]);
  });
  _case('历史按新到旧排列，早期 JSON 可预览，切换甲乙后列表隔离', (f) async {
    final a = _book(name: '甲', rows: [_old]);
    await f.start(local: a, others: [_other]);
    final older = await f.generate();
    await f.tap('完成');
    await f.change((s) => s.save(_pay));
    final newer = await f.generate(csv: true);
    await f.tap('完成');
    await f.count(2);
    expect(find.text('点击可恢复预览，右侧按钮另存文件'), findsOneWidget);
    expect(
      f.t.getTopLeft(find.text(newer)).dy,
      lessThan(f.t.getTopLeft(find.text(older)).dy),
    );
    await f.snapshot(older);
    await f.replacePreview(1, _jsonInfo('¥800 → ¥800'));
    await f.tap('取消');
    await f.switchTo('乙', 0);
    expect(find.text(older), findsNothing);
    expect(find.text(newer), findsNothing);
    final second = await f.generate();
    await f.tap('完成');
    await f.count(1);
    _full((await f.history()).single, _other);
    expect(find.text(second), findsOneWidget);
    await f.switchTo('甲', 2);
    expect(find.text(second), findsNothing);
    expect((await f.history()).map(_name), [newer, older]);
    expect(find.text(older), findsOneWidget);
    expect(find.text(newer), findsOneWidget);
  });
}

Uint8List _large(int size, {bool broken = false}) {
  final bytes = _bytes(_other);
  final length = bytes.length - (broken ? 1 : 0);
  return Uint8List(size)
    ..setRange(0, length, bytes)
    ..fillRange(length, size, 32);
}

void _selections() {
  _case('模拟单选取消、缺失内容、失效路径后仍能重新预览真实文件', (f) async {
    await f.start(snapshots: {'以前.json': _bytes(_local)});
    final folder = f.root.createTempSync('picker-');
    final file = File('${folder.path}/外部.json')
      ..writeAsBytesSync(_bytes(_other));
    File('${folder.path}/其他.csv').writeAsBytesSync(_bytes(_local, csv: true));
    File('${folder.path}/说明.txt').writeAsStringSync('非账单');
    await f.pick(null);
    f.unchanged(_local, 1);
    expect(find.text('导入预览'), findsNothing);
    await f.pick(PlatformFile(name: '空路径.json', size: 123));
    await f.rejected('无法读取所选文件', backups: 1);
    await f.pick(
      PlatformFile(name: '失效.json', path: '${folder.path}/不存在.json', size: 123),
    );
    await f.rejected(_ioError, backups: 1);
    await f.fromFile(file);
    f.numbers(1, 0, 3);
    f.unchanged(_local, 1);
    await f.tap('取消');
    f.unchanged(_local, 1);
    await f.count(1);
    await f.tap('明细');
    expect(find.text('共 1 笔 · 支出 ¥10.00'), findsOneWidget);
    expect(find.text('帐篷'), findsNothing);
    await f.tap('设置');
    expect(find.text('¥800 ›'), findsOneWidget);
    await f.tap('分类与图标管理');
    expect(find.text('露营'), findsNothing);
    expect(find.text('1 个大类 · 3 个子类'), findsOneWidget);
  });
  _case('扩展名互换仍按内容显示 JSON 预算和 CSV 保留范围', (f) async {
    await f.start();
    await f.choose(
      utf8.encode('\uFEFF \t\n${utf8.decode(_bytes(_other))}'),
      name: '账单.csv',
    );
    await f.preview('账单.csv');
    await f.replacePreview(1, _jsonInfo('¥800 → ¥900'));
    await f.tap('取消');
    await f.choose(_bytes(_other, csv: true));
    await f.preview('账单.json');
    await f.replacePreview(1, _csvInfo);
    await f.tap('取消');
    f.unchanged(_local, 0);
  });
  _case('恰好 32 MiB 的有效文件直接预览', (f) async {
    await f.start();
    await f.choose(_large(_limit));
    await f.preview('账单.json');
    expect(find.text('这是一个较大的备份文件'), findsNothing);
    f.numbers(1, 0, 3);
    f.unchanged(_local, 0);
  });
  _case('超过 32 MiB 一字节每次重选都需确认，取消或误关不读取', (f) async {
    await f.start(snapshots: {'原件.json': _bytes(_local)});
    // 没有可读内容，若绕过提醒读取会出现「无法读取所选文件」。
    final file = PlatformFile(name: '很大.json', size: _limit + 1);
    for (final method in ['取消', '关闭', '遮罩', '返回']) {
      await f.pick(file);
      expect(find.text('这是一个较大的备份文件'), findsOneWidget);
      expect(find.text('读取和校验可能需要较多内存，请确保设备有足够的可用空间。'), findsOneWidget);
      if (method == '取消') {
        await f.tap('取消');
      } else {
        await f.dismiss(method);
      }
      expect(find.text('无法读取所选文件'), findsNothing);
      expect(find.text('导入预览'), findsNothing);
      f.unchanged(_local, 1);
      await f.count(1);
    }
  });
  _case('继续读取超过 32 MiB 的正常文件和截断 JSON', (f) async {
    await f.start();
    await f.choose(_large(_limit + 1, broken: true));
    await f.tap('继续读取');
    await f.rejected('JSON 文件已损坏，请选择完整的备份');
    await f.choose(_large(_limit + 1));
    await f.tap('继续读取');
    await f.preview('账单.json');
    f.unchanged(_local, 0);
    await f.merge(1, categories: 3);
    expect(f.book.rows.map((r) => r.id), ['old', 'other']);
  });
  _case('截断快照报错后可预览大于 32 MiB 的本地快照且不二次询问', (f) async {
    await f.start(
      snapshots: {
        '坏快照.json': utf8.encode('{"version":1,'),
        '大快照.json': _large(_limit + 1),
      },
    );
    await f.tap('坏快照.json');
    await f.rejected('JSON 文件已损坏，请选择完整的备份', backups: 2);
    await f.snapshot('大快照.json');
    f.numbers(1, 0, 3);
    expect(find.text('这是一个较大的备份文件'), findsNothing);
    expect(f.picker.picks, 0);
  });
  _case('慢速另存期间连点文件名、另存和导入均不叠加', (f) async {
    await f.start(
      snapshots: {'甲.json': _bytes(_local), '乙.json': _bytes(_other)},
    );
    f.picker.hold = Completer<void>();
    final share = find.byTooltip('另存快照').first;
    await f.press(share);
    await f.advanceUntil(() => f.picker.saves > 0);
    expect(f.picker.saves, 1);
    for (final target in [
      share,
      share,
      find.text('甲.json'),
      find.text('从本地文件导入'),
    ]) {
      await f.t.tapAt(f.t.getCenter(target));
      await f.t.pumpAndSettle();
    }
    expect((f.picker.saves, f.picker.picks), (1, 0));
    expect(find.text('导入预览'), findsNothing);
    f.picker.hold!.complete();
    await f.toast('已保存到所选位置');
    _full(f.picker.copies.single, _other);
    await f.snapshot('甲.json');
    await f.tap('取消');
    await f.external(_local);
    await f.tap('取消');
    await f.press(share);
    await f.toast('已保存到所选位置');
    expect(f.picker.saves, 2);
    await f.count(2);
  });
  _case('先后选择不同目录中的同名文件，覆盖预览跟随内容', (f) async {
    await f.start();
    final a = File('${f.root.createTempSync().path}/同名.json')
      ..writeAsBytesSync(_bytes(_other));
    final b = File('${f.root.createTempSync().path}/同名.json')
      ..writeAsBytesSync(
        _bytes(_book(budget: 123456, rows: [_old, _pay, _tx('三')])),
      );
    await f.fromFile(a);
    await f.replacePreview(1, _jsonInfo('¥800 → ¥900'));
    await f.tap('取消');
    await f.fromFile(b);
    await f.replacePreview(3, _jsonInfo('¥800 → ¥1,234.56'));
    f.unchanged(_local, 0);
  });
}

// 用正常版本 1 备份逐字段制造单一错误，不经过会提前拒绝无效值的构造器。
Uint8List _patch({
  Json book = const {},
  Json row = const {},
  Map<int, Json> cats = const {},
  Object version = 1,
}) {
  final source = _book(rows: [_pay, _tx('new')]).toJson();
  source.addAll(book);
  source['rows'][1].addAll(row);
  for (final entry in cats.entries) {
    source['categories'][entry.key].addAll(entry.value);
  }
  return utf8.encode(jsonEncode({'version': version, 'book': source}));
}

void _invalidFormats() {
  const fields = 'JSON 备份缺少必要字段或字段类型错误';
  const category = '请检查分类名称和图标';
  const tx = '账单金额、日期、备注或编号无效';
  const encoding = '无法读取文件，请选择 UTF-8 编码的 JSON 或 CSV';
  _case('零字节、纯空白、非法编码和伪装后缀分别提示', (f) async {
    await f.start();
    for (final s in ['', '  \t\n\r ']) {
      await f.invalid(utf8.encode(s), '备份文件为空');
    }
    await f.invalid(Uint8List.fromList([0xc3, 0x28]), encoding);
    await f.invalid(utf8.encode('这里是账本的使用说明'), 'CSV 表头缺少「交易类型」');
    // Excel 2003 XML 工作簿，UTF-16LE 含 BOM，误命名为 CSV。
    const xml =
        '<?xml version="1.0" encoding="UTF-16"?>'
        '<Workbook xmlns="urn:schemas-microsoft-com:office:spreadsheet" xmlns:ss="urn:schemas-microsoft-com:office:spreadsheet">'
        '<Worksheet ss:Name="账单"><Table><Row><Cell><Data ss:Type="Number">2</Data></Cell></Row></Table></Worksheet></Workbook>';
    final workbook = Uint8List.fromList([
      0xff,
      0xfe,
      for (final c in xml.codeUnits) ...[c & 255, c >> 8],
    ]);
    await f.invalid(workbook, encoding, name: '误选.csv');
  });
  _case('版本号必须为整数一，缺少账本和预算类型错误可区分', (f) async {
    await f.start();
    for (final version in [2, '1', 1.0]) {
      await f.invalid(_patch(version: version), '不支持的 JSON 备份格式或版本');
    }
    await f.invalid(utf8.encode('{"version":1}'), fields);
    await f.invalid(_patch(book: {'budget': '80000'}), fields);
  });
  _case('拒绝空账本编号、空白名称、过低或超限的预算', (f) async {
    await f.start();
    for (final patch in <Json>[
      {'id': ''},
      {'name': '   '},
      {'budget': 9999},
      {'budget': 100000000000},
    ]) {
      await f.invalid(_patch(book: patch), '请检查账本名称和月预算');
    }
  });
  _case('图标、分类编号、同层重名、归属和挂大类的错误逐项拦截', (f) async {
    await f.start();
    await f.invalid(
      _patch(
        cats: {
          1: {'icon': 'not-an-icon'},
        },
      ),
      category,
    );
    await f.invalid(
      _patch(
        cats: {
          2: {'id': 'b'},
        },
      ),
      '分类编号重复',
    );
    await f.invalid(
      _patch(
        cats: {
          1: {'name': 'Bus'},
          2: {'name': '  bUS  '},
        },
      ),
      '该分类名称已存在',
    );
    for (final parent in ['不存在', 'l', 'i']) {
      await f.invalid(
        _patch(
          cats: {
            1: {'parentId': parent},
          },
        ),
        '分类归属无效',
      );
    }
    await f.invalid(_patch(row: {'categoryId': 'g'}), '账单与分类不匹配，请保留已使用的分类');
  });
  _case('空 CSV、逐列缺失及流水编号别名重复均指出具体原因', (f) async {
    await f.start();
    await f.badCsv('$_header\r\n', '文件中没有可导入的流水');
    const labels = ['交易类型', '日期', '分类', '金额'];
    for (var i = 0; i < labels.length; i++) {
      final header = [...labels]..removeAt(i);
      final cells = ['支出', '2026-01-01', '早餐', '3.00']..removeAt(i);
      await f.badCsv(
        '${header.join(',')}\n${cells.join(',')}',
        'CSV 表头缺少「${labels[i]}」',
      );
    }
    await f.badCsv(
      '$_header,ID\n支出,2026-01-01,餐食,早餐,10,,1,2',
      'CSV 表头中「流水编号」重复',
    );
  });
  _case('第三行转账或空行导致整表失败，修复后仅末尾一次换行可导入', (f) async {
    await f.start();
    const valid = '$_simple\n支出,2026-01-01,早餐,3,补录\n';
    await f.badCsv('$valid转账,2026-01-01,转出,1,', 'CSV 第 3 行交易类型应为收入或支出');
    await f.table(valid);
    f.numbers(1, 0, 0);
    await f.tap('取消');
    await f.badCsv('$valid\n', 'CSV 第 3 行列数与表头不符');
    await f.table(valid);
    await f.merge(1);
    expect(f.book.rows.first.toJson(), _old.toJson());
    final added = f.book.rows.last;
    expect(
      (added.income, added.cents, added.categoryId, added.note),
      (false, 300, 'b', '补录'),
    );
    expect(f.book.rows, hasLength(2));
  });
  _case('超限金额、混用分隔符、时区和七位小数秒均报第二行', (f) async {
    await f.start();
    await f.badCsv(
      '$_simple\n支出,2026-01-01,早餐,1000000000.00,',
      'CSV 第 2 行金额超出范围',
    );
    for (final date in [
      '2026/01-02',
      '2026-01-01T11:22:33Z',
      '2026-01-01 11:22:33+08:00',
      '2026-01-01 12:20:00.1234567',
    ]) {
      await f.badCsv('$_simple\n支出,$date,早餐,1,', 'CSV 第 2 行日期或时间无效');
    }
  });
  _case('编号列留空或文件内两笔金额不同却同编号都拒绝整批', (f) async {
    await f.start();
    for (final id in ['', '01']) {
      await f.badCsv(
        '$_simple,流水编号\n支出,2026-01-01,早餐,1,,01\n支出,2026-01-01,早餐,2,,$id',
        tx,
      );
    }
  });
  _case('CSV 和 JSON 都拒绝四十一字分类、两千零一字备注与越界年份', (f) async {
    await f.start();
    final long = '字' * 41, note = '注' * 2001;
    await f.badCsv('$_simple\n支出,2026-01-01,$long,1,', category);
    await f.invalid(
      _patch(
        cats: {
          1: {'name': long},
        },
      ),
      category,
    );
    await f.badCsv('$_simple\n支出,2026-01-01,早餐,1,$note', tx);
    await f.invalid(_patch(row: {'note': note}), tx);
    for (final day in ['1899-12-31', '2101-01-01']) {
      await f.badCsv('$_simple\n支出,$day,早餐,1,', tx);
      await f.invalid(_patch(row: {'date': '${day}T00:00:00.000'}), tx);
    }
  });
  _case('末笔金额为零拒绝首笔新分类，重开核对原账与快照', (f) async {
    await f.start(snapshots: {'旧账.json': _bytes(_local)});
    await f.badCsv(
      '$_simple\n支出,2026-01-01,露营,1,新增\n支出,2026-01-02,早餐,0,',
      'CSV 第 3 行金额超出范围',
      backups: 1,
    );
    await f.reopen();
    f.unchanged(_local, 1);
    _full((await f.history()).single, _local);
    expect(find.text('¥800 ›'), findsOneWidget);
    await f.tap('分类与图标管理');
    expect(find.text('1 个大类 · 3 个子类'), findsOneWidget);
    expect(find.text('露营'), findsNothing);
    await systemBack();
    await f.t.pumpAndSettle();
    await f.tap('明细');
    expect(find.text('共 1 笔 · 支出 ¥10.00'), findsOneWidget);
    expect(find.textContaining('本地'), findsOneWidget);
    expect(find.textContaining('新增'), findsNothing);
  });
}

void _previews() {
  _case('默认合并显示早餐重复一笔和新两级分类，取消覆盖后重选仍默认合并', (f) async {
    final source = _local.copyWith(
      rows: [_old, _other.rows.single],
      categories: [..._meals, ..._camp],
    );
    await f.start();
    await f.external(source);
    f.numbers(1, 1, 2);
    await f.tap(_replace);
    await f.tap('取消');
    expect(find.text(_confirm), findsNothing);
    f.unchanged(_local, 0);
    await f.count(0);
    await f.external(source);
    f.numbers(1, 1, 2);
  });
  _case('只有通勤大类的空账本可合并，预算与甲账本流水不变', (f) async {
    await f.start();
    final source = _book(
      id: 'other',
      name: '乙',
      budget: 90000,
      cats: [..._meals, _cat('travel', '通勤')],
    );
    await f.external(source);
    await f.merge(0, categories: 1);
    expect(
      f.book.toJson(),
      _local.copyWith(categories: source.categories).toJson(),
    );
    await f.tap('分类与图标管理');
    expect(find.text('通勤').hitTestable(), findsOneWidget);
    expect(find.text('0 项 · 未使用'), findsOneWidget);
  });
  _case('退出旧快照预览的四种方式都保留后来新增的账目', (f) async {
    final current = _local.copyWith(rows: [_old, _pay]);
    await f.start(local: current, snapshots: {'旧快照.json': _bytes(_local)});
    for (final method in ['关闭', '遮罩', '下滑', '返回']) {
      await f.snapshot('旧快照.json');
      f.numbers(0, 1, 0);
      await f.dismiss(method);
      f.unchanged(current, 1);
      await f.count(1);
    }
    await f.snapshot('旧快照.json');
    f.numbers(0, 1, 0);
  });
  _case('覆盖改回合并直接追加且不产生保护快照', (f) async {
    await f.start();
    await f.external(_book(budget: 90000, rows: [_pay]));
    await f.replacePreview(1, _jsonInfo('¥800 → ¥900'));
    await f.tap(_merge);
    await f.merge(1);
    expect(f.book.toJson(), _local.copyWith(rows: [_old, _pay]).toJson());
    await f.count(0);
  });
  _case('小屏长文件名和目标账本可滚动核对并到达两次确认', (f) async {
    final target = _book(name: '旅行及家庭日常账本' * 2, rows: [_old]);
    final name = '${'旅行记录' * 9}.json';
    await f.start(local: target, snapshots: {name: _bytes(_other)});
    final t = f.t;
    t.view.physicalSize = const Size(320, 500);
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView), const Offset(0, -620));
    await t.pumpAndSettle();
    await f.snapshot(name);
    final info = _jsonInfo('¥800 → ¥900');
    await f.replacePreview(1, info);
    await t.drag(_inSheet(find.text(_merge)), const Offset(0, 230));
    await t.pumpAndSettle();
    await f.visible(_inSheet(find.text(name)));
    await f.visible(find.text('将用 1 笔记录覆盖「${target.name}」的 1 笔记录'));
    await f.visible(find.text(info));
    await t.drag(find.text(info), const Offset(0, -260));
    await t.pumpAndSettle();
    await f.visible(find.text('取消'));
    await f.second(info);
    await f.visible(find.text('确认覆盖'));
    await f.tap('取消');
    expect(find.byType(Dialog), findsNothing);
    expect(f.book.toJson(), target.toJson());
  });
  for (final csv in [false, true]) {
    final format = csv ? 'CSV' : 'JSON';
    _case('$format 覆盖按文件总数提示，二次确认取消或误关不写入', (f) async {
      final current = _book(rows: [_old, _tx('二'), _tx('三')]);
      final source = _book(rows: [_old, _pay], budget: 123456);
      final name = csv ? '原件.csv' : '原件.json';
      final info = csv ? _csvInfo : _jsonInfo('¥800 → ¥1,234.56');
      await f.start(
        local: current,
        snapshots: {name: _bytes(source, csv: csv)},
      );
      for (final method in ['取消', '关闭', '遮罩', '返回']) {
        await f.snapshot(name);
        f.numbers(1, 1, 0);
        await f.replacePreview(2, info);
        await f.second(info);
        if (method == '取消') {
          await f.tap('取消');
        } else {
          await f.dismiss(method);
        }
        expect(find.text(_confirm), findsNothing);
        f.unchanged(current, 1);
        await f.count(1);
      }
      await f.snapshot(name);
      f.numbers(1, 1, 0);
    });
  }
  for (final (old, budget, from, to) in [
    (0, 100000, '未设置', '¥1,000'),
    (120000, 0, '¥1,200', '未设置'),
  ]) {
    _case('预算覆盖两处均说明 $from → $to 并同步设置', (f) async {
      await f.start(local: _local.copyWith(budget: old));
      await f.external(_book(rows: [_pay], budget: budget));
      await f.restore(1, _jsonInfo('$from → $to'));
      expect(f.book.budget, budget);
      expect(find.text('$to ›'), findsOneWidget);
    });
  }
}

void _merges() {
  _case('外部 JSON 合并后重开设置、明细与概览保留预算', (f) async {
    await f.start();
    await f.external(_local.copyWith(budget: 90000, rows: [_old, _pay]));
    await f.merge(1, duplicates: 1);
    await f.reopen();
    expect(f.book.toJson(), _local.copyWith(rows: [_old, _pay]).toJson());
    await f.count(0);
    expect(find.text('¥800 ›'), findsOneWidget);
    await f.tap('明细');
    expect(find.text('共 2 笔 · 支出 ¥10.00 · 收入 +¥100.00'), findsOneWidget);
    await f.tap('概览');
    expect(find.text('本月预算 ¥800'), findsOneWidget);
    expect(find.text('¥100.00'), findsWidgets);
    expect(find.text('¥10.00'), findsWidgets);
  });
  for (final csv in [false, true]) {
    final format = csv ? 'CSV' : 'JSON';
    _case('$format 本地快照找回已删一笔，保留新增账和现预算', (f) async {
      await f.start(local: _book(rows: [_old, _pay]));
      final name = await f.generate(csv: csv);
      await f.tap('完成');
      final later = _tx('new', cents: 2600);
      await f.change((s) async {
        await s.delete(_pay.id);
        await s.save(later);
        await s.setBudget(110000);
      });
      await f.snapshot(name);
      await f.merge(1, duplicates: 1);
      expect(
        f.book.toJson(),
        _book(rows: [later, _old, _pay], budget: 110000).toJson(),
      );
      await f.count(1);
    });
    _case('$format 同一文件二次合并两笔均跳过，收支和历史不变', (f) async {
      await f.start(local: _book());
      final source = _book(rows: [_old, _pay]);
      await f.external(source, csv: csv);
      await f.merge(2);
      expect(f.book.toJson(), source.toJson());
      await f.external(source, csv: csv);
      await f.merge(0, duplicates: 2);
      expect(f.book.toJson(), source.toJson());
      expect(
        (f.book.rows.total(false), f.book.rows.total(true)),
        (1000, 10000),
      );
      await f.count(0);
    });
    _case('$format 只改早餐为晚餐后合并同编号原件', (f) async {
      await f.start();
      final name = await f.generate(csv: csv);
      await f.tap('完成');
      final dinner = _tx('old', cat: 'd', note: '本地');
      await f.change((s) => s.save(dinner));
      await f.snapshot(name);
      await f.merge(csv ? 0 : 1, duplicates: csv ? 1 : 0);
      expect(f.book.rows.first.toJson(), dinner.toJson());
      expect(f.book.rows.map((r) => r.categoryId), csv ? ['d'] : ['d', 'b']);
      if (!csv) {
        final merged = f.book.toJson();
        await f.snapshot(name);
        await f.merge(0, duplicates: 1);
        expect(f.book.toJson(), merged);
      }
    });
  }
  _case('合并外部 CSV 新增露营和帐篷，明细与分类管理归属一致', (f) async {
    await f.start();
    await f.table('$_header\n支出,${isoDay(_thisMonth)},露营,帐篷,55.11,户外,a001');
    await f.merge(1, categories: 2);
    final row = f.book.rows.last;
    expect((row.id, row.cents, row.note), ('a001', 5511, '户外'));
    expect(
      (f.book.parent(row).name, f.book.cat(row.categoryId).name),
      ('露营', '帐篷'),
    );
    expect(f.book.rows.first.toJson(), _old.toJson());
    expect(f.book.budget, 80000);
    await f.tap('明细');
    expect(find.text('共 2 笔 · 支出 ¥65.11'), findsOneWidget);
    expect(find.text('帐篷'), findsOneWidget);
    expect(find.textContaining('00:00 · 露营'), findsOneWidget);
    await f.tap('设置');
    await f.tap('分类与图标管理');
    expect(find.text('2 个大类 · 4 个子类'), findsOneWidget);
    expect(find.text('露营'), findsOneWidget);
    expect(find.text('帐篷'), findsOneWidget);
    expect(find.text('1 项 · 已用 1 笔'), findsOneWidget);
  });
  _case('合并旧 JSON 后早餐仍在新组，旧组不重建', (f) async {
    final source = _book(cats: [..._meals, _cat('out', '外出')], rows: [_old]);
    await f.start(local: source);
    final name = await f.generate();
    await f.tap('完成');
    final moved = [
      for (final c in source.categories)
        if (c.id == 'b') _cat('b', '早餐', parent: 'out') else c,
    ];
    await f.change((s) => s.setCategories(moved));
    await f.snapshot(name);
    await f.merge(0, duplicates: 1);
    expect(f.book.toJson(), source.copyWith(categories: moved).toJson());
    await f.tap('明细');
    expect(find.text('早餐'), findsOneWidget);
    expect(find.textContaining('08:15 · 外出'), findsOneWidget);
    await f.tap('设置');
    await f.tap('分类与图标管理');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('g')),
        matching: find.text('早餐'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('out')),
        matching: find.text('早餐'),
      ),
      findsOneWidget,
    );
  });
  _case('十二元改十五元再合并原快照，重开和跨账本恢复均识别冲突副本', (f) async {
    final source = _book(rows: [_tx('same', cents: 1200)]);
    final empty = _book(id: 'other', name: '乙');
    await f.start(local: source, others: [empty]);
    final original = await f.export();
    await f.change((s) => s.save(_tx('same', cents: 1500)));
    await f.snapshot(_name(original));
    await f.merge(1);
    final merged = f.book;
    expect(merged.rows.map((r) => r.cents), [1500, 1200]);
    expect(merged.rows.first.id, 'same');
    expect(merged.rows.last.id, isNot('same'));
    expect(merged.rows.last.conflictOf, 'same');
    await f.snapshot(_name(original));
    await f.merge(0, duplicates: 1);
    expect(f.book.toJson(), merged.toJson());
    expect(f.book.rows.total(false), 2700);
    await f.reopen();
    await f.fromFile(original);
    await f.merge(0, duplicates: 1);
    expect(f.book.toJson(), merged.toJson());
    final copy = await f.export();
    _full(copy, merged);
    await f.switchTo('乙', 0);
    expect(f.book.rows, isEmpty);
    await f.fromFile(copy);
    await f.restore(2, _jsonInfo('¥800 → ¥800'));
    await f.fromFile(original);
    await f.merge(0, duplicates: 1);
    expect(
      f.book.rows.map((r) => r.toJson()),
      merged.rows.map((r) => r.toJson()),
    );
    expect(f.book.rows.total(false), 2700);
  });
  _case('冲突 CSV 经设置页导出覆盖和重开后，合并旧来源仍为十七元', (f) async {
    final original = _book(rows: [_tx('same', cents: 800)]);
    final source = _book(rows: [_tx('same', cents: 900)]);
    await f.start(
      local: original,
      others: [_book(id: 'other', name: '乙')],
    );
    await f.external(source, csv: true);
    await f.merge(1);
    final copy = await f.export(csv: true);
    await f.switchTo('乙', 0);
    await f.fromFile(copy);
    await f.replacePreview(2, _csvInfo);
    expect(find.textContaining('旧版 CSV'), findsNothing);
    await f.second(_csvInfo);
    await f.tap('确认覆盖');
    await f.toast('已恢复 2 笔流水');
    await f.reopen();
    expect(f.book.rows.total(false), 1700);
    await f.external(source, csv: true);
    await f.merge(0, duplicates: 1);
    expect(f.book.rows, hasLength(2));
    expect(f.book.rows.total(false), 1700);
  });

  _case('无来源列的旧 CSV 覆盖前提示重复记账风险，取消不改账', (f) async {
    await f.start();
    await f.table(
      '$_header\n支出,2026-01-02,一日三餐,早餐,8,,a\n支出,2026-01-02,一日三餐,早餐,9,,b',
    );
    await f.replacePreview(2, _csvInfo);
    expect(find.textContaining('旧版 CSV'), findsOneWidget);
    await f.tap('取消');
    f.unchanged(_local, 0);
  });

  _case('同号 CSV 仅差一秒保留两笔，再导入跳过并导出两种时间', (f) async {
    await f.start(local: _book());
    String file(int second) =>
        '$_header\n支出,2026-01-01 12:03:0$second,一日三餐,早餐,10,,abc';
    for (final second in [0, 1, 1]) {
      await f.table(file(second));
      final repeated = f.book.rows.length == 2;
      await f.merge(repeated ? 0 : 1, duplicates: repeated ? 1 : 0);
    }
    final copy = await f.export(csv: true);
    expect(copy.readAsLinesSync().skip(1).map((line) => line.split(',')[1]), [
      '2026-01-01 12:03:00.000',
      '2026-01-01 12:03:01.000',
    ]);
    expect(f.book.rows.map((r) => r.id).toSet(), hasLength(2));
  });
  _case('同号 CSV 各十元的收入和支出都在明细中', (f) async {
    await f.start(local: _book());
    for (final direction in ['收入', '支出']) {
      await f.table('$_simple,流水编号\n$direction,2026-02-03,往来,10,,01');
      await f.merge(1, categories: 2);
    }
    expect(f.book.rows.map((r) => r.id).toSet(), hasLength(2));
    expect(f.book.rows.map((r) => (r.income, r.cents)), [
      (true, 1000),
      (false, 1000),
    ]);
    await f.tap('明细');
    expect(find.text('共 2 笔 · 支出 ¥10.00 · 收入 +¥10.00'), findsOneWidget);
  });
  _case('无编号表仅改方向、分类、时间、金额或备注保留六笔', (f) async {
    await f.start(local: _book());
    const file =
        '$_simple\n'
        '支出,2026-02-03,早餐,10,原文\n'
        '收入,2026-02-03,早餐,10,原文\n'
        '支出,2026-02-03,晚餐,10,原文\n'
        '支出,2026-02-03 00:01,早餐,10,原文\n'
        '支出,2026-02-03,早餐,10.01,原文\n'
        '支出,2026-02-03,早餐,10,新文';
    await f.table(file);
    await f.merge(6, categories: 2);
    final first = f.book;
    expect(
      first.rows.map(
        (r) => (
          r.income,
          first.cat(r.categoryId).name,
          r.date.minute,
          r.cents,
          r.note,
        ),
      ),
      [
        (false, '早餐', 0, 1000, '原文'),
        (true, '早餐', 0, 1000, '原文'),
        (false, '晚餐', 0, 1000, '原文'),
        (false, '早餐', 1, 1000, '原文'),
        (false, '早餐', 0, 1001, '原文'),
        (false, '早餐', 0, 1000, '新文'),
      ],
    );
    await f.table(file);
    await f.merge(0, duplicates: 6);
    expect(f.book.toJson(), first.toJson());
  });
  _case('相同交易的 01 与 1 两种编号均完整导出', (f) async {
    await f.start(local: _book());
    const line = '支出,2026-02-03,一日三餐,早餐,10,早饭';
    await f.table('$_header\n$line,01\n$line,1');
    await f.merge(2);
    expect(f.book.rows.total(false), 2000);
    final copy = await f.export(csv: true);
    expect(copy.readAsLinesSync().skip(1).map((line) => line.split(',').last), [
      '01',
      '1',
    ]);
  });
}

void _csvRules() {
  _case('单层早餐遇到多个同名子类时单独建立两级早餐', (f) async {
    final cats = [
      ..._meals,
      _cat('out', '出差'),
      _cat('other-b', '早餐', parent: 'out'),
    ];
    await f.start(local: _book(cats: cats));
    await f.table('交易类型,日期,分类,金额\n支出,2026-01-01,早餐,10');
    await f.merge(1, categories: 2);
    final row = f.book.rows.single;
    expect(f.book.parent(row).name, '早餐');
    expect(f.book.cat(row.categoryId).name, '早餐');
    expect(cats.map((c) => c.id), isNot(contains(row.categoryId)));
    expect(f.book.leaves.where((c) => c.name == '早餐'), hasLength(3));
  });
  _case('分类两端空格和大小写差异不新增 Travel 或 Bus', (f) async {
    final local = _book(
      cats: [
        ..._meals,
        _cat('p', 'Travel'),
        _cat('sub', 'Bus', parent: 'p'),
      ],
    );
    await f.start(local: local);
    await f.table('$_header\n支出,2026-01-01, travel , BUS ,1,,001');
    await f.merge(1);
    final row = f.book.rows.single;
    expect(row.categoryId, 'sub');
    expect(
      (f.book.parent(row).name, f.book.cat(row.categoryId).name),
      ('Travel', 'Bus'),
    );
    expect(f.book.toJson()['categories'], local.toJson()['categories']);
  });
  _case('乱序别名表头和账户列不污染日期、备注或编号', (f) async {
    await f.start(local: _book());
    await f.table(
      ' 流水ID , 金额(元) , 交易日期 , 分类 , 类型 , 账户 \n'
      '001,12.30,2024-02-29,工资,收入,银行\n'
      '002,3.21,2026-01-01,早餐,支出,现金',
    );
    await f.merge(2);
    expect((await f.export(csv: true)).readAsLinesSync(), [
      _header,
      '收入,2024-02-29 00:00:00.000,工作,工资,12.30,,001',
      '支出,2026-01-01 00:00:00.000,一日三餐,早餐,3.21,,002',
    ]);
  });
  _case('全角元和 ID 别名重读判重并导出原始前导零', (f) async {
    await f.start(local: _book());
    const file = '收支,时间,一级分类,二级分类,金额（元）,ID\n支出,2026/1/1,一日三餐,早餐,9.08,00078';
    await f.table(file);
    await f.merge(1);
    await f.table(file);
    await f.merge(0, duplicates: 1);
    expect((await f.export(csv: true)).readAsLinesSync(), [
      _header,
      '支出,2026-01-01 00:00:00.000,一日三餐,早餐,9.08,,00078',
    ]);
  });
  _case('无时间、T 分隔、一位和六位小数秒按原值另存', (f) async {
    await f.start(local: _book());
    await f.table(
      '$_simple\n支出,2026-01-02,早餐,1,\n'
      '支出,2026-01-02T12:05:33,早餐,2,\n支出,2026-01-02 12:05:33.1,早餐,3,\n'
      '支出,2026-01-02 12:05:33.001234,早餐,4,',
    );
    await f.merge(4);
    final copy = await f.export(csv: true);
    expect(copy.readAsLinesSync().skip(1).map((line) => line.split(',')[1]), [
      '2026-01-02 00:00:00.000',
      '2026-01-02 12:05:33.000',
      '2026-01-02 12:05:33.100',
      '2026-01-02 12:05:33.001234',
    ]);
  });
  _case('人民币符号正收入和负支出按方向计入明细合计', (f) async {
    await f.start(local: _book());
    await f.table(
      '$_simple\n收入,2026-06-01,工资,+¥12.3,\n支出,2026-06-01,早餐,-￥3.50,\n支出,2026-06-01,晚餐,2,',
    );
    await f.merge(3);
    expect(f.book.rows.map((r) => (r.income, r.cents)), [
      (true, 1230),
      (false, 350),
      (false, 200),
    ]);
    await f.tap('明细');
    expect(find.text('共 3 笔 · 支出 ¥5.50 · 收入 +¥12.30'), findsOneWidget);
    expect(find.text('¥3.50'), findsOneWidget);
    expect(find.text('¥2.00'), findsOneWidget);
  });
  for (final csv in [false, true]) {
    final format = csv ? 'CSV' : 'JSON';
    _case('$format 最高金额导入再导出精确到分', (f) async {
      await f.start(local: _book());
      final source = _book(
        rows: [_tx('01', cents: 99999999999, at: DateTime(2026))],
      );
      if (csv) {
        await f.table('$_header\n支出,2026-01-01,一日三餐,早餐,999999999.99,,01');
      } else {
        await f.external(source);
      }
      await f.merge(1);
      expect(f.book.rows.single.cents, 99999999999);
      final copy = await f.export(csv: csv);
      if (csv) {
        expect(copy.readAsLinesSync(), [
          _header,
          '支出,2026-01-01 00:00:00.000,一日三餐,早餐,999999999.99,,01',
        ]);
      } else {
        _full(copy, source);
      }
    });
  }
  _case('四十字分类和两千字备注导入另存无截断', (f) async {
    final name = '旅行' * 20, note = '备注' * 1000;
    await f.start(local: _book());
    await f.table('$_header\n支出,2026-01-01,$name,$name,0.01,$note,001');
    await f.merge(1, categories: 2);
    final copy = await f.export(csv: true);
    expect(copy.readAsLinesSync(), [
      _header,
      '支出,2026-01-01 00:00:00.000,$name,$name,0.01,$note,001',
    ]);
  });
  _case('一九零零年元旦和二一零零年末导入后全部 JSON 仍保留边界', (f) async {
    await f.start(local: _book());
    await f.table(
      '$_simple\n支出,1900-01-01,早餐,1,\n支出,2100-12-31 23:59:59,早餐,2,',
    );
    await f.merge(2);
    final data = _read(await f.export());
    expect((data['book']['rows'] as List).map((row) => row['date']), [
      '1900-01-01T00:00:00.000',
      '2100-12-31T23:59:59.000',
    ]);
  });
  _case('第三方表格的单引号和等号备注按原文显示于详情', (f) async {
    await f.start(local: _book());
    const note = "'=1+2";
    await f.table('$_simple\n支出,2026-01-01,早餐,1,$note');
    await f.merge(1);
    expect(f.book.rows.single.note, note);
    await f.tap('明细');
    await f.tap('早餐');
    expect(find.text('账单详情'), findsOneWidget);
    expect(find.text(note).hitTestable(), findsOneWidget);
  });
}

void _restores() {
  _case('甲的完整副本覆盖乙后重开，两本身份和各自快照保持独立', (f) async {
    final a = _book(
      id: 'a',
      name: '甲',
      cats: _custom,
      budget: 321456,
      rows: _other.rows,
    );
    final b = _book(
      id: 'b',
      name: '乙',
      cats: [..._meals, _cat('unique', '乙专用')],
      rows: [_old, _pay],
    );
    await f.start(local: a, others: [b]);
    final copy = await f.export();
    final original = (await f.history()).single;
    await f.switchTo('乙', 0);
    await f.fromFile(copy);
    await f.restore(1, _jsonInfo('¥800 → ¥3,214.56'));
    await f.reopen();
    final expected = {
      ...a.toJson(),
      'id': b.id,
      'name': b.name,
      'created': b.toJson()['created'],
      'catalogSource': a.id,
    };
    expect(f.book.toJson(), expected);
    expect(find.text('乙'), findsOneWidget);
    await f.switchTo('甲', 1);
    expect(f.book.toJson(), a.toJson());
    expect((await f.history()).single.path, original.path);
    _full(original, a);
    await f.switchTo('乙', 1);
    expect(f.book.toJson(), expected);
    _full((await f.history()).single, b);
  });
  _case('独立空账本从外部 JSON 找回收支、图标、顺序和预算', (f) async {
    final source = _book(
      id: 'remote',
      name: '旅行',
      cats: _custom,
      budget: 532410,
      rows: [_other.rows.single, _pay],
    );
    final copy = File('${f.root.path}/旅行.json')
      ..writeAsBytesSync(_bytes(source));
    final blank = _book(budget: 0);
    await f.start(local: blank);
    await f.fromFile(copy);
    await f.restore(2, _jsonInfo('未设置 → ¥5,324.10'));
    await f.reopen();
    expect(f.book.toJson(), {
      ...source.toJson(),
      'id': blank.id,
      'name': blank.name,
      'created': blank.toJson()['created'],
      'catalogSource': 'remote',
    });
    expect(find.text('家庭账本'), findsOneWidget);
  });
  for (final csv in [false, true]) {
    final format = csv ? 'CSV' : 'JSON';
    _case('$format 旧快照覆盖后按格式恢复流水和配置并保护改动', (f) async {
      final source = _book(rows: [_old, _pay]);
      await f.start(local: source);
      final name = await f.generate(csv: csv);
      await f.tap('完成');
      final original = (await f.history()).single;
      final changed = source.copyWith(
        categories: _custom,
        budget: 200000,
        rows: csv ? [_old, _pay, _tx('新增')] : [_old],
      );
      await f.change((s) => s.replace(changed, expected: s.book));
      await f.snapshot(name);
      await f.restore(2, csv ? _csvInfo : _jsonInfo('¥2,000 → ¥800'));
      final expected = csv ? changed.copyWith(rows: source.rows) : source;
      expect(f.book.toJson(), expected.toJson());
      expect(f.book.cat('b').icon, csv ? 'group0.1' : 'group0.0');
      final files = await f.history();
      expect(files.last.path, original.path);
      expect(files.last.readAsBytesSync(), _bytes(source, csv: csv));
      _full(files.first, changed);
    });
    _case('仅本年 $format 覆盖三笔后只剩本年两笔，全部保护快照保留去年', (f) async {
      final source = _book(
        rows: [
          _old,
          _tx('去年', at: _last),
          _pay,
        ],
      );
      await f.start(local: source);
      final name = await f.generate(csv: csv, annual: true);
      await f.tap('完成');
      await f.snapshot(name);
      await f.restore(2, csv ? _csvInfo : _jsonInfo('¥800 → ¥800'));
      expect(f.book.toJson(), source.copyWith(rows: [_old, _pay]).toJson());
      final backup = (await f.history()).first;
      expect(_name(backup), contains('_全部_'));
      _full(backup, source);
    });
  }
  _case('空 JSON 覆盖清空流水仍可从新保护快照预览旧账', (f) async {
    await f.start();
    final empty = _book(cats: _custom, budget: 123456);
    await f.external(empty);
    await f.restore(0, _jsonInfo('¥800 → ¥1,234.56'));
    expect(f.book.toJson(), empty.toJson());
    await f.tap('明细');
    expect(find.text('这个账本还没有记录'), findsOneWidget);
    await f.tap('设置');
    await f.count(1);
    await f.snapshot(_name((await f.history()).single));
    await f.replacePreview(1, _jsonInfo('¥1,234.56 → ¥800'));
  });
  _case('外部 CSV 覆盖后重开仅有文件两笔，本地图标与顺序在前并补缺', (f) async {
    final local = _book(cats: _custom, rows: [_old]);
    await f.start(local: local);
    await f.table(
      '$_header\n收入,2026-01-01,工作,工资,100,到账,0001\n支出,2026-02-02,交通,车票,3.05,返程,0002',
    );
    await f.restore(2, _csvInfo);
    await f.reopen();
    expect(f.book.budget, 80000);
    expect(
      f.book.categories.take(_custom.length).map((c) => c.toJson()),
      local.toJson()['categories'],
    );
    expect(f.book.categories.skip(_custom.length).map((c) => c.name), [
      '交通',
      '车票',
    ]);
    expect(
      f.book.rows.map(
        (r) => (
          r.id,
          r.income,
          r.cents,
          r.date,
          r.note,
          f.book.parent(r).name,
          f.book.cat(r.categoryId).name,
        ),
      ),
      [
        ('0001', true, 10000, DateTime(2026), '到账', '工作', '工资'),
        ('0002', false, 305, DateTime(2026, 2, 2), '返程', '交通', '车票'),
      ],
    );
    expect(find.text('¥800 ›'), findsOneWidget);
  });
  _case('用最新保护快照撤销误覆盖，反向快照可再次找回中间状态', (f) async {
    final original = _book(
      cats: _custom,
      rows: [
        _tx('去年', at: _last),
        _old,
        _pay,
      ],
      budget: 123456,
    );
    final other = _book(rows: [_tx('new', note: '覆盖后的流水')]);
    await f.start(local: original);
    await f.external(other);
    await f.restore(1, _jsonInfo('¥1,234.56 → ¥800'));
    expect(f.book.toJson(), other.toJson());
    final before = (await f.history()).single;
    await f.snapshot(_name(before));
    await f.restore(3, _jsonInfo('¥800 → ¥1,234.56'));
    expect(f.book.toJson(), original.toJson());
    final history = await f.history();
    _full(history.last, original);
    _full(history.first, other);
    await f.snapshot(_name(history.first));
    await f.replacePreview(1, _jsonInfo('¥1,234.56 → ¥800'));
  });
  _case('保护无流水目标的独有分类和预算，可预览并另存', (f) async {
    final local = _book(cats: _custom, budget: 150000);
    await f.start(local: local);
    await f.external(_local);
    await f.restore(1, _jsonInfo('¥1,500 → ¥800'));
    final name = _name((await f.history()).single);
    expect(name, contains('_全部_'));
    await f.snapshot(name);
    await f.replacePreview(0, _jsonInfo('¥800 → ¥1,500'));
    await f.tap('取消');
    await f.press(find.byTooltip('另存快照'));
    await f.toast('已保存到所选位置');
    _full(f.picker.copies.single, local);
  });
  _case('预览后切换账本再确认，两本均未覆盖，重选按乙重新计算', (f) async {
    final b = _book(
      id: 'b',
      name: '乙',
      rows: [_pay, _tx('第二笔')],
      budget: 90000,
    );
    final source = _book(rows: [_pay]);
    await f.start(others: [b]);
    await f.external(source);
    f.numbers(1, 0, 0);
    await f.replacePreview(1, _jsonInfo('¥800 → ¥800'));
    await f.second(_jsonInfo('¥800 → ¥800'));
    await f.change((s) => s.select('b'));
    expect(f.book.id, 'b');
    await f.tap('确认覆盖');
    await f.reopen();
    expect(f.store.books.map((b) => b.toJson()), [_local.toJson(), b.toJson()]);
    await f.external(source);
    f.numbers(0, 1, 0);
    await f.replacePreview(1, _jsonInfo('¥900 → ¥800'));
  });
  _case('覆盖后本月明细和结余只统计新收入一百和支出三十', (f) async {
    await f.start(
      local: _book(rows: [_tx('旧账', cents: 5000, note: '旧账')]),
    );
    await f.external(_book(rows: [_pay, _tx('新账', cents: 3000)]));
    await f.restore(2, _jsonInfo('¥800 → ¥800'));
    await f.tap('概览');
    expect(find.text('¥100.00'), findsWidgets);
    expect(find.text('¥30.00'), findsWidgets);
    await f.tap('2 笔 ›');
    expect(find.text('共 2 笔 · 支出 ¥30.00 · 收入 +¥100.00'), findsOneWidget);
    expect(find.textContaining('旧账'), findsNothing);
    await f.tap('统计');
    await f.tap('本月');
    await f.tap('收支结余');
    expect(find.text('+¥70.00'), findsOneWidget);
    expect(find.text('+¥100.00'), findsWidgets);
    expect(find.text('¥30.00'), findsWidgets);
  });
  _case('备份中餐十五元改十八再恢复，重开验证剩余八十五与结余一百八十五', (f) async {
    final lunch = _tx('lunch', cat: 'l', cents: 1500, note: 'Lunch');
    final original = _book(
      rows: [lunch, _tx('salary', cents: 20000, income: true)],
      budget: 10000,
    );
    await f.start(local: original);
    final name = await f.generate();
    await f.tap('完成');
    await f.change(
      (s) => s.save(_tx('lunch', cat: 'l', cents: 1800, note: 'Lunch')),
    );
    expect(f.book.rows.total(false), 1800);
    await f.snapshot(name);
    await f.restore(2, _jsonInfo('¥100 → ¥100'));
    await f.reopen();
    expect(f.book.toJson(), original.toJson());
    await f.tap('概览');
    expect(find.text('剩余 ¥85.00'), findsOneWidget);
    expect(find.text('¥200.00'), findsWidgets);
    await f.tap('2 笔 ›');
    expect(find.text('共 2 笔 · 支出 ¥15.00 · 收入 +¥200.00'), findsOneWidget);
    expect(find.textContaining('Lunch'), findsOneWidget);
    expect(find.text('中餐'), findsOneWidget);
    await f.tap('统计');
    await f.tap('本月');
    await f.tap('收支结余');
    expect(find.text('+¥185.00'), findsOneWidget);
  });
}

// 在临时目录里实际写出部分数据，再模拟空间不足。由产品代码负责清理。
class _FullDiskFile extends Fake implements File {
  _FullDiskFile(this.real);
  final File real;
  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    await real.writeAsBytes(
      bytes.sublist(0, bytes.length ~/ 2),
      flush: flush,
      mode: mode,
    );
    throw FileSystemException(
      '磁盘空间不足',
      real.path,
      const OSError('No space left on device', 28),
    );
  }
}

void _storage() {
  _case('模拟快照目录读取失败，返回概览重进设置后可读', (f) async {
    await f.start(snapshots: {'历史.json': _bytes(_local)});
    await f.tap('概览');
    final folder = (await f.history()).single.parent.parent.path;
    const error = '读取快照失败，请检查设备存储空间';
    await IOOverrides.runZoned(
      () async {
        await f.tap('设置');
        await f.wait(find.text(error));
        expect(find.text('历史.json'), findsNothing);
      },
      fseGetType: (path, follow) async {
        if (path == folder) throw FileSystemException('暂不可读', path);
        return FileSystemEntity.typeSync(path, followLinks: follow);
      },
    );
    await f.tap('概览');
    await f.tap('设置');
    await f.count(1);
    expect(find.text(error), findsNothing);
    expect(find.text('历史.json'), findsOneWidget);
  });
  _case('模拟空间不足，部分写出的临时快照被清理且旧快照可读', (f) async {
    await f.start(snapshots: {'原件.json': _bytes(_local)});
    final old = (await f.history()).single;
    final parent = Zone.current;
    late File part;
    await IOOverrides.runZoned(
      () async {
        await f.tap('生成本地备份');
        await f.tap('立即备份');
        await f.toast(_ioError);
        expect(find.text('已生成本地快照'), findsNothing);
      },
      createFile: (path) {
        final real = parent.run(() => File(path));
        if (path.startsWith(f.dir.path) && path.endsWith('.part')) {
          part = real;
          return _FullDiskFile(real);
        }
        return real;
      },
    );
    expect(part.existsSync(), isFalse);
    expect(part.parent.existsSync(), isFalse);
    await f.reopen();
    f.unchanged(_local, 1);
    expect((await f.history()).single.path, old.path);
    _full(old, _local);
    await f.snapshot('原件.json');
    f.numbers(0, 1, 0);
  });
  _case('保护快照目录不可写时覆盖中止，旧快照与原账完整', (f) async {
    await f.start(snapshots: {'之前.json': _bytes(_local)});
    final old = (await f.history()).single;
    final folder = old.parent.parent;
    final saved = folder.renameSync('${folder.path}-original');
    final block = File(folder.path)..writeAsStringSync('占用快照目录路径');
    await f.external(_other);
    final info = _jsonInfo('¥800 → ¥900');
    await f.replacePreview(1, info);
    await f.second(info);
    await f.tap('确认覆盖');
    await f.toast(_ioError);
    f.unchanged(_local, 1);
    block.deleteSync();
    saved.renameSync(folder.path);
    await f.reopen();
    f.unchanged(_local, 1);
    expect((await f.history()).single.path, old.path);
    _full(old, _local);
  });
  for (final replace in [false, true]) {
    final action = replace ? '覆盖' : '合并';
    _case('$action时阻止主账本写入，重开核对数据与保护快照', (f) async {
      await f.start();
      final source = _book(rows: [_pay]);
      await f.external(source);
      f.numbers(1, 0, 0);
      if (replace) {
        final info = _jsonInfo('¥800 → ¥800');
        await f.replacePreview(1, info);
        await f.second(info);
      }
      final block = Directory('${f.ledger.path}.new')..createSync();
      await f.tap(replace ? '确认覆盖' : '确认导入');
      await f.toast(_ioError);
      f.unchanged(_local, replace ? 1 : 0);
      block.deleteSync();
      await f.reopen();
      f.unchanged(_local, replace ? 1 : 0);
      if (replace) {
        final saved = (await f.history()).single;
        _full(saved, _local);
        await f.snapshot(_name(saved));
        f.numbers(0, 1, 0);
      } else {
        await f.external(source);
        await f.merge(1);
        await f.reopen();
        expect(f.book.toJson(), _local.copyWith(rows: [_old, _pay]).toJson());
        await f.count(0);
      }
    });
  }
  _case('模拟离线生成副本、误删后合并恢复，删除副本后仍能另存快照', (f) async {
    await f.start();
    var network = 0;
    await HttpOverrides.runZoned(
      () async {
        final copy = await f.export();
        final name = _name(copy);
        await f.change((s) => s.delete(_old.id));
        expect(f.book.rows, isEmpty);
        await f.fromFile(copy);
        await f.merge(1);
        expect(f.book.toJson(), _local.toJson());
        _full((await f.history()).single, _local);
        copy.deleteSync();
        expect(copy.existsSync(), isFalse);
        await f.count(1);
        await f.snapshot(name);
        f.numbers(0, 1, 0);
        await f.tap('取消');
        await f.press(find.byTooltip('另存快照'));
        await f.toast('已保存到所选位置');
        _full(f.picker.copies.last, _local);
        await f.count(1);
      },
      createHttpClient: (_) {
        network++;
        throw const SocketException('模拟离线');
      },
    );
    expect(network, 0);
  });
}
