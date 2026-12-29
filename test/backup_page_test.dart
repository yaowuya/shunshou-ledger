import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shunshou_ledger/domain/backup.dart';
import 'package:shunshou_ledger/application/backup_actions.dart';
import 'package:shunshou_ledger/application/backup_controller.dart';
import 'package:shunshou_ledger/presentation/settings/backup_page.dart';
import 'package:shunshou_ledger/data/remote/webdav.dart';
import 'package:shunshou_ledger/data/remote/webdav_vault.dart';
import 'package:shunshou_ledger/domain/webdav_account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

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
  }) async {
    FlutterSecureStorage.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.reset);
    final store = LedgerStore.memory();
    await store.setBudget(20000);
    final dav = _Endpoint();
    final dir = Directory.systemTemp.createTempSync('backup-screen-');
    final controller = BackupController(dir, dav: dav, vault: vault);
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

  testWidgets('小屏展开七份自动备份记录后仍可滚动查看 WebDAV 和系统分享', (t) async {
    final (store, controller, dav) = await display(t);
    final today = DateTime.now();
    await t.runAsync(() async {
      for (var i = 1; i <= 6; i++) {
        await controller.onOpen(
          store.books,
          DateTime(today.year, today.month, today.day - i),
        );
      }
    });
    t.view.physicalSize = const Size(320, 300);
    await t.pumpAndSettle();
    await tap(t, find.text('自动备份记录（7/7）'));
    await t.scrollUntilVisible(find.text('配置 WebDAV'), 180);
    expect(find.text('配置 WebDAV').hitTestable(), findsOneWidget);
    await t.scrollUntilVisible(find.text('分享文件'), 180);
    expect(find.text('分享文件').hitTestable(), findsOneWidget);
    expect(dav.sent, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('备份页只提供本地快照、WebDAV 和系统分享，不显示网盘占位卡', (t) async {
    final (_, _, dav) = await display(t);
    expect(find.text('本地自动备份'), findsOneWidget);
    expect(find.text('今日已备份'), findsOneWidget);
    expect(find.textContaining(RegExp('百度|夸克')), findsNothing);
    expect(find.textContaining('暂不支持账号绑定'), findsNothing);
    expect(find.text('配置 WebDAV'), findsOneWidget);
    expect(find.text('分享文件'), findsOneWidget);
    expect(find.text('选择网盘'), findsNothing);
    expect(find.byType(TextField), findsNothing);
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
    expect(find.text('每日自动备份 · WebDAV · 文件分享'), findsOneWidget);
    await t.pumpAndSettle();
    await t.tap(find.text('备份与网盘'));
    await t.pumpAndSettle();
    expect(find.text('本地自动备份'), findsOneWidget);
    expect(find.textContaining(RegExp('百度|夸克')), findsNothing);
    expect(find.text('WebDAV'), findsOneWidget);
    expect(find.text('立即上传'), findsOneWidget);
    expect(dav.sent, isEmpty);
    expect(dav.probes, 1);
    await t.pumpWidget(const SizedBox());
  });
}
