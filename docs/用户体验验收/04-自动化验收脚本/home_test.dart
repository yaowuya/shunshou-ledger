// 概览用真实 Widget 和 LedgerStore。重开指卸载 Widget 树后在同一测试进程内
// 再次调用 main，从临时目录读盘。无法据此判断覆盖安装、进程中断或真机观感。
import 'dart:async' show Zone;
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show SemanticsAction;

import 'package:file_picker/file_picker.dart';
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
import 'package:shunshou_ledger/main.dart' as app;
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/presentation/shared/ui.dart';

import '../../../test/legacy_fixture.dart';

const _asset = 'assets/categories.json';
const _footer = '查看全部明细 ›';
const _writeFailure = '操作失败，请检查文件和可用空间后重试';
const _nav = ['概览', '明细', '记一笔', '统计', '设置'];
const _legend = ['生活开支', '一日三餐', '金融家庭', '医疗其他'];
const _colors = [
  Color(0xff3b5bdb),
  Color(0xffc2410c),
  Color(0xff783da3),
  Color(0xff047857),
];
final _today = day(DateTime.now());
final _year = _today.year, _month = _today.month;
final _lastMonth = DateTime(_year, _month, 0);
DateTime _when(int offset, [int hour = 8, int minute = 0]) =>
    DateTime(_year, _month, _today.day + offset, hour, minute);

Tx _tx(String name, int cents, {String? id, DateTime? date, String note = ''}) {
  final c = Catalog.defaults.singleWhere((c) => !c.primary && c.name == name);
  return Tx(
    id: id ?? name,
    categoryId: c.id,
    income: c.income,
    cents: cents,
    date: date ?? _when(0),
    note: note,
  );
}

Tx _breakfast() => _tx('早餐', 800);
Tx _salary() => _tx('工资收入', 50000);
List<Tx> _batch(int count, {int offset = 0, int cents = 100}) => [
  for (var i = 1; i <= count; i++)
    _tx(
      '零食',
      cents,
      id: '$offset-$i',
      date: _when(offset, 10, i),
      note: '编号$offset-$i',
    ),
];

Finder _inside(Finder scope, Finder target) =>
    find.descendant(of: scope, matching: target);
Finder _inRow(String id, Finder target) =>
    _inside(find.byKey(ValueKey(id)), target);
Finder _pill(String label) =>
    find.byWidgetPredicate((w) => w is Pill && w.label == label);
Finder get _hero => find.byWidgetPredicate((w) => w is Panel && w.hero);
Finder _near(String label, Type type) =>
    find.ancestor(of: find.text(label), matching: find.byType(type)).first;
Finder get _ring => _near('$_month月', CustomPaint);

extension on WidgetTester {
  LedgerStore get store =>
      widget<app.LedgerApp>(find.byType(app.LedgerApp)).store;
  List<Tx> get listed => widget<BillList>(find.byType(BillList)).rows;
  ScrollPosition get scroll =>
      state<ScrollableState>(find.byType(Scrollable).first).position;

  void screen([double width = 390, double height = 900]) {
    view.devicePixelRatio = 1;
    view.physicalSize = Size(width, height);
    addTearDown(view.reset);
  }

  Future<void> home(
    List<Tx> rows, {
    double width = 390,
    double height = 900,
    String? name,
    int budget = 0,
    List<Category>? categories,
  }) async {
    screen(width, height);
    final s = LedgerStore.memory();
    if (name != null) await s.create(name);
    await s.replace(
      s.book.copyWith(rows: rows, categories: categories, budget: budget),
      expected: s.book,
    );
    await pumpWidget(app.LedgerApp(store: s));
    await pumpAndSettle();
  }

  Future<void> click(Finder target) async {
    expect(target.hitTestable(), findsOneWidget);
    await tap(target.hitTestable());
    await pumpAndSettle();
  }

  Future<void> tapLabel(String label) => click(find.text(label));
  Future<void> steps(List<String> labels) async {
    for (final label in labels) {
      await tapLabel(label);
    }
  }

  Future<void> back() async {
    expect(await systemBack(), isTrue);
    await pumpAndSettle();
  }

  Future<void> bottom() async {
    for (var i = 0; i < 12 && scroll.extentAfter > 0; i++) {
      await drag(find.byType(ListView).first, const Offset(0, -360));
      await pumpAndSettle();
    }
    expect(scroll.extentAfter, 0);
  }

  void selected(String label) {
    expect(widget<Pill>(_pill(label)).active, isTrue, reason: label);
  }

  void tab(String label) {
    for (final name in _nav) {
      expect(
        widget<Pill>(_pill(name)).active,
        name == label,
        reason: '$label 页的 $name 标签',
      );
    }
  }

  void summary(
    int days,
    int count,
    String expense,
    String income,
    String year,
  ) {
    final title = '$_month月累计支出 · 已认真记录 $days 天';
    expect(find.text(title), findsOneWidget);
    expect(find.text('$count 笔 ›'), findsOneWidget);
    for (final (label, amount) in [
      (title, expense),
      ('本月收入 ›', income),
      ('$_year年支出 ›', year),
    ]) {
      expect(
        _inside(_near(label, Column), find.text('¥$amount')),
        findsOneWidget,
        reason: label,
      );
    }
  }

  void empty() {
    tab('概览');
    summary(0, 0, '0.00', '0.00', '0.00');
    expect(find.text('家庭账本'), findsOneWidget);
    expect(find.text('这个账本还没有记录'), findsOneWidget);
    expect(find.text('点下方「记一笔」，从今天开始吧'), findsOneWidget);
    expect(find.text('记录第一笔').hitTestable(), findsOneWidget);
    expect(listed, isEmpty);
  }

  void details(List<String> ids, String expense, {String? income}) {
    tab('明细');
    expect(find.text('账单明细'), findsOneWidget);
    expectBillSummary(
      '共 ${ids.length} 笔 · 支出 ¥$expense${income == null ? '' : ' · 收入 +¥$income'}',
    );
    expect(listed.map((r) => r.id), unorderedEquals(ids));
    if (ids.isEmpty) expect(find.text('没有符合条件的账单'), findsOneWidget);
  }

  Future<void> checkBillPeriod(String title, int count) async {
    final first = DateTime(_year, _month);
    final month = first == _today
        ? isoDay(_today)
        : '${isoDay(first)} 至 ${isoDay(_today)}';
    expectBillPeriod(title == '本月' ? month : title, count);
    await click(find.byTooltip('选择范围'));
    final choices = widgetList<StudioRangeChoice>(
      find.byType(StudioRangeChoice),
    );
    expect(choices.where((c) => c.selected).map((c) => c.title), [title]);
    await back();
  }

  // 文件 I/O 在真实事件循环中完成。每次让出事件循环后推进测试帧，
  // 依可观察结果等待，避免用固定的动画时长代替写入完成条件。
  Future<void> waitFor(Finder target) async {
    final limit = DateTime.now().add(const Duration(seconds: 5));
    while (target.evaluate().isEmpty && DateTime.now().isBefore(limit)) {
      await runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await pump(const Duration(milliseconds: 1));
    }
    await pumpAndSettle();
    expect(target, findsWidgets);
  }

  Future<void> launch(Directory folder) async {
    screen();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async {
        if (call.method != 'getApplicationSupportDirectory') {
          throw MissingPluginException();
        }
        return folder.path;
      },
    );
    await pumpWidget(const SizedBox.shrink());
    await runAsync(app.main);
    await pumpAndSettle();
  }

  void errorPage() {
    expect(find.text('暂时无法打开账本'), findsOneWidget);
    expect(find.text('已保留本地文件。请检查可用空间或恢复有效的账本文件后重试。'), findsOneWidget);
    expect(find.text('重新打开').hitTestable(), findsOneWidget);
    expect(widget<FilledButton>(find.byType(FilledButton)).enabled, isTrue);
    expect(find.byType(app.LedgerApp), findsNothing);
    expect(find.text('记录第一笔'), findsNothing);
  }

  Future<void> history(int count) async {
    await tapLabel('设置');
    await waitFor(find.text('$count 份'));
    await bottom();
    expect(find.text('最近本地快照'), findsOneWidget);
    expect(find.byTooltip('另存快照'), findsNWidgets(count));
  }

  Future<void> preview(String name, int count) async {
    await tapLabel(name);
    await waitFor(find.text('导入预览'));
    expect(find.text('识别到 $count 笔新记录 · 跳过 0 笔重复'), findsOneWidget);
    await tapLabel('取消');
    expect(find.text('导入预览'), findsNothing);
  }
}

String _fileContents(List<Book> books, {int version = 2}) => jsonEncode({
  'version': version,
  'active': books.first.id,
  'books': books.map((b) => b.toJson()).toList(),
});

// 仅模拟本地文件选择器返回的路径，读取、预览、确认和写入均走应用逻辑。
class _LocalPicker extends FilePicker {
  _LocalPicker(this.source);
  final File source;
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
  }) async => FilePickerResult([
    PlatformFile(
      path: source.path,
      name: source.uri.pathSegments.last,
      size: source.lengthSync(),
    ),
  ]);
}

// 仅在 A35 的 Zone 内拒绝 ledger.json 的读取，不改宿主机权限。
class _Unreadable extends Fake implements File {
  _Unreadable(this.file);
  final File file;
  int attempts = 0;
  @override
  Future<bool> exists() => file.exists();
  @override
  Future<String> readAsString({Encoding encoding = utf8}) async {
    attempts++;
    throw FileSystemException('模拟拒绝读取', file.path);
  }
}

void _storage() {
  late Directory dir;
  late File file;
  late Book old;
  setUp(() {
    final root = Directory.systemTemp.createTempSync('ledger-uat-home-');
    addTearDown(() => root.deleteSync(recursive: true));
    dir = Directory('${root.path}/support')..createSync();
    file = File('${dir.path}/ledger.json');
    old = legacyBook(DateTime(2025, 1, 1));
  });
  void seed(Book b, {int version = 1}) =>
      file.writeAsStringSync(_fileContents([b], version: version));
  Directory blockWrite() => Directory('${file.path}.new')..createSync();
  Future<List<File>> backups() => BackupFiles.history(dir, old);
  Finder upgradeFile() => find.textContaining(RegExp(r'^升级前_.*\.json$'));
  Book breakfastBook() => Book.empty('家庭账本').copyWith(rows: [_breakfast()]);

  testWidgets('英文系统语言模拟首次启动，空账本三项归零且提示记账', (t) async {
    t.platformDispatcher.localeTestValue = const Locale('en', 'US');
    addTearDown(t.platformDispatcher.clearLocaleTestValue);
    await t.launch(dir);
    expect(
      Localizations.localeOf(t.element(find.byType(BillList))),
      const Locale('zh', 'CN'),
    );
    t.empty();
    expect(find.text('设置月度预算'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('首笔早餐保存后停在设置，重新加载从概览显示唯一早餐', (t) async {
    await t.launch(dir);
    await t.tapLabel('记录第一笔');
    await t.click(_inside(find.byType(GridView), find.text('早餐')));
    await t.steps(['8', '保存']);
    await t.waitFor(find.text('已记 1 笔'));
    await t.steps(['返回', '设置']);
    t.tab('设置');
    await t.pump(const Duration(seconds: 2));
    await t.launch(dir);
    t.tab('概览');
    t.summary(1, 1, '8.00', '0.00', '8.00');
    expect(find.text('记录第一笔'), findsNothing);
    expect(find.text('这个账本还没有记录'), findsNothing);
    expect(find.text('早餐'), findsOneWidget);
    expect(t.listed.single.cents, 800);
    expect(day(t.listed.single.date), _today);
  });

  testWidgets('从临时主文件读取上次选中的旅行账本并隔离家庭流水', (t) async {
    final s = (await t.runAsync(() async {
      final s = await LedgerStore.open(dir);
      await s.save(_breakfast());
      await s.create('旅行');
      await s.save(_tx('工资收入', 5000));
      return s;
    }))!;
    await t.launch(dir);
    expect(t.store.book.id, s.book.id);
    expect(find.text('旅行'), findsOneWidget);
    t.summary(1, 1, '0.00', '50.00', '0.00');
    expect(t.listed.single.id, '工资收入');
    expect(find.text('早餐'), findsNothing);
    expect(find.text('¥8.00'), findsNothing);
  });

  testWidgets('旧版副本迁移后保留预算，唯一升级快照可预览六笔', (t) async {
    seed(old);
    await t.launch(dir);
    t.empty();
    expect(find.text('本月预算 ¥10,000'), findsOneWidget);
    await t.history(1);
    await t.preview(t.widget<Text>(upgradeFile()).data!, 6);
    expect(t.store.book.rows, isEmpty);
  });

  testWidgets('从本地完整文件合并六笔示例后重开，明细及快照数量不变', (t) async {
    seed(old);
    final source = File('${dir.path}/本人备份.json')
      ..writeAsBytesSync(Backup.encode(old, csv: false));
    FilePicker.platform = _LocalPicker(source);
    await t.launch(dir);
    t.empty();
    final before = (await t.runAsync(backups))!.single;
    await t.steps(['设置', '从本地文件导入']);
    await t.waitFor(find.text('导入预览'));
    expect(find.text('本人备份.json'), findsOneWidget);
    expect(find.text('识别到 6 笔新记录 · 跳过 0 笔重复'), findsOneWidget);
    await t.steps(['合并去重（推荐）', '确认导入']);
    await t.waitFor(find.text('已导入 6 笔新记录，新增 0 个分类'));
    await t.pump(const Duration(seconds: 2));
    await t.launch(dir);
    await t.tapLabel('明细');
    t.details(old.rows.map((r) => r.id).toList(), '519.90');
    expect((await t.runAsync(backups))!.single.path, before.path);
  });

  testWidgets('旧版早餐改成同额工资，升级后全部明细只列这一笔收入', (t) async {
    final rows = [...old.rows];
    rows[1] = _tx('工资收入', 700, id: rows[1].id, date: rows[1].date);
    seed(old.copyWith(rows: rows));
    await t.launch(dir);
    await t.tapLabel('明细');
    t.details(['sample-1'], '0.00', income: '7.00');
    expect(t.listed.single.toJson(), rows[1].toJson());
    expect(find.text('工资收入'), findsOneWidget);
  });

  test('旧版编号、名称、分类库或零点不同均保留六笔且没有升级快照', () async {
    for (final change in [
      {'id': 'personal'},
      {'name': '另一本'},
      {'catalogSource': 'personal'},
      {'created': wallStamp(old.created.add(const Duration(minutes: 1)))},
    ]) {
      final b = Book.fromJson({...old.toJson(), ...change});
      seed(b);
      for (var open = 0; open < 2; open++) {
        final s = await LedgerStore.open(dir);
        expect(s.book.toJson(), b.toJson(), reason: '$change');
        expect((jsonDecode(file.readAsStringSync()) as Json)['version'], 2);
        expect(await BackupFiles.history(dir, b), isEmpty);
      }
    }
  });

  for (final samples in [false, true]) {
    testWidgets(
      samples ? '升级后旧快照与新增快照都可预览，关闭后仍为空' : '无匹配示例的旧版副本重开两次只保留本人早餐和原快照',
      (t) async {
        final personal = old.copyWith(rows: [_tx('早餐', 900)]);
        seed(samples ? old : personal);
        final bytes = Backup.encode(personal, csv: false);
        final original = (await t.runAsync(
          () => BackupFiles.snapshot(dir, old, '个人快照.json', bytes),
        ))!;
        await t.launch(dir);
        if (!samples) {
          for (var i = 0; i < 2; i++) {
            await t.launch(dir);
            await t.tapLabel('明细');
            t.details(['早餐'], '9.00');
            expect(find.text('早餐'), findsOneWidget);
          }
        }
        await t.history(samples ? 2 : 1);
        expect(original.readAsBytesSync(), bytes);
        expect(find.text('个人快照.json'), findsOneWidget);
        if (samples) {
          await t.preview('个人快照.json', 1);
          await t.preview(t.widget<Text>(upgradeFile()).data!, 6);
          await t.tapLabel('概览');
          t.empty();
        } else {
          expect(upgradeFile(), findsNothing);
          expect((await t.runAsync(backups))!.single.path, original.path);
        }
      },
    );
  }

  testWidgets('快照目录恢复后点重新打开，迁移完成并可预览原六笔', (t) async {
    seed(old);
    final before = file.readAsBytesSync();
    final blocker = File('${dir.path}/backups-64656d6f')
      ..createSync(); // demo 的 UTF-8 十六进制
    await t.launch(dir);
    t.errorPage();
    expect(file.readAsBytesSync(), before);
    blocker.deleteSync();
    await t.tapLabel('重新打开');
    await t.waitFor(find.byType(app.LedgerApp));
    t.empty();
    await t.history(1);
    await t.preview(t.widget<Text>(upgradeFile()).data!, 6);
  });

  testWidgets('主文件为空、截断或未知版本均显示可重试的错误页并保留原文', (t) async {
    for (final invalid in [
      '',
      '{"version":2,"books":[',
      '{"version":99,"books":[]}',
    ]) {
      file.writeAsStringSync(invalid);
      await t.launch(dir);
      t.errorPage();
      expect(file.readAsStringSync(), invalid);
    }
  });

  Future<void> reject(List<Json> books, String active) async {
    file.writeAsStringSync(
      jsonEncode({'version': 2, 'books': books, 'active': active}),
    );
    final before = file.readAsBytesSync();
    await expectLater(LedgerStore.open(dir), throwsFormatException);
    expect(file.readAsBytesSync(), before);
  }

  test('空账本列表、失效当前编号和重复账本编号均拒绝打开，文件不变', () async {
    final b = breakfastBook();
    await reject([], b.id);
    await reject([b.toJson()], 'missing');
    await reject([
      b.toJson(),
      {...b.toJson(), 'name': '旅行'},
    ], b.id);
  });

  test('非当前账本的日期、金额、重复编号、分类或预算损坏均阻止整份加载', () async {
    final good = breakfastBook();
    final row = _tx('地铁', 500).toJson();
    final other = Book.empty('旅行').copyWith(rows: [Tx.fromJson(row)]).toJson();
    for (final change in [
      {'date': '2026-02-30T08:00:00.000'},
      {'cents': 0},
      {'categoryId': 'missing'},
    ]) {
      await reject([
        good.toJson(),
        {
          ...other,
          'rows': [
            {...row, ...change},
          ],
        },
      ], good.id);
    }
    await reject([
      good.toJson(),
      {
        ...other,
        'rows': [row, row],
      },
    ], good.id);
    await reject([
      good.toJson(),
      {...other, 'budget': -1},
    ], good.id);
  });

  testWidgets('首次创建目录失败，恢复后重试只生成一个家庭账本', (t) async {
    dir.deleteSync();
    final blocker = File(dir.path)..createSync();
    await t.launch(dir);
    t.errorPage();
    expect(file.existsSync(), isFalse);
    blocker.deleteSync();
    await t.tapLabel('重新打开');
    await t.waitFor(find.byType(app.LedgerApp));
    t.empty();
    expect(t.store.books.single.name, '家庭账本');
    expect(
      (await t.runAsync(() => LedgerStore.open(dir)))!.books.single.toJson(),
      t.store.book.toJson(),
    );
  });

  testWidgets('模拟分类资源不可读，重试仍在错误页且已有账本不变', (t) async {
    seed(breakfastBook(), version: 2);
    final before = file.readAsBytesSync();
    final messenger = t.binding.defaultBinaryMessenger;
    final previous = messenger.allMessagesHandler;
    rootBundle.evict(_asset);
    addTearDown(() async {
      messenger.allMessagesHandler = previous;
      rootBundle.evict(_asset);
      await rootBundle.loadString(_asset);
    });
    var reads = 0;
    messenger.allMessagesHandler = (channel, handler, message) {
      if (channel == 'flutter/assets' &&
          const StringCodec().decodeMessage(message) == _asset) {
        reads++;
        return Future.value(null);
      }
      return handler == null
          ? messenger.delegate.send(channel, message)
          : handler(message);
    };
    await t.launch(dir);
    t.errorPage();
    expect(reads, 1);
    // 清除 Flutter 缓存的失败 Future，让第二次触摸也真正请求资源。
    rootBundle.evict(_asset);
    await t.tapLabel('重新打开');
    expect(reads, 2);
    t.errorPage();
    expect(file.readAsBytesSync(), before);
  });

  testWidgets('模拟主文件不可读时连续重试两次，修复后仅恢复早餐八元', (t) async {
    final b = breakfastBook();
    seed(b, version: 2);
    final before = file.readAsBytesSync();
    final denied = _Unreadable(file);
    final realFile = Zone.current.bindUnaryCallback<File, String>(File.new);
    await IOOverrides.runZoned(() async {
      await t.launch(dir);
      t.errorPage();
      expect(denied.attempts, 1);
      await t.tap(find.text('重新打开'));
      await t.tap(find.text('重新打开'));
      await t.waitFor(
        find.byWidgetPredicate((w) => w is MaterialApp && denied.attempts == 3),
      );
      t.errorPage();
      expect(file.readAsBytesSync(), before);
    }, createFile: (path) => path == file.path ? denied : realFile(path));
    await t.tapLabel('重新打开');
    await t.waitFor(find.byType(app.LedgerApp));
    expect(t.store.book.toJson(), b.toJson());
    t.summary(1, 1, '8.00', '0.00', '8.00');
    expect(find.text('早餐'), findsOneWidget);
  });

  test('忽略未完成替换的二十元，正常保存五元后重开只有八元和五元', () async {
    final b = breakfastBook();
    seed(b, version: 2);
    final tmp = File('${file.path}.new')
      ..writeAsStringSync(
        _fileContents([
          b.copyWith(rows: [...b.rows, _tx('晚餐', 2000)]),
        ]),
      );
    final s = await LedgerStore.open(dir);
    expect(s.book.toJson(), b.toJson());
    final added = _tx('买菜', 500);
    await s.save(added);
    final reopened = await LedgerStore.open(dir);
    expect(
      reopened.book.rows.map((r) => r.toJson()),
      unorderedEquals([_breakfast().toJson(), added.toJson()]),
    );
    expect(tmp.existsSync(), isFalse);
  });

  test('升级写回失败保留原文件，成功生成的快照能还原整本旧账', () async {
    seed(old);
    final before = file.readAsBytesSync();
    blockWrite();
    await expectLater(
      LedgerStore.open(dir),
      throwsA(isA<FileSystemException>()),
    );
    expect(file.readAsBytesSync(), before);
    final snapshot = (await backups()).single;
    expect(snapshot.uri.pathSegments.last, startsWith('升级前_'));
    expect(
      Backup.preview(
        old.copyWith(rows: []),
        snapshot.readAsBytesSync(),
      ).replaced.toJson(),
      old.toJson(),
    );
  });

  testWidgets('写入失败保留早餐输入，恢复写入后重试并重开仅一笔八元', (t) async {
    await t.launch(dir);
    final before = file.readAsBytesSync();
    final blocker = blockWrite();
    await t.tapLabel('记一笔');
    await t.click(_inside(find.byType(GridView), find.text('早餐')));
    await t.steps(['8', '保存']);
    await t.waitFor(find.text(_writeFailure));
    expect(find.textContaining('已记下'), findsNothing);
    expect(find.text('已记 1 笔'), findsNothing);
    expect(
      t
          .widget<TextField>(find.byKey(const ValueKey('entry-amount')))
          .controller!
          .text,
      '8',
    );
    expect(t.store.book.rows, isEmpty);
    expect(file.readAsBytesSync(), before);
    blocker.deleteSync();
    await t.tapLabel('保存');
    await t.waitFor(find.text('已记 1 笔'));
    await t.tapLabel('返回');
    await t.pump(const Duration(seconds: 2));
    await t.launch(dir);
    expect(find.text('早餐'), findsOneWidget);
    expect(t.listed.single.cents, 800);
    t.summary(1, 1, '8.00', '0.00', '8.00');
  });

  testWidgets('切换旅行账本写入失败，关闭面板和重开后仍为家庭账本', (t) async {
    final first = Book.empty('家庭账本');
    file.writeAsStringSync(_fileContents([first, Book.empty('旅行')]));
    final before = file.readAsBytesSync();
    blockWrite();
    await t.launch(dir);
    await t.steps(['设置', '家庭账本', '旅行']);
    await t.waitFor(find.text(_writeFailure));
    await t.click(find.byTooltip('关闭'));
    await t.tapLabel('概览');
    t.empty();
    expect(t.store.book.id, first.id);
    expect(file.readAsBytesSync(), before);
    await t.launch(dir);
    t.empty();
    expect(t.store.book.id, first.id);
  });

  Matcher message(String text) =>
      throwsA(isA<FormatException>().having((e) => e.message, '提示', text));
  test('切换后拒绝原账本延迟删除，两本同编号早餐各自保留', () async {
    final a = Book.empty('甲').copyWith(rows: [_breakfast()]);
    final b = Book.empty('乙').copyWith(rows: [_tx('早餐', 1200)]);
    file.writeAsStringSync(_fileContents([a, b]));
    final s = await LedgerStore.open(dir);
    await s.select(b.id);
    await expectLater(s.delete('早餐', bookId: a.id), message('账本已切换，请重试'));
    final reopened = await LedgerStore.open(dir);
    expect(reopened.book.toJson(), b.toJson());
    await reopened.select(a.id);
    expect(reopened.book.toJson(), a.toJson());
  });

  test('切换尚未写完时排队的分类调整被拒绝，甲乙分类均不变', () async {
    final a = Book.empty('甲'), b = Book.empty('乙');
    file.writeAsStringSync(_fileContents([a, b]));
    final s = await LedgerStore.open(dir);
    final switching = s.select(b.id);
    expect(s.book.id, a.id);
    final editing = s.setCategories(s.book.categories.reversed.toList());
    await switching;
    await expectLater(editing, message('账本已切换，请重试'));
    expect(s.book.id, b.id);
    expect(s.books.map((book) => book.toJson()), [a.toJson(), b.toJson()]);
    final reopened = await LedgerStore.open(dir);
    expect(reopened.book.id, b.id);
    expect(reopened.books.map((book) => book.toJson()), [
      a.toJson(),
      b.toJson(),
    ]);
  });

  test('旧合并预览不能覆盖后来记下的八元早餐', () async {
    final s = LedgerStore.memory();
    await s.create('甲');
    final base = s.book;
    final incoming = base.copyWith(rows: [_tx('买菜', 500)]);
    final plan = Backup.preview(base, Backup.encode(incoming, csv: false));
    expect(plan.added, 1);
    await s.save(_breakfast());
    await expectLater(
      s.replace(plan.merged, expected: base),
      message('当前账本已变动，请重新预览后再操作'),
    );
    expect(s.book.rows.single.toJson(), _breakfast().toJson());
  });

  test('预览仍有效也不能用乙的编号替换甲，选择和两本内容保持不变', () async {
    final a = Book.empty('甲').copyWith(rows: [_breakfast()]);
    final b = Book.empty('乙').copyWith(rows: [_salary()]);
    file.writeAsStringSync(_fileContents([a, b]));
    final before = file.readAsBytesSync();
    final s = await LedgerStore.open(dir);
    await expectLater(
      s.replace(s.books.last, expected: s.book),
      message('只能更新当前账本'),
    );
    expect(s.book.id, a.id);
    expect(s.books.map((book) => book.toJson()), [a.toJson(), b.toJson()]);
    expect(file.readAsBytesSync(), before);
  });

  test('选择不存在的编号被拒绝，重开仍选中家庭账本', () async {
    final s = await LedgerStore.open(dir);
    final initial = s.book;
    await expectLater(s.select('missing'), message('账本不存在'));
    expect(s.book.id, initial.id);
    expect((await LedgerStore.open(dir)).book.toJson(), initial.toJson());
  });

  testWidgets('删除最后一笔并确认，概览与从主文件重开后均回到空账', (t) async {
    seed(breakfastBook(), version: 2);
    await t.launch(dir);
    await t.longPress(find.text('早餐'));
    await t.pumpAndSettle();
    await t.steps(['删除', '确认删除']);
    await t.waitFor(find.text('记录第一笔'));
    t.empty();
    await t.launch(dir);
    t.empty();
  });
}

void _analytics(WidgetTester t, String lens, String period) {
  t.tab('统计');
  for (final label in [lens, period]) {
    expect(
      find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.selected == true,
        ),
      ),
      findsOneWidget,
      reason: label,
    );
  }
}

void _navigation() {
  testWidgets('从记录第一笔打开常用支出，未输入返回仍可再次进入', (t) async {
    await t.home([]);
    final id = t.store.book.id;
    for (var i = 0; i < 2; i++) {
      await t.tapLabel('记录第一笔');
      expect(find.byType(EntryPage), findsOneWidget);
      t.selected('支出');
      t.selected('常用 · 12');
      expect(
        _inside(find.byType(GridView), find.text('早餐')).hitTestable(),
        findsOneWidget,
      );
      expect(t.store.book.rows, isEmpty);
      await t.tapLabel('返回');
      t.empty();
      expect(t.store.book.id, id);
    }
  });

  testWidgets('底栏顺序和加号样式固定，概览上下滚动后五个入口都可用', (t) async {
    final dir = Directory.systemTemp.createTempSync('ledger-uat-nav-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final book = Book.empty('家庭账本').copyWith(rows: _batch(14));
    File('${dir.path}/ledger.json').writeAsStringSync(_fileContents([book]));
    await t.launch(dir);
    expect(t.view.viewInsets.bottom, 0);
    t.tab('概览');
    final original = [for (final name in _nav) t.getCenter(_pill(name))];
    for (var i = 1; i < original.length; i++) {
      expect(original[i].dy, closeTo(original[0].dy, 1));
      expect(original[i].dx, greaterThan(original[i - 1].dx));
    }
    final add = _pill('记一笔');
    expect(_inside(add, find.byIcon(Icons.add)), findsOneWidget);
    expect(t.widget<Pill>(add).bg, launcherBlue);
    expect(t.widget<Pill>(add).fg, Colors.white);
    for (final offset in [-300.0, 160.0]) {
      final before = t.scroll.pixels;
      await t.drag(find.byType(ListView), Offset(0, offset));
      await t.pumpAndSettle();
      expect(
        t.scroll.pixels,
        offset < 0 ? greaterThan(before) : lessThan(before),
      );
      t.tab('概览');
      for (final (i, name) in _nav.indexed) {
        expect(t.getCenter(_pill(name).hitTestable()), original[i]);
        expect(t.widget<Pill>(_pill(name)).onTap, isNotNull);
      }
    }
    await t.tapLabel('记一笔');
    expect(find.byType(EntryPage), findsOneWidget);
  });

  testWidgets('从底栏进统计默认本月支出结构，切到本年仅累计同年支出', (t) async {
    await t.home([_breakfast(), _tx('买菜', 1200, date: _lastMonth)]);
    await t.tapLabel('统计');
    _analytics(t, '支出结构', '本月');
    final total = _near('期间总支出', Column);
    expect(_inside(total, find.text('¥8.00')), findsOneWidget);
    await t.tapLabel('本年');
    _analytics(t, '支出结构', '本年');
    final annual = _month == 1 ? '¥8.00' : '¥20.00';
    expect(_inside(total, find.text(annual)), findsOneWidget);
  });

  testWidgets('旅行账本名称和箭头均进入当前设置，左上返回同一概览', (t) async {
    await t.home([], name: '旅行');
    final id = t.store.book.id;
    for (final f in [
      find.text('旅行'),
      find.byIcon(Icons.chevron_right_rounded).first,
    ]) {
      await t.click(f);
      t.tab('设置');
      expect(find.text('账本与设置'), findsOneWidget);
      expect(_inside(_hero, find.text('旅行')), findsOneWidget);
      await t.click(find.byType(BackButton));
      t.tab('概览');
      expect(t.store.book.id, id);
      expect(find.text('旅行'), findsOneWidget);
    }
  });

  testWidgets('依次从各普通标签系统返回一次都直接到概览', (t) async {
    await t.home([_breakfast()]);
    for (final (source, previous) in [
      ('明细', '设置'),
      ('统计', '明细'),
      ('设置', '统计'),
    ]) {
      await t.steps([previous, source]);
      t.tab(source);
      await t.back();
      t.tab('概览');
      expect(find.text('1 笔 ›'), findsOneWidget);
    }
  });

  testWidgets('重按统计标签保留季度消费洞察及原滚动位置', (t) async {
    await t.home([
      _breakfast(),
      _tx('买菜', 2200),
      _tx('地铁', 300),
      _tx('房租', 50000),
    ], height: 640);
    await t.steps(['统计', '季度', '消费洞察']);
    await t.drag(find.byType(ListView), const Offset(0, -130));
    await t.pumpAndSettle();
    final offset = t.scroll.pixels;
    expect(offset, greaterThan(0));
    await t.tapLabel('统计');
    expect(t.scroll.pixels, offset);
    _analytics(t, '消费洞察', '季度');
  });

  testWidgets('四个普通标签各打开一层记账页，左上返回保留来源且未增账', (t) async {
    await t.home([_breakfast()]);
    for (final name in ['概览', '明细', '统计', '设置']) {
      await t.steps([name, '记一笔']);
      expect(find.byType(EntryPage, skipOffstage: false), findsOneWidget);
      await t.click(find.byType(BackButton));
      expect(find.byType(EntryPage, skipOffstage: false), findsNothing);
      t.tab(name);
      expect(t.store.book.rows.single.toJson(), _breakfast().toJson());
    }
  });

  testWidgets('明细搜索模拟系统键盘边距时底栏消失，收起恢复选中', (t) async {
    await t.home([_breakfast()]);
    await t.tapLabel('明细');
    await showBillFilters(t);
    await t.tap(billSearch);
    await t.pumpAndSettle();
    expect(t.testTextInput.isVisible, isTrue);
    t.view.viewInsets = const FakeViewPadding(bottom: 310);
    await t.pumpAndSettle();
    expect(
      MediaQuery.viewInsetsOf(t.element(find.byType(PageFrame))).bottom,
      310,
    );
    expect(find.text('账单明细'), findsOneWidget);
    final visible = [
      for (final name in _nav)
        if (_pill(name).hitTestable().evaluate().isNotEmpty)
          '$name ${t.getRect(_pill(name))}',
    ];
    t.testTextInput.hide();
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    t.tab('明细');
    expect(visible, isEmpty, reason: '键盘出现时底栏不应继续显示并可点击');
  });

  testWidgets('点两笔只查本月截至今天的全部收支，点来源标签恢复概览', (t) async {
    await t.home([
      _breakfast(),
      _tx('工资收入', 5000),
      _tx('买菜', 900, date: _lastMonth),
      _tx('地铁', 500, date: _when(1)),
    ]);
    await t.tapLabel('2 笔 ›');
    t.details(['早餐', '工资收入'], '8.00', income: '50.00');
    t.selected('全部');
    await t.checkBillPeriod('本月', 2);
    await t.tapLabel('概览');
    t.tab('概览');
    expect(find.byType(BillsPage), findsNothing);
    expect(find.text('2 笔 ›'), findsOneWidget);
    expect(t.listed, hasLength(4));
  });

  testWidgets('空账本点零笔打开带本月筛选的空结果，提供重置入口', (t) async {
    await t.home([]);
    await t.tapLabel('0 笔 ›');
    t.details([], '0.00');
    expect(find.text('重置筛选').hitTestable(), findsOneWidget);
    await t.checkBillPeriod('本月', 0);
  });

  testWidgets('从三餐明细系统返回只退一层，回到概览四组图例', (t) async {
    await t.home([_breakfast()]);
    await t.tapLabel('一日三餐');
    t.details(['早餐'], '8.00');
    await t.back();
    t.tab('概览');
    for (final label in _legend) {
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
  });

  testWidgets('重按高亮明细解除三餐和月份限制，去除来源返回箭头', (t) async {
    await t.home([_breakfast(), _tx('地铁', 300, date: _lastMonth)]);
    await t.tapLabel('一日三餐');
    t.details(['早餐'], '8.00');
    expect(find.byType(BackButton), findsOneWidget);
    await t.tapLabel('明细');
    t.details(['早餐', '地铁'], '11.00');
    expect(find.byType(BackButton), findsNothing);
    expect(find.text('重置筛选'), findsNothing);
    t.selected('全部');
    await t.checkBillPeriod('全部日期', 2);
    await showBillFilters(t);
    t.selected('全部分类');
  });

  testWidgets('临时明细转到设置后系统返回不再回临时明细', (t) async {
    await t.home([_breakfast()]);
    await t.tapLabel('1 笔 ›');
    t.details(['早餐'], '8.00');
    await t.tapLabel('设置');
    t.tab('设置');
    expect(find.text('账本与设置'), findsOneWidget);
    await t.back();
    t.tab('概览');
    expect(find.byType(BillsPage), findsNothing);
    expect(find.text('1 笔 ›'), findsOneWidget);
  });

  testWidgets('三餐明细里新增买菜不放宽筛选，系统返回后月支出十三元', (t) async {
    await t.home([_breakfast()]);
    await t.steps(['一日三餐', '记一笔', '买菜', '5', '保存', '返回']);
    t.details(['早餐'], '8.00');
    expect(find.text('买菜'), findsNothing);
    await t.back();
    t.tab('概览');
    t.summary(1, 2, '13.00', '0.00', '13.00');
    expect(find.text('买菜'), findsOneWidget);
    expect(find.text('早餐'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('季度月度支出明细点箭头，恢复所选月份和图表位置', (t) async {
    final first = DateTime(_year, (_month - 1) ~/ 3 * 3 + 1);
    final title = '$_year年${first.month}月';
    await t.home([_breakfast(), _tx('买菜', 2200, date: first)], height: 700);
    await t.steps(['统计', '季度', '收支结余']);
    await t.drag(find.byType(ListView), const Offset(0, -100));
    await t.pumpAndSettle();
    final bar = find.bySemanticsLabel('$title，支出¥22.00，收入¥0.00');
    await t.click(bar);
    expect(find.text(title), findsOneWidget);
    final before = t.getRect(bar);
    final offset = t.scroll.pixels;
    expect(offset, greaterThan(0));
    await t.tapLabel('月度支出');
    t.details(['买菜'], '22.00');
    await t.click(find.byType(BackButton));
    _analytics(t, '收支结余', '季度');
    expect(t.scroll.pixels, offset);
    expect(t.getRect(bar), before);
    expect(find.text(title), findsOneWidget);
  }, skip: _month % 3 == 1); // 本季度首月按天展示，尚无可切换的月份。

  testWidgets('从本月收入退出再进底栏统计重新选中本月支出结构', (t) async {
    await t.home([_salary(), _breakfast(), _tx('买菜', 1200, date: _lastMonth)]);
    await t.tapLabel('本月收入 ›');
    _analytics(t, '收入来源', '本月');
    await t.steps(['概览', '统计']);
    _analytics(t, '支出结构', '本月');
    expect(_inside(_near('期间总支出', Column), find.text('¥8.00')), findsOneWidget);
  });

  testWidgets('从未设预算入口和已有预算进度条分别检查空白及两位金额', (t) async {
    await t.home([]);
    await t.tapLabel('设置月度预算');
    expect(find.text('设置月度支出预算'), findsOneWidget);
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    await t.tapLabel('取消');
    await t.store.setBudget(120000);
    await t.pumpAndSettle();
    await t.click(find.byType(LinearProgressIndicator));
    expect(find.text('设置月度支出预算'), findsOneWidget);
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      '1200.00',
    );
  });

  testWidgets('本月收入卡只统计本月工资，不计上月收入和本月早餐', (t) async {
    await t.home([
      _salary(),
      _breakfast(),
      _tx('奖金收入', 20000, date: _lastMonth),
    ]);
    await t.tapLabel('本月收入 ›');
    _analytics(t, '收入来源', '本月');
    final panel = _near('期间总收入', Panel);
    expect(_inside(panel, find.text('+¥500.00')), findsOneWidget);
    expect(_inside(panel, find.text('1 笔收入')), findsOneWidget);
  });

  testWidgets('年度支出卡合计一月与本月，排除去年五十元', (t) async {
    await t.home([
      _breakfast(),
      _tx('买菜', 1200, date: DateTime(_year)),
      _tx('地铁', 5000, date: DateTime(_year, 1, 0)),
    ]);
    await t.tapLabel('$_year年支出 ›');
    _analytics(t, '支出结构', '本年');
    final total = _near('期间总支出', Column);
    expect(_inside(total, find.text('¥20.00')), findsOneWidget);
    await t.tapLabel('期间总支出');
    t.details(['早餐', '买菜'], '20.00');
    await t.tapLabel('统计');
    _analytics(t, '支出结构', '本年');
    expect(_inside(total, find.text('¥20.00')), findsOneWidget);
    await t.steps(['概览', '统计']);
    _analytics(t, '支出结构', '本月');
    final monthly = _month == 1 ? '¥20.00' : '¥8.00';
    expect(_inside(total, find.text(monthly)), findsOneWidget);
  });

  testWidgets('本月无收入、本年无支出时卡片分别打开对应空统计', (t) async {
    await t.home([_breakfast()]);
    await t.tapLabel('本月收入 ›');
    _analytics(t, '收入来源', '本月');
    expect(find.text('这段时间还没有收入'), findsOneWidget);
    await t.back();
    await t.store.replace(
      t.store.book.copyWith(rows: [_salary()]),
      expected: t.store.book,
    );
    await t.pumpAndSettle();
    await t.tapLabel('$_year年支出 ›');
    _analytics(t, '支出结构', '本年');
    expect(find.text('这段时间还没有支出'), findsOneWidget);
  });

  testWidgets('点环心或彩色弧段均只看本月两笔二十元支出', (t) async {
    await t.home([
      _breakfast(),
      _tx('买菜', 1200),
      _tx('晚餐', 6000, date: _lastMonth),
    ]);
    final circle = t.getRect(_ring);
    for (final point in [
      circle.center,
      circle.centerRight - const Offset(7, 0),
    ]) {
      await t.tapAt(point);
      await t.pumpAndSettle();
      _analytics(t, '支出结构', '本月');
      expect(
        _inside(_near('期间总支出', Column), find.text('¥20.00')),
        findsOneWidget,
      );
      await t.back();
      t.tab('概览');
    }
  });

  testWidgets('只有上月支出，点空环图只看本月无支出提示', (t) async {
    await t.home([_tx('早餐', 800, date: _lastMonth)]);
    await t.tapLabel('$_month月');
    _analytics(t, '支出结构', '本月');
    expect(find.text('这段时间还没有支出'), findsOneWidget);
  });

  testWidgets('环图语义节点包含按钮提示，派发点击动作进入本月结构', (t) async {
    await t.home([_breakfast()]);
    final node = t.getSemantics(_ring);
    expect(node.label, contains('查看支出结构统计'));
    expect(node.flagsCollection.isButton, isTrue);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    node.owner!.performAction(node.id, SemanticsAction.tap);
    await t.pumpAndSettle();
    _analytics(t, '支出结构', '本月');
  });

  testWidgets('累计金额、记录天数及主卡空白均不打开页面或弹层', (t) async {
    await t.home([_breakfast()]);
    final title = '$_month月累计支出 · 已认真记录 1 天';
    for (final point in [
      t.getCenter(_inside(_near(title, Column), find.text('¥8.00'))),
      t.getCenter(find.text(title)),
      t.getTopLeft(_hero) + const Offset(18, 13),
    ]) {
      await t.tapAt(point);
      await t.pumpAndSettle();
      t.tab('概览');
      t.summary(1, 1, '8.00', '0.00', '8.00');
      expect(ModalRoute.of(t.element(_hero))!.isCurrent, isTrue);
    }
  });
}

// 同一个 Paint 会被复用。逐次抄下绘制参数，不读绘制完成后最后一笔的颜色。
class _RingCanvas extends Fake implements Canvas {
  final arcs = <({double start, double sweep, Color color})>[];
  @override
  void drawArc(
    Rect rect,
    double startAngle,
    double sweepAngle,
    bool useCenter,
    Paint paint,
  ) {
    expect(rect.width, rect.height);
    expect(useCenter, isFalse);
    expect(paint.style, PaintingStyle.stroke);
    expect(paint.strokeWidth, greaterThan(0));
    arcs.add((start: startAngle, sweep: sweepAngle, color: paint.color));
  }
}

void _percentages(WidgetTester t, List<int> values) {
  for (final (i, name) in _legend.indexed) {
    final row = _near(name, Row);
    expect(
      _inside(row, find.text('${values[i]}%')),
      findsOneWidget,
      reason: name,
    );
    expect(
      t
          .widget<CircleAvatar>(_inside(row, find.byType(CircleAvatar)))
          .backgroundColor,
      _colors[i],
    );
  }
}

void _arcs(WidgetTester t, List<int> percentages) {
  _percentages(t, percentages);
  expect(find.text('$_month月').hitTestable(), findsOneWidget);
  final canvas = _RingCanvas();
  t.widget<CustomPaint>(_ring).painter!.paint(canvas, t.getSize(_ring));
  final nonzero = percentages.indexed.where((e) => e.$2 != 0);
  if (nonzero.length <= 1) {
    final arc = canvas.arcs.single;
    // Paint 以 float32 存通道，按设计色的八位通道逐项比较。
    expect(
      arc.color.toARGB32(),
      nonzero.isEmpty ? 0xfff1f3f6 : _colors[nonzero.single.$1].toARGB32(),
    );
    expect(arc.sweep, closeTo(2 * math.pi, 1e-8));
    return;
  }
  expect(canvas.arcs, hasLength(nonzero.length));
  double start = -math.pi / 2;
  for (final (j, (i, share)) in nonzero.indexed) {
    final arc = canvas.arcs[j];
    final end = start + 2 * math.pi * share / 100;
    expect(arc.color.toARGB32(), _colors[i].toARGB32());
    expect(arc.start, greaterThan(start));
    expect(arc.start + arc.sweep, lessThan(end));
    expect(arc.sweep, greaterThan((end - start) * .8));
    expect(arc.start + arc.sweep / 2, closeTo((start + end) / 2, 1e-8));
    start = end;
  }
}

String _heading(DateTime d) =>
    '${d.year == _year ? '' : '${d.year}年'}${d.month}月${d.day}日 · 周${'一二三四五六日'[d.weekday - 1]}';
void _daily(WidgetTester t, DateTime date, {String? expense, String? income}) {
  final title = _heading(date);
  expect(find.text(title), findsOneWidget);
  final row = _near(title, Row);
  final labels = t.widgetList<Pill>(_inside(row, find.byType(Pill)));
  expect(labels.map((p) => (p.label, p.fg)), [
    if (income != null) ('+¥$income', green),
    if (expense != null) ('¥$expense', orange),
  ], reason: title);
  if (income != null && expense != null) {
    expect(
      t.getRect(_inside(row, find.text('+¥$income'))).right,
      lessThan(t.getRect(_inside(row, find.text('¥$expense'))).left),
    );
  }
}

void _summaryCases() {
  testWidgets('同日两笔支出与另日纯收入，去重两天三笔不冲抵', (t) async {
    await t.home([
      _tx('早餐', 800, date: DateTime(_year, _month, 3)),
      _tx('买菜', 2200, date: DateTime(_year, _month, 3, 19)),
      _tx('工资收入', 50000, date: DateTime(_year, _month, 5)),
    ]);
    t.summary(2, 3, '30.00', '500.00', '30.00');
  }, skip: _today.day <= 5);

  testWidgets('空账本只记工资收入也计一天，零支出为完整浅灰环及四项零占比', (t) async {
    await t.home([]);
    await t.steps(['记一笔', '收入']);
    await t.click(_inside(find.byType(GridView), find.text('工资收入')));
    await t.steps(['5', '0', '0', '保存', '返回']);
    t.summary(1, 1, '0.00', '500.00', '0.00');
    expect(find.text('工资收入'), findsOneWidget);
    expect(find.text('记录第一笔'), findsNothing);
    expect(find.text('这个账本还没有记录'), findsNothing);
    _arcs(t, [0, 0, 0, 0]);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('只有上月六十元时本月为零而最近仍列上月流水', (t) async {
    await t.home([_tx('买菜', 6000, date: _lastMonth)]);
    t.summary(0, 0, '0.00', '0.00', '60.00');
    expect(find.text('记录第一笔'), findsNothing);
    expect(find.text('买菜'), findsOneWidget);
    _daily(t, _lastMonth, expense: '60.00');
  }, skip: _month == 1);

  testWidgets('按运行日核对月初零点、上月末分钟、今天末分钟与明天零点', (t) async {
    await t.home([
      _tx('早餐', 100, date: DateTime(_year, _month, 0, 23, 59)),
      _tx('买菜', 200, date: DateTime(_year, _month)),
      _tx('地铁', 400, date: _when(0, 23, 59)),
      _tx('零食', 800, date: _when(1, 0)),
    ]);
    t.summary(2, 2, '6.00', '0.00', '7.00');
    expect(find.text('零食'), findsOneWidget);
    _daily(t, _when(1), expense: '8.00');
  }, skip: _month == 1 || _today.day == 1);

  testWidgets('年初零点计入年支出，去年末和明天排除，今日晚间收入计入', (t) async {
    await t.home([
      _tx('地铁', 900, date: DateTime(_year, 1, 0, 23, 59)),
      _tx('早餐', 200, date: DateTime(_year)),
      _tx('工资收入', 500, date: _when(0, 23, 59)),
      _tx('零食', 700, date: _when(1, 0)),
    ]);
    final january = _month == 1;
    t.summary(
      january && _today.day != 1 ? 2 : 1,
      january ? 2 : 1,
      january ? '2.00' : '0.00',
      '5.00',
      '2.00',
    );
  });

  testWidgets('千分位跨元进位仍保留分，收入绿色年度支出橙色', (t) async {
    await t.home([_tx('早餐', 99999), _tx('买菜', 2), _tx('工资收入', 1200050)]);
    t.summary(1, 3, '1,000.01', '12,000.50', '1,000.01');
    for (final (label, value, color) in [
      ('本月收入 ›', '¥12,000.50', green),
      ('$_year年支出 ›', '¥1,000.01', orange),
    ]) {
      expect(
        t
            .widget<Text>(_inside(_near(label, Column), find.text(value)))
            .style!
            .color,
        color,
      );
    }
  });

  testWidgets('窄屏长账本名省略仍可进设置，月年日三处最大金额完整', (t) async {
    final name = '家庭日常收支' * 4;
    await t.home(
      [_tx('买菜', 99999999999), _tx('早餐', 99999999999)],
      name: name,
      width: 320,
    );
    const total = '1,999,999,999.98';
    t.summary(1, 2, total, '0.00', total);
    _daily(t, _today, expense: total);
    final amount = find.text('¥$total');
    expect(amount, findsNWidgets(3));
    for (var i = 0; i < 3; i++) {
      final rect = t.getRect(amount.at(i));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
      expect(
        t.renderObject<RenderParagraph>(amount.at(i)).didExceedMaxLines,
        isFalse,
      );
    }
    final title = t.widget<Text>(find.text(name));
    expect(title.maxLines, 1);
    expect(title.overflow, TextOverflow.ellipsis);
    expect(
      t.renderObject<RenderParagraph>(find.text(name)).didExceedMaxLines,
      isTrue,
    );
    await t.tapLabel(name);
    t.tab('设置');
    expect(find.text('账本与设置'), findsOneWidget);
  });

  testWidgets('从家庭三餐明细切换旅行，只汇总地铁且普通明细不继承筛选', (t) async {
    await t.home([_breakfast()]);
    final s = t.store;
    final family = s.book.id;
    await s.create('旅行');
    await s.save(_tx('地铁', 500));
    await s.select(family);
    await t.pumpAndSettle();
    await t.tapLabel('一日三餐');
    t.details(['早餐'], '8.00');
    await t.steps(['设置', '家庭账本', '旅行', '概览']);
    expect(find.text('旅行'), findsOneWidget);
    t.summary(1, 1, '5.00', '0.00', '5.00');
    _percentages(t, [0, 0, 0, 100]);
    expect(t.listed.single.id, '地铁');
    await t.tapLabel('明细');
    t.details(['地铁'], '5.00');
    expectBillPeriod('全部日期', 1);
    t.selected('全部');
    await showBillFilters(t);
    t.selected('全部分类');
    expect(find.text('重置筛选'), findsNothing);
  });

  testWidgets('概览左滑把早餐改成买菜，月日金额和图例同步更新', (t) async {
    await t.home([_breakfast()]);
    _percentages(t, [0, 100, 0, 0]);
    await t.drag(find.text('早餐'), const Offset(-160, 0));
    await t.pumpAndSettle();
    await t.steps(['编辑', '常用 · 12']);
    await t.click(_inside(find.byType(GridView), find.text('买菜')));
    await t.steps(['1', '2', '保存', '返回']);
    t.summary(1, 1, '12.00', '0.00', '12.00');
    _daily(t, _today, expense: '12.00');
    _percentages(t, [100, 0, 0, 0]);
    expect(t.listed.single.id, '早餐');
    expect(find.text('买菜'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('从详情把早餐改到上月最后一天，本月清零而年度和日合计保留', (t) async {
    await t.home([_breakfast()]);
    await t.steps(['早餐', '编辑这笔', '${two(_month)}/${two(_today.day)}']);
    await t.click(find.byTooltip('上个月'));
    await t.click(
      _inside(find.byType(BottomSheet), find.text('${_lastMonth.day}')),
    );
    await t.steps(['保存', '返回']);
    await t.click(find.byType(BackButton));
    t.summary(0, 0, '0.00', '0.00', '8.00');
    expect(day(t.listed.single.date), _lastMonth);
    _daily(t, _lastMonth, expense: '8.00');
    await t.pump(const Duration(seconds: 2));
  }, skip: _month == 1);
}

void _legendCases() {
  testWidgets('单组早餐晚餐完整橙环，无缺口且仅三餐百分之百', (t) async {
    await t.home([_breakfast(), _tx('晚餐', 1200)]);
    _arcs(t, [0, 100, 0, 0]);
  });
  testWidgets('四段从正上方顺时针蓝橙紫绿留间隔，排除收入与上月早餐', (t) async {
    await t.home([
      _tx('买菜', 4000),
      _tx('早餐', 3000),
      _tx('房租', 2000),
      _tx('地铁', 1000),
      _salary(),
      _tx('早餐', 2000, id: '上月', date: _lastMonth),
    ]);
    _arcs(t, [40, 30, 20, 10]);
  });
  testWidgets('超市购物和房贷只画蓝紫两段，分别占四分之三和四分之一', (t) async {
    await t.home([_tx('超市购物', 3000), _tx('房贷', 1000)]);
    _arcs(t, [75, 0, 25, 0]);
  });
  testWidgets('三组等额分别舍入为三十三，不人为补足百分之百', (t) async {
    await t.home([_tx('买菜', 100), _tx('早餐', 100), _tx('房租', 100)]);
    _percentages(t, [33, 33, 33, 0]);
  });
  testWidgets('半个百分点各自向上取整，买菜八十八早餐十三', (t) async {
    await t.home([_tx('买菜', 700), _tx('早餐', 100)]);
    _percentages(t, [88, 13, 0, 0]);
  });
  testWidgets('三餐占比取整为零仍可点进查到一分钱早餐', (t) async {
    await t.home([_tx('买菜', 999), _tx('早餐', 1)]);
    _percentages(t, [100, 0, 0, 0]);
    await t.tapLabel('一日三餐');
    t.details(['早餐'], '0.01');
    expect(find.text('早餐'), findsOneWidget);
  });

  void drill(
    String title,
    int index,
    List<Tx> Function() rows,
    List<String> ids,
    String amount,
  ) {
    testWidgets(title, (t) async {
      await t.home(
        rows(),
        categories: [
          ...Catalog.defaults,
          if (index == 3) ...[
            const Category(
              id: 'custom',
              name: '学习',
              icon: 'group0.0',
              income: false,
            ),
            const Category(
              id: 'books',
              name: '书费',
              icon: 'group0.0',
              income: false,
              parentId: 'custom',
            ),
          ],
        ],
      );
      final label = _legend[index];
      final dot = _inside(_near(label, Row), find.byType(CircleAvatar));
      expect(t.widget<CircleAvatar>(dot).backgroundColor, _colors[index]);
      await t.tapLabel(label);
      t.details(ids, amount);
      for (final id in ids) {
        expect(_inRow(id, find.text(id)), findsOneWidget);
      }
      t.selected('支出');
      t.selected(index == 0 ? '生活＋购物' : label);
      await t.checkBillPeriod('本月', ids.length);
    });
  }

  drill(
    '蓝色生活开支只查本月买菜和超市购物',
    0,
    () => [
      _tx('买菜', 1000),
      _tx('超市购物', 2000),
      _breakfast(),
      _tx('买菜', 300, id: '上月', date: _lastMonth),
    ],
    ['买菜', '超市购物'],
    '30.00',
  );
  drill(
    '橙色三餐只查早餐和晚餐，排除零食与收入',
    1,
    () => [_breakfast(), _tx('晚餐', 1500), _tx('零食', 1000), _tx('工资收入', 5000)],
    ['早餐', '晚餐'],
    '23.00',
  );
  drill(
    '紫色金融家庭只查房贷房租，排除手机话费',
    2,
    () => [_tx('房贷', 30000), _tx('房租', 20000), _tx('手机话费', 3000)],
    ['房贷', '房租'],
    '500.00',
  );
  drill(
    '绿色医疗其他覆盖药品费地铁和自建书费',
    3,
    () => [
      _tx('药品费', 500),
      _tx('地铁', 300),
      Tx(
        id: '书费',
        categoryId: 'books',
        income: false,
        cents: 1200,
        date: _when(0),
      ),
      _tx('买菜', 1000),
    ],
    ['药品费', '地铁', '书费'],
    '20.00',
  );

  testWidgets('三餐仅上月有记录或已删除该大类时，点图例不放宽为全部支出', (t) async {
    await t.home([_tx('买菜', 1000), _tx('早餐', 800, date: _lastMonth)]);
    for (final removed in [false, true]) {
      if (removed) {
        await t.store.delete('早餐');
        await t.store.setCategories(
          t.store.book.categories
              .where((c) => c.id != 'group0' && c.parentId != 'group0')
              .toList(),
        );
        await t.pumpAndSettle();
      }
      _percentages(t, [100, 0, 0, 0]);
      await t.tapLabel('一日三餐');
      t.details([], '0.00');
      expect(find.text('早餐'), findsNothing);
      await t.checkBillPeriod('本月', 0);
      t.selected('支出');
      t.selected('一日三餐');
      await t.back();
    }
  });

  testWidgets('预置三餐在管理页改名调序，橙色图例下仍选中用餐并列早餐', (t) async {
    await t.home([_breakfast()]);
    await t.steps(['设置', '分类与图标管理', '一日三餐']);
    await t.enterText(find.byType(TextField).last, '用餐');
    await t.tapLabel('保存');
    await t.click(find.byTooltip('下移大类').first);
    expect(t.store.book.groups(false)[1].name, '用餐');
    await t.click(find.byType(BackButton));
    await t.tapLabel('概览');
    _percentages(t, [0, 100, 0, 0]);
    await t.tapLabel('一日三餐');
    t.details(['早餐'], '8.00');
    t.selected('用餐');
    expect(find.text('早餐'), findsOneWidget);
  });

  testWidgets('同名自建三餐不冒充预置大类，归入医疗其他并可查自建子类', (t) async {
    final categories = [
      for (final c in Catalog.defaults)
        c.id == 'group0' ? Category.fromJson({...c.toJson(), 'name': '用餐'}) : c,
      const Category(
        id: 'personal',
        name: '一日三餐',
        icon: 'group0.0',
        income: false,
      ),
      const Category(
        id: 'sub',
        name: '自制餐',
        icon: 'group0.0',
        income: false,
        parentId: 'personal',
      ),
    ];
    await t.home([
      Tx(
        id: 'new',
        categoryId: 'sub',
        income: false,
        cents: 800,
        date: _when(0),
      ),
    ], categories: categories);
    _percentages(t, [0, 0, 0, 100]);
    await t.tapLabel('医疗其他');
    t.details(['new'], '8.00');
    expect(find.text('自制餐'), findsOneWidget);
  });

  testWidgets('管理页面将零食移到三餐，旧账图例更新且十元总额不变', (t) async {
    await t.home([_tx('零食', 1000)]);
    _percentages(t, [100, 0, 0, 0]);
    await t.steps(['设置', '分类与图标管理', '零食']);
    await t.click(find.byType(DropdownButtonFormField<String>));
    await t.click(find.text('一日三餐').last);
    await t.tapLabel('保存');
    await t.click(find.byType(BackButton));
    await t.tapLabel('概览');
    t.summary(1, 1, '10.00', '0.00', '10.00');
    _percentages(t, [0, 100, 0, 0]);
    await t.tapLabel('一日三餐');
    t.details(['零食'], '10.00');
    expect(find.text('零食'), findsOneWidget);
  });
}

// 列表惰性构建。边滚边收集真正出现在可视区域的备注，不能仅检查数据行数。
Future<void> _walk(
  WidgetTester t,
  List<Tx> expected, {
  bool more = false,
}) async {
  final ids = expected.map((r) => r.id).toSet();
  expect(t.listed.map((r) => r.id), unorderedEquals(ids));
  final seen = <String>{};
  final notes = find.byWidgetPredicate(
    (w) => w is Text && (w.data?.contains(' · 编号') ?? false),
  );
  for (var pass = 0; pass < 12; pass++) {
    for (final text in t.widgetList<Text>(notes.hitTestable())) {
      final id = text.data!.split(' · 编号').last;
      expect(_inRow(id, find.text(text.data!)), findsOneWidget);
      seen.add(id);
    }
    if (t.scroll.extentAfter == 0) break;
    await t.drag(find.byType(ListView), const Offset(0, -340));
    await t.pumpAndSettle();
  }
  expect(t.scroll.extentAfter, 0);
  expect(seen, ids);
  expect(find.text(_footer), more ? findsOneWidget : findsNothing);
  if (more) expect(find.text(_footer).hitTestable(), findsOneWidget);
}

void _recent() {
  testWidgets('今日一个日期标题，工资奖金和早餐买菜按绿橙分列', (t) async {
    await t.home([
      _tx('工资收入', 10000),
      _tx('奖金收入', 2000),
      _breakfast(),
      _tx('买菜', 1200),
    ]);
    await t.bottom();
    _daily(t, _today, income: '120.00', expense: '20.00');
  });

  testWidgets('昨日纯支出只显示橙色二十元，今日纯收入日期和流水同为绿色正数', (t) async {
    await t.home([
      _tx('早餐', 800, date: _when(-1)),
      _tx('买菜', 1200, date: _when(-1)),
      _tx('工资收入', 10000),
    ]);
    await t.bottom();
    _daily(t, _when(-1), expense: '20.00');
    _daily(t, _today, income: '100.00');
    final amount = _inside(_near('工资收入', Row), find.text('+¥100.00'));
    expect(amount.hitTestable(), findsOneWidget);
    expect(t.widget<Text>(amount).style!.color, green);
  });

  testWidgets('跨年同月同日分两组，仅去年显示年份且各有星期和日合计', (t) async {
    final thisYear = DateTime(_year, 1, 1),
        lastYear = DateTime(_year - 1, 1, 1);
    await t.home([
      _tx('早餐', 800, date: thisYear),
      _tx('早餐', 1200, id: '旧', date: lastYear),
    ]);
    await t.bottom();
    _daily(t, thisYear, expense: '8.00');
    _daily(t, lastYear, expense: '12.00');
    expect(find.text('$_year年${_heading(thisYear)}'), findsNothing);
  });

  testWidgets('中午后补记早饭仍按中午早上昨晚排列，日合计分开', (t) async {
    await t.home([_tx('晚餐', 5000, date: _when(-1, 20))]);
    await t.store.save(_tx('中餐', 500, date: _when(0, 12)));
    await t.store.save(_tx('早餐', 3000));
    await t.pumpAndSettle();
    await t.bottom();
    final middle = t.getCenter(find.text('早餐')).dy;
    expect(t.getCenter(find.text('中餐')).dy, lessThan(middle));
    expect(t.getCenter(find.text('晚餐')).dy, greaterThan(middle));
    _daily(t, _today, expense: '35.00');
    _daily(t, _when(-1), expense: '50.00');
  });

  testWidgets('相同时刻两笔不同编号早餐不合并，月卡和日合计十六元', (t) async {
    await t.home([_breakfast(), _tx('早餐', 800, id: 'second')]);
    t.summary(1, 2, '16.00', '0.00', '16.00');
    _daily(t, _today, expense: '16.00');
    for (final id in ['早餐', 'second']) {
      expect(_inRow(id, find.text('早餐')), findsOneWidget);
      expect(_inRow(id, find.text('¥8.00')), findsOneWidget);
    }
  });

  testWidgets('豆浆早餐行显示图标、时分、父类、备注及金额并进入相符详情', (t) async {
    await t.home([_tx('早餐', 800, date: _when(0, 8, 5), note: '豆浆')]);
    final row = _near('早餐', Row); // 不把同金额的日期合计当作流水金额。
    final icon = _inside(row, find.byType(CatIcon));
    expect(t.widget<CatIcon>(icon.hitTestable()).code, 'group0.0');
    for (final label in ['早餐', '08:05 · 一日三餐 · 豆浆', '¥8.00']) {
      expect(_inside(row, find.text(label)).hitTestable(), findsOneWidget);
    }
    await t.tapLabel('早餐');
    expect(find.text('账单详情'), findsOneWidget);
    expect(t.widget<DetailPage>(find.byType(DetailPage)).id, '早餐');
    expect(find.text('豆浆'), findsOneWidget);
    expect(find.text('一日三餐 / 早餐'), findsOneWidget);
  });

  testWidgets('第二笔左滑收起前一笔，点金额只关闭操作按钮不改账', (t) async {
    await t.home([_tx('买菜', 1200, date: _when(0, 10)), _breakfast()]);
    final original = t.store.book.toJson();
    for (final name in ['买菜', '早餐']) {
      await t.drag(find.text(name), const Offset(-160, 0));
      await t.pumpAndSettle();
      for (final action in ['编辑', '删除']) {
        expect(find.text(action), findsOneWidget);
        expect(_inRow(name, find.text(action)).hitTestable(), findsOneWidget);
      }
    }
    await t.tapLabel('¥8.00');
    for (final text in ['编辑', '删除', '账单详情']) {
      expect(find.text(text), findsNothing);
    }
    expect(t.store.book.toJson(), original);
    t.tab('概览');
  });

  testWidgets('长按删除再取消，原早餐与月支出和日合计均为八元', (t) async {
    await t.home([_breakfast()]);
    await t.longPress(find.text('早餐'));
    await t.pumpAndSettle();
    await t.tapLabel('删除');
    expect(find.text('删除这笔支出？'), findsOneWidget);
    await t.tapLabel('取消');
    expect(t.listed.single.toJson(), _breakfast().toJson());
    t.summary(1, 1, '8.00', '0.00', '8.00');
    _daily(t, _today, expense: '8.00');
  });

  for (final (name, counts) in [
    ('三天共十一笔全部可见且不显示更多', [4, 4, 3]),
    ('两天恰好十二笔全部可见且不显示更多', [7, 5]),
    ('同日十四笔按编号全部可见且不显示更多', [14]),
  ]) {
    testWidgets(name, (t) async {
      final rows = [
        for (final (i, count) in counts.indexed) ..._batch(count, offset: -i),
      ];
      await t.home(rows);
      await _walk(t, rows);
    });
  }

  testWidgets('第十二笔在昨日中段补足十四笔，月卡仍含前天共十五笔', (t) async {
    final shown = [
      ..._batch(10),
      ..._batch(3, offset: -1, cents: 200),
      _tx('工资收入', 2000, id: 'income', date: _when(-1, 8), note: '编号income'),
    ];
    await t.home([...shown, _tx('买菜', 300, date: _when(-2))]);
    await _walk(t, shown, more: true);
    _daily(t, _when(-1), income: '20.00', expense: '6.00');
    expect(find.text('买菜'), findsNothing);
    for (var i = 0; i < 8 && t.scroll.extentBefore > 0; i++) {
      await t.drag(find.byType(ListView), const Offset(0, 360));
      await t.pumpAndSettle();
    }
    expect(t.scroll.pixels, 0);
    t.summary(3, 15, '19.00', '20.00', '19.00');
  }, skip: _today.day < 3);

  testWidgets('第十二笔正好日末显示更多，删除一笔后补入昨天并隐藏更多', (t) async {
    final today = _batch(12), yesterday = _batch(1, offset: -1);
    await t.home([...today, ...yesterday]);
    await _walk(t, today, more: true);
    await t.longPress(_inRow('0-1', find.text('零食')));
    await t.pumpAndSettle();
    await t.steps(['删除', '确认删除']);
    expect(t.store.book.rows, hasLength(12));
    t.scroll.jumpTo(0);
    await t.pumpAndSettle();
    await _walk(t, [...today.skip(1), ...yesterday]);
    _daily(t, _when(-1), expense: '1.00');
  });

  testWidgets('查看全部明细含上月工资共十三笔，点箭头恢复概览底部', (t) async {
    final today = _batch(12);
    final rows = [...today, _tx('工资收入', 50000, date: _lastMonth)];
    await t.home(rows);
    await t.bottom();
    final before = t.getRect(find.text(_footer));
    final offset = t.scroll.pixels;
    expect(offset, greaterThan(0));
    await t.tapLabel(_footer);
    t.details(rows.map((r) => r.id).toList(), '12.00', income: '500.00');
    t.selected('全部');
    await t.checkBillPeriod('全部日期', 13);
    await showBillFilters(t);
    t.selected('全部分类');
    await t.bottom();
    expect(find.text('工资收入').hitTestable(), findsOneWidget);
    t.scroll.jumpTo(0);
    await t.pumpAndSettle();
    await t.click(find.byType(BackButton));
    t.tab('概览');
    expect(t.scroll.pixels, offset);
    expect(t.getRect(find.text(_footer).hitTestable()), before);
  });

  for (final (name, width) in [
    ('图例与末笔可达性320像素', 320.0),
    ('图例与末笔可达性379像素', 379.0),
    ('图例与末笔可达性380像素', 380.0),
    ('图例与末笔可达性390像素', 390.0),
  ]) {
    testWidgets(name, (t) async {
      final groups = ['买菜', '早餐', '房租', '地铁'];
      final rows = [
        for (final (index, category) in groups.indexed)
          for (var i = 0; i < 3; i++)
            _tx(
              category,
              (4 - index) * 100,
              id: '$index-$i',
              date: _when(0, 8, index * 3 + i),
            ),
        _tx('工资收入', 5000, date: _when(-1)),
      ];
      await t.home(rows, width: width, height: 720);
      final percentages = [40, 30, 20, 10];
      _percentages(t, percentages);
      final rects = <Rect>[];
      for (final (i, label) in _legend.indexed) {
        for (final text in [label, '${percentages[i]}%']) {
          final rect = t.getRect(find.text(text).hitTestable());
          expect(rect.width, greaterThan(0));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(width));
          expect(
            rects.any((other) => other.overlaps(rect)),
            isFalse,
            reason: text,
          );
          rects.add(rect);
        }
        await t.tapLabel(label);
        t.details(['$i-0', '$i-1', '$i-2'], '${(4 - i) * 3}.00');
        await t.back();
      }
      await t.bottom();
      final nav = t.getRect(_pill('概览')).top;
      final last = _inRow('0-0', find.text('买菜'));
      expect(last.hitTestable(), findsOneWidget);
      expect(
        t.getRect(find.byKey(const ValueKey('0-0'))).bottom,
        lessThan(nav),
      );
      expect(
        t
            .getRect(find.widgetWithText(TextButton, _footer).hitTestable())
            .bottom,
        lessThan(nav),
      );
      await t.tapLabel(_footer);
      expect(t.listed, hasLength(13));
    });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => Catalog.load(await rootBundle.loadString(_asset)));
  group('启动、升级与持久化', _storage);
  group('概览导航', _navigation);
  group('概览金额', _summaryCases);
  group('环图和图例', _legendCases);
  group('最近流水', _recent);
}
