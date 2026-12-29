import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shunshou_ledger/data/remote/baidu_vault.dart';
import 'package:shunshou_ledger/domain/backup.dart';
import 'package:shunshou_ledger/application/backup_actions.dart';
import 'package:shunshou_ledger/application/backup_controller.dart';
import 'package:shunshou_ledger/application/baidu_backup.dart';
import 'package:shunshou_ledger/data/platform/baidu_auth.dart';
import 'package:shunshou_ledger/data/remote/baidu_api.dart';
import 'package:shunshou_ledger/domain/baidu.dart';
import 'package:shunshou_ledger/presentation/settings/backup_page.dart';
import 'package:shunshou_ledger/presentation/settings/settings_page.dart';
import 'package:shunshou_ledger/data/remote/webdav.dart';
import 'package:shunshou_ledger/data/remote/webdav_vault.dart';
import 'package:shunshou_ledger/domain/webdav_account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

class _LockedVault extends BaiduVault {
  _LockedVault(super.config);
  bool locked = true;

  @override
  Future<BaiduConnection?> read(String bookId) {
    if (locked) throw StateError('synthetic-private-value');
    return super.read(bookId);
  }
}

class _BaiduLogin implements BaiduAuth {
  var pending = Completer<BaiduToken?>();
  @override
  Future<BaiduToken?> authorize(BaiduConfig config) => pending.future;
  @override
  void cancel() {
    if (!pending.isCompleted) pending.complete(null);
  }
}

class _Drive implements BaiduApi {
  final files = <Uint8List>[];
  Completer<void>? hold;
  bool closed = false;
  BaiduError? accountError;
  String uk = '123456789';
  Completer<void>? checking;
  @override
  Future<BaiduUser> user(String token) async {
    await checking?.future;
    if (accountError case final error?) throw error;
    return BaiduUser(uk, '模拟用户');
  }

  @override
  Future<String> upload({
    required String token,
    required String appName,
    required String filename,
    required Uint8List bytes,
  }) async {
    expect(token, 'granted-test');
    expect(appName, '合成测试');
    files.add(bytes);
    closed = false;
    await hold?.future;
    return '23456789';
  }

  @override
  void close() {
    closed = true;
  }
}

class _SlowVault extends WebDavVault {
  final writing = Completer<void>();
  final finish = Completer<void>();

  @override
  Future<void> save(String bookId, WebDavConnection? connection) async {
    writing.complete();
    await finish.future;
    await super.save(bookId, connection);
  }
}

class _Endpoint implements WebDavClient {
  final targets = <WebDavAccount>[];
  int probes = 0;
  Completer<void>? wait;
  final sent = <Uint8List>[];
  @override
  Future<void> test(WebDavAccount account) async {
    probes++;
    await wait?.future;
  }

  @override
  Future<void> upload(
    WebDavAccount account,
    String filename,
    Uint8List bytes,
  ) async {
    targets.add(account);
    sent.add(bytes);
  }
}

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  Future<void> tap(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder.last);
    await t.pumpAndSettle();
    await t.tap(finder.last);
    await t.pumpAndSettle();
  }

  Future<(LedgerStore, BackupController, _Endpoint)> display(
    WidgetTester t, {
    Future<void> Function(BackupSnapshot file)? preview,
    WebDavVault vault = const WebDavVault(),
    BaiduBackups? baidu,
  }) async {
    FlutterSecureStorage.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.reset);
    final store = LedgerStore.memory();
    await store.setBudget(20000);
    final dav = _Endpoint();
    final dir = Directory.systemTemp.createTempSync('backup-screen-');
    final controller = BackupController(
      dir,
      dav: dav,
      vault: vault,
      baidu: baidu,
    );
    addTearDown(() {
      controller.dispose();
      store.dispose();
      dir.deleteSync(recursive: true);
    });
    await t.runAsync(() => controller.onOpen(store.books, DateTime.now()));
    await t.pumpWidget(
      MaterialApp(
        home: BackupPage(
          controller: controller,
          store: store,
          preview: preview ?? (_) async {},
          saveCopy: (_) async {},
        ),
      ),
    );
    await t.pumpAndSettle();
    return (store, controller, dav);
  }

  testWidgets('连接表单打开期间已加载另一授权，必须提示重新核对', (t) async {
    final (store, controller, dav) = await display(t);
    await tap(t, find.text('配置 WebDAV'));
    final fields = find.byType(TextField);
    await t.enterText(fields.first, 'https://proposed.example/');
    await t.enterText(fields.at(1), 'tester');
    await t.enterText(fields.at(2), 'synthetic-secret');
    await controller.connect(
      store.book,
      WebDavAccount(
        url: 'https://loaded.example/',
        username: 'tester',
        password: 'different',
      ),
    );
    await tap(t, find.text('测试并保存'));
    expect(find.textContaining('连接已变化'), findsOneWidget);
    expect(
      controller.status(store.book).account!.directory.host,
      'loaded.example',
    );
    expect(dav.sent, isEmpty);
  });

  testWidgets('关闭仍在测试的配置面板不会保存或切换网盘账号', (t) async {
    final (store, controller, dav) = await display(t);
    dav.wait = Completer<void>();
    await tap(t, find.text('配置 WebDAV'));
    final fields = find.byType(TextField);
    await t.enterText(fields.first, 'https://cancel.example/dir/');
    await t.enterText(fields.at(1), 'tester');
    await t.enterText(fields.at(2), 'synthetic-secret');
    await tap(t, find.text('测试并保存'));
    expect(dav.probes, 1);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    dav.wait!.complete();
    await t.pumpAndSettle();
    expect(controller.status(store.book).account, isNull);
    expect(dav.sent, isEmpty);
  });

  for (final fails in [false, true]) {
    testWidgets('写入安全存储时不能误关配置面板，${fails ? '失败后允许取消' : '保存完成才关闭'}', (t) async {
      final vault = _SlowVault();
      final (store, controller, dav) = await display(t, vault: vault);
      await tap(t, find.text('配置 WebDAV'));
      final fields = find.byType(TextField);
      await t.enterText(fields.first, 'https://save.example/dav/');
      await t.enterText(fields.at(1), 'tester');
      await t.enterText(fields.at(2), 'synthetic-secret');
      await tap(t, find.text('测试并保存'));
      expect(vault.writing.isCompleted, isTrue);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(fields, findsNWidgets(3));
      expect(find.text('正在保存…'), findsOneWidget);
      await tap(t, find.byTooltip('关闭'));
      await t.tapAt(const Offset(10, 10));
      await t.pumpAndSettle();
      await t.drag(find.text('配置 WebDAV').last, const Offset(0, 500));
      await t.pumpAndSettle();
      expect(find.text('正在保存…'), findsOneWidget);
      expect(controller.status(store.book).account, isNull);
      if (fails) {
        vault.finish.completeError(StateError('storage unavailable'));
      } else {
        vault.finish.complete();
      }
      await t.pumpAndSettle();
      if (fails) {
        expect(find.textContaining('无法保存连接'), findsOneWidget);
        await tap(t, find.byTooltip('关闭'));
      }
      expect(fields, findsNothing);
      final expected = fails ? null : 'save.example';
      expect(controller.status(store.book).account?.directory.host, expected);
      expect(
        (await vault.read(store.book.id))?.account.directory.host,
        expected,
      );
      expect(dav.sent, isEmpty);
    });
  }

  testWidgets('确认上传期间连接被切换，不会把账本送到其他账号', (t) async {
    final (store, controller, dav) = await display(t);
    WebDavAccount account(String host) => WebDavAccount(
      url: 'https://$host.example/',
      username: 'tester',
      password: 'synthetic-secret',
    );
    await controller.connect(store.book, account('first'));
    await t.pumpAndSettle();
    await tap(t, find.text('立即上传'));
    await controller.connect(store.book, account('second'));
    await t.pumpAndSettle();
    await tap(t, find.text('确认上传'));
    await t.pump(const Duration(seconds: 2));
    expect(dav.sent, isEmpty);
    expect(
      controller.status(store.book).account!.directory.host,
      'second.example',
    );
  });

  testWidgets('窄屏查看今日快照、确认授权、测试、手动上传和断开连接', (t) async {
    BackupSnapshot? snapshot;
    final (store, controller, dav) = await display(
      t,
      preview: (f) async {
        snapshot = f;
      },
    );
    expect(find.text('今日已备份'), findsOneWidget);
    final history = find.text('自动备份记录（1/7）');
    await tap(t, history);
    await tap(t, find.textContaining('预览恢复'));
    final preview = (await t.runAsync(
      () => BackupActions(store, controller).preview(snapshot!),
    ))!;
    expect(preview.plan.replaced.budget, store.book.budget);
    expect(preview.name, snapshot!.name);
    await tap(t, history);
    await tap(t, find.text('配置 WebDAV'));
    final fields = find.byType(TextField);
    expect(t.widget<TextField>(fields.at(2)).obscureText, isTrue);
    await t.enterText(fields.first, 'http://example.invalid');
    await t.enterText(fields.at(1), 'tester');
    await t.enterText(fields.at(2), 'synthetic-secret');
    await tap(t, find.text('测试并保存'));
    expect(find.textContaining('请输入有效的 HTTPS'), findsOneWidget);
    expect(dav.probes, 0);
    await t.enterText(fields.first, 'https://example.invalid/folder');
    await tap(t, find.text('测试并保存'));
    expect(dav.probes, 1);
    expect(dav.sent, isEmpty);
    expect(controller.status(store.book).automatic, isFalse);
    await tap(t, find.byType(Switch));
    await tap(t, find.text('取消'));
    expect(controller.status(store.book).automatic, isFalse);
    await tap(t, find.byType(Switch));
    await tap(t, find.text('开启上传'));
    expect(controller.status(store.book).automatic, isTrue);
    expect(dav.sent, isEmpty);
    await tap(t, find.text('立即上传'));
    await tap(t, find.text('取消'));
    expect(dav.sent, isEmpty);
    await tap(t, find.text('立即上传'));
    await tap(t, find.text('确认上传'));
    expect(dav.sent.single, Backup.encode(store.book, csv: false));
    expect(dav.targets.single, same(controller.status(store.book).account));
    expect(
      dav.targets.single.directory.toString(),
      'https://example.invalid/folder/',
    );
    expect(dav.targets.single.username, 'tester');
    await t.pump(const Duration(seconds: 2));
    await tap(t, find.text('断开连接'));
    await tap(t, find.text('断开连接'));
    expect(controller.status(store.book).account, isNull);
    expect(find.text('配置 WebDAV'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  final config = BaiduConfig.parse('publicTest', '合成测试', 'login.example.org')!;
  testWidgets('百度官方登录后自动绑定当前账本，固定目录，备份与解绑单独确认', (t) async {
    final auth = _BaiduLogin();
    final api = _Drive();
    final pan = BaiduBackups(config, auth: auth, api: () => api);
    final (store, controller, dav) = await display(t, baidu: pan);
    expect(find.text('登录百度网盘'), findsOneWidget);
    expect(find.textContaining('夸克'), findsNothing);
    await tap(t, find.text('登录百度网盘'));
    expect(find.text('取消登录'), findsOneWidget);
    controller.suspend();
    auth.pending.complete(
      BaiduToken('granted-test', DateTime.now().add(const Duration(days: 30))),
    );
    await t.pumpAndSettle();
    expect(find.text('确认绑定'), findsNothing);
    expect(find.text('已绑定'), findsOneWidget);
    expect(find.text('模*** · 尾号 6789'), findsOneWidget);
    expect(find.textContaining('123456789'), findsNothing);
    expect(find.textContaining('模拟用户'), findsNothing);
    expect(find.text('备份目录'), findsOneWidget);
    expect(find.text('我的应用数据/合成测试'), findsOneWidget);
    expect(find.text('上次备份'), findsOneWidget);
    expect(find.text('尚未备份'), findsOneWidget);
    expect(find.text('每日自动备份'), findsOneWidget);
    expect(find.text('切换账号'), findsOneWidget);
    expect(pan.status(store.book).user!.uk, '123456789');
    expect(pan.status(store.book).automatic, isFalse);
    expect(api.files, isEmpty);
    await tap(t, find.text('立即备份'));
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.textContaining('我的应用数据/合成测试'),
      ),
      findsOneWidget,
    );
    await tap(t, find.text('取消'));
    expect(api.files, isEmpty);
    await store.setBudget(24500);
    await tap(t, find.text('立即备份'));
    await tap(t, find.text('确认备份'));
    expect(api.files.single, Backup.encode(store.book, csv: false));
    expect(dav.sent, isEmpty);
    expect(find.text(pan.status(store.book).lastUpload!), findsOneWidget);
    expect(find.textContaining('23456789'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await tap(t, find.byType(Switch));
    await tap(t, find.text('取消'));
    expect(pan.status(store.book).automatic, isFalse);
    await tap(t, find.byType(Switch));
    await tap(t, find.text('开启备份'));
    expect(pan.status(store.book).automatic, isTrue);
    expect(api.files, hasLength(1));
    await tap(t, find.text('解除绑定'));
    await tap(t, find.text('确认解绑'));
    expect(pan.status(store.book).user, isNull);
    expect(find.text('登录百度网盘'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('百度登录信息读取失败时不开放首次登录，重试保留原账号、许可和回执', (t) async {
    final vault = _LockedVault(config);
    final token = BaiduToken(
      'granted-test',
      DateTime.now().add(const Duration(days: 1)),
    );
    final auth = _BaiduLogin()..pending.complete(token);
    final api = _Drive()..uk = '987654321';
    final pan = BaiduBackups(config, auth: auth, api: () => api, vault: vault);
    final (store, _, _) = await display(t, baidu: pan);
    await vault.save(
      store.book.id,
      BaiduConnection(
        BaiduUser('123456789', '模拟账号'),
        token,
        automatic: true,
        lastUpload: '2026-12-28 09:00',
        fileId: '78901',
      ),
    );
    expect(find.textContaining('解锁设备'), findsOneWidget);
    expect(find.textContaining('synthetic-private'), findsNothing);
    expect(find.text('登录百度网盘'), findsNothing);
    await tap(t, find.text('重新读取'));
    expect(pan.status(store.book).loaded, isFalse);
    expect(find.text('登录百度网盘'), findsNothing);
    vault.locked = false;
    await tap(t, find.text('重新读取'));
    expect(find.text('模*** · 尾号 6789'), findsOneWidget);
    expect(find.text('78901'), findsOneWidget);
    expect(pan.status(store.book).automatic, isTrue);
    await tap(t, find.text('切换账号'));
    expect(find.text('确认切换'), findsOneWidget);
    await tap(t, find.text('取消'));
    expect((await vault.read(store.book.id))!.fileId, '78901');
    expect(api.files, isEmpty);
  });

  testWidgets('清除读不出的百度授权要确认，确认期间恢复的账号不能被清除', (t) async {
    final vault = _LockedVault(config);
    final pan = BaiduBackups(config, auth: _BaiduLogin(), vault: vault);
    final (store, _, _) = await display(t, baidu: pan);
    final book = store.book;
    await vault.save(
      book.id,
      BaiduConnection(
        BaiduUser('123456789', '模拟账号'),
        BaiduToken('granted-test', DateTime.now().add(const Duration(days: 1))),
      ),
    );
    await tap(t, find.text('清除本机授权'));
    await tap(t, find.text('取消'));
    expect(find.text('登录百度网盘'), findsNothing);
    await tap(t, find.text('清除本机授权'));
    vault.locked = false;
    await pan.load(book);
    await tap(t, find.text('确认清除'));
    expect((await vault.read(book.id))!.user.uk, '123456789');
    expect(find.text('已绑定'), findsOneWidget);
  });

  testWidgets('清除无法读取的百度授权后允许重新登录', (t) async {
    final vault = _LockedVault(config);
    final pan = BaiduBackups(config, auth: _BaiduLogin(), vault: vault);
    final (store, _, _) = await display(t, baidu: pan);
    await vault.save(
      store.book.id,
      BaiduConnection(
        BaiduUser('123456789', '模拟账号'),
        BaiduToken('granted-test', DateTime.now().add(const Duration(days: 1))),
      ),
    );
    await tap(t, find.text('清除本机授权'));
    await tap(t, find.text('确认清除'));
    vault.locked = false;
    expect(await vault.read(store.book.id), isNull);
    expect(find.text('登录百度网盘'), findsOneWidget);
  });

  for (final code in [-6, 31045]) {
    testWidgets('百度权限错误 $code 保留原绑定，允许原账号重新登录', (t) async {
      final until = DateTime.now().add(const Duration(days: 1));
      final auth = _BaiduLogin()
        ..pending.complete(BaiduToken('granted-test', until));
      final api = _Drive();
      var denied = false;
      final pan = BaiduBackups(
        config,
        auth: auth,
        api: () => denied
            ? BaiduApi(
                client: MockClient(
                  (_) async => http.Response('{"errno":$code}', 200),
                ),
              )
            : api,
      );
      final (store, _, _) = await display(t, baidu: pan);
      final book = store.book;
      final status = pan.status(book);
      await tap(t, find.text('登录百度网盘'));
      await pan.setAutomatic(book, true);
      await pan.uploadNow(book);
      denied = true;
      await expectLater(pan.uploadNow(book), throwsA(isA<BaiduError>()));
      await t.pumpAndSettle();
      expect(status.expired, isFalse);
      expect(find.text('重新登录'), findsOneWidget);
      auth.pending = Completer<BaiduToken?>();
      await tap(t, find.text('重新登录'));
      expect(find.textContaining('选择其他账号'), findsNothing);
      await tap(t, find.text('取消登录'));
      expect(status.automatic, isTrue);
      expect((await BaiduVault(config).read(book.id))!.fileId, '23456789');
      await tap(t, find.byType(Switch));
      expect(status.automatic, isFalse);
      expect(status.fileId, '23456789');
      expect(find.text('重新登录'), findsOneWidget);
      denied = false;
      auth.pending = Completer<BaiduToken?>()
        ..complete(BaiduToken('renewed-test', until));
      await tap(t, find.text('重新登录'));
      expect(
        (await BaiduVault(config).read(book.id))!.token.value,
        'renewed-test',
      );
      expect(status.automatic, isFalse);
      expect(status.fileId, isNull);
      expect(status.error, isNull);
      expect(find.text('立即备份'), findsOneWidget);
      expect(find.text('切换账号'), findsOneWidget);
      expect(api.files, hasLength(1));
    });
  }

  testWidgets('已登录时同号不丢设置，切换需确认，成功后不继承旧账号的许可和回执', (t) async {
    final auth = _BaiduLogin()
      ..pending.complete(
        BaiduToken('granted-test', DateTime.now().add(const Duration(days: 1))),
      );
    final api = _Drive();
    final pan = BaiduBackups(config, auth: auth, api: () => api);
    final (store, _, _) = await display(t, baidu: pan);
    final status = pan.status(store.book);
    await tap(t, find.text('登录百度网盘'));
    await pan.setAutomatic(store.book, true);
    await pan.uploadNow(store.book);
    await t.pumpAndSettle();

    await tap(t, find.text('切换账号'));
    expect(find.textContaining('仍是原账号'), findsOneWidget);
    expect(status.automatic, isTrue);
    expect(status.fileId, '23456789');
    await t.pump(const Duration(seconds: 2));

    api.uk = '987654321';
    await tap(t, find.text('切换账号'));
    expect(find.textContaining('4321'), findsWidgets);
    expect(find.textContaining(api.uk), findsNothing);
    await tap(t, find.text('取消'));
    expect(status.user!.uk, '123456789');
    expect(status.automatic, isTrue);
    expect(status.fileId, '23456789');
    await tap(t, find.text('切换账号'));
    await tap(t, find.text('确认切换'));
    expect(status.user!.uk, api.uk);
    expect(status.automatic, isFalse);
    expect(status.fileId, isNull);
    expect(find.text('尚未备份'), findsOneWidget);
    expect(api.files, hasLength(1));
    expect(t.takeException(), isNull);
  });

  for (final action in ['取消登录', '切换账本', '退后台']) {
    testWidgets('百度回调核对账号时$action，迟到的身份不能绑定或上传', (t) async {
      final auth = _BaiduLogin()
        ..pending.complete(
          BaiduToken(
            'granted-test',
            DateTime.now().add(const Duration(days: 1)),
          ),
        );
      final api = _Drive()..checking = Completer<void>();
      final pan = BaiduBackups(config, auth: auth, api: () => api);
      final (store, controller, _) = await display(t, baidu: pan);
      final original = store.book;
      await tap(t, find.text('登录百度网盘'));
      expect(find.textContaining('正在核对百度账号'), findsOneWidget);
      if (action == '取消登录') {
        await tap(t, find.text(action));
      } else if (action == '切换账本') {
        await store.create('另一本');
      } else {
        controller.suspend();
      }
      api.checking!.complete();
      await t.pumpAndSettle();
      expect(pan.status(original).user, isNull);
      expect(pan.status(store.book).user, isNull);
      expect(api.files, isEmpty);
      expect(find.text('已绑定'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('官方登录返回后账号核验失败，保留登录入口且不上传', (t) async {
    final auth = _BaiduLogin()
      ..pending.complete(
        BaiduToken('granted-test', DateTime.now().add(const Duration(days: 1))),
      );
    final api = _Drive()..accountError = const BaiduError('无法确认百度网盘账号');
    final pan = BaiduBackups(config, auth: auth, api: () => api);
    final (store, _, _) = await display(t, baidu: pan);
    await tap(t, find.text('登录百度网盘'));
    expect(find.text('无法确认百度网盘账号'), findsOneWidget);
    expect(find.text('已绑定'), findsNothing);
    expect(find.text('登录百度网盘'), findsOneWidget);
    expect(pan.status(store.book).user, isNull);
    expect(api.files, isEmpty);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('用户离开浏览器后可取消等待，不会无故绑定或上传', (t) async {
    final auth = _BaiduLogin();
    final api = _Drive();
    final pan = BaiduBackups(config, auth: auth, api: () => api);
    final (store, _, _) = await display(t, baidu: pan);
    await tap(t, find.text('登录百度网盘'));
    await tap(t, find.text('取消登录'));
    expect(auth.pending.isCompleted, isTrue);
    expect(pan.status(store.book).user, isNull);
    expect(find.text('登录百度网盘'), findsOneWidget);
    expect(api.files, isEmpty);
  });

  testWidgets('手动传输等待中可取消，迟到的成功回执不显示为已上传', (t) async {
    final auth = _BaiduLogin();
    final api = _Drive()..hold = Completer<void>();
    final pan = BaiduBackups(config, auth: auth, api: () => api);
    final (store, _, _) = await display(t, baidu: pan);
    auth.pending.complete(
      BaiduToken('granted-test', DateTime.now().add(const Duration(days: 30))),
    );
    await tap(t, find.text('登录百度网盘'));
    expect(find.text('确认绑定'), findsNothing);
    await tap(t, find.text('立即备份'));
    await tap(t, find.text('确认备份'));
    expect(api.closed, isFalse);
    await tap(t, find.text('取消上传'));
    expect(api.closed, isTrue);
    api.hold!.complete();
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 2));
    expect(pan.status(store.book).fileId, isNull);
    expect(find.textContaining('23456789'), findsNothing);
  });

  for (final leave in [false, true]) {
    testWidgets('小屏展开七份记录滚离百度面板不取消上传，${leave ? '离开页面' : '滚回后点取消'}才中止', (
      t,
    ) async {
      final auth = _BaiduLogin();
      final api = _Drive()..hold = Completer<void>();
      final pan = BaiduBackups(config, auth: auth, api: () => api);
      final (store, controller, _) = await display(t, baidu: pan);
      final today = DateTime.now();
      await t.runAsync(() async {
        for (var i = 1; i <= 6; i++) {
          await controller.onOpen(
            store.books,
            DateTime(today.year, today.month, today.day - i),
          );
        }
      });
      auth.pending.complete(
        BaiduToken('granted-test', today.add(const Duration(days: 1))),
      );
      await pan.bind(store.book, confirm: (_) async => true);
      t.view.physicalSize = const Size(320, 300);
      await t.pumpAndSettle();
      await tap(t, find.text('自动备份记录（7/7）'));
      await t.scrollUntilVisible(find.text('立即备份'), 180);
      await tap(t, find.text('立即备份'));
      await tap(t, find.text('确认备份'));
      expect(api.files, hasLength(1));
      expect(api.closed, isFalse);
      final position = t
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      final offset = position.pixels;
      position.jumpTo(0);
      await t.pumpAndSettle();
      expect(find.text('备份与网盘').hitTestable(), findsOneWidget);
      expect(api.closed, isFalse);
      if (leave) {
        await t.pumpWidget(const SizedBox());
      } else {
        position.jumpTo(offset);
        await t.pumpAndSettle();
        await tap(t, find.text('取消上传'));
      }
      expect(api.closed, isTrue);
      api.hold!.complete();
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 2));
      expect(pan.status(store.book).fileId, isNull);
    });
  }

  testWidgets('百度授权自然到期后设置首页提示重新登录，详情只提示一次', (t) async {
    var now = DateTime(2026, 12, 27);
    final expiry = now.add(const Duration(days: 1));
    final auth = _BaiduLogin()
      ..pending.complete(BaiduToken('granted-test', expiry));
    final api = _Drive();
    final pan = BaiduBackups(
      config,
      auth: auth,
      api: () => api,
      clock: () => now,
    );
    final (store, controller, _) = await display(t, baidu: pan);
    await pan.bind(store.book, confirm: (_) async => true);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(store: store, backups: controller, onHome: () {}),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('备份与网盘'),
      190,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('每日自动备份 · 百度网盘 · WebDAV'), findsOneWidget);
    now = expiry;
    await t.runAsync(() => controller.onOpen(store.books, now));
    await t.pumpAndSettle();
    expect(find.textContaining('重新登录'), findsOneWidget);
    expect(find.text('每日自动备份 · 百度网盘 · WebDAV'), findsNothing);
    await tap(t, find.text('备份与网盘'));
    expect(find.text('授权已失效，请重新登录。'), findsOneWidget);
    expect(find.text('重新登录'), findsOneWidget);
    expect(api.files, isEmpty);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('上传核对时旧授权失效，仅呈现一次错误和重新登录入口', (t) async {
    final auth = _BaiduLogin()
      ..pending.complete(
        BaiduToken('granted-test', DateTime.now().add(const Duration(days: 1))),
      );
    final api = _Drive();
    final pan = BaiduBackups(config, auth: auth, api: () => api);
    final (store, _, _) = await display(t, baidu: pan);
    await pan.bind(store.book, confirm: (_) async => true);
    api.accountError = const BaiduError('百度网盘授权已失效，请重新授权', expired: true);
    await expectLater(pan.uploadNow(store.book), throwsA(isA<BaiduError>()));
    await t.pumpAndSettle();
    expect(find.textContaining('授权已失效'), findsOneWidget);
    expect(find.text('重新登录'), findsOneWidget);
    expect(api.files, isEmpty);
  });

  testWidgets('未配置百度时保留提示、WebDAV 和文件分享，不展示其他网盘占位卡', (t) async {
    final (_, _, dav) = await display(t);
    expect(find.text('百度网盘'), findsOneWidget);
    expect(find.textContaining('当前版本未启用百度网盘登录'), findsOneWidget);
    expect(find.text('登录百度网盘'), findsNothing);
    expect(find.text('绑定百度网盘'), findsNothing);
    expect(find.text('已绑定'), findsNothing);
    expect(find.text('立即备份'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('夸克'), findsNothing);
    expect(find.textContaining('暂不支持账号绑定'), findsNothing);
    expect(find.text('配置 WebDAV'), findsOneWidget);
    expect(find.text('分享文件'), findsOneWidget);
    expect(find.text('选择网盘'), findsNothing);
    expect(dav.sent, isEmpty);
    expect(dav.probes, 0);
  });

  testWidgets('网盘分享先确认，只交给系统当前完整快照，不把面板打开误报为上传成功', (t) async {
    final (store, controller, dav) = await display(t);
    final bridge = t.binding.defaultBinaryMessenger;
    const channel = MethodChannel('shunshou/backup');
    final requests = <MethodCall>[];
    bridge.setMockMethodCallHandler(channel, (call) async {
      requests.add(call);
      return true;
    });
    addTearDown(() => bridge.setMockMethodCallHandler(channel, null));
    await tap(t, find.text('分享文件'));
    await tap(t, find.text('取消'));
    expect(requests, isEmpty);
    await store.setBudget(34500);
    await tap(t, find.text('分享文件'));
    await tap(t, find.text('继续分享'));
    for (var i = 0; i < 80 && requests.isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(requests.single.method, 'shareBackup');
    final file = File(requests.single.arguments['path'] as String);
    expect(file.readAsBytesSync(), Backup.encode(store.book, csv: false));
    expect(file.path, isNot(controller.status(store.book).files.single.path));
    expect(find.textContaining('请在网盘中确认保存结果'), findsOneWidget);
    expect(find.textContaining('上传成功'), findsNothing);
    expect(dav.sent, isEmpty);
  });

  testWidgets('从设置进入备份与网盘，不会在打开页面时上传任何文件', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 760);
    addTearDown(t.view.reset);
    final dir = (await t.runAsync(
      () => Directory.systemTemp.createTemp('backup-ui-'),
    ))!;
    addTearDown(() => dir.delete(recursive: true));
    final store = (await t.runAsync(() => LedgerStore.open(dir)))!;
    FlutterSecureStorage.setMockInitialValues({});
    final dav = _Endpoint();
    final controller = BackupController(dir, dav: dav);
    addTearDown(controller.dispose);
    await controller.connect(
      store.book,
      WebDavAccount(
        url: 'https://private.example/dav',
        username: 'tester',
        password: 'test-only',
      ),
    );
    await t.pumpWidget(LedgerApp(store: store, backups: controller));
    await t.pumpAndSettle();
    await t.tap(find.text('设置').last);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('备份与网盘'),
      190,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('备份与网盘'), findsOneWidget);
    await t.pumpAndSettle();
    await t.tap(find.text('备份与网盘'));
    await t.pumpAndSettle();
    expect(find.text('本地自动备份'), findsOneWidget);
    expect(find.textContaining('百度网盘'), findsWidgets);
    expect(find.textContaining('夸克'), findsNothing);
    expect(find.text('WebDAV'), findsOneWidget);
    expect(find.text('立即上传'), findsOneWidget);
    expect(dav.sent, isEmpty);
    expect(dav.probes, 1);
    await t.pumpWidget(const SizedBox());
  });
}
