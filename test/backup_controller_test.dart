import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/backup.dart';
import 'package:shunshou_ledger/data/local/backup_files.dart';
import 'package:shunshou_ledger/application/backup_controller.dart';
import 'package:shunshou_ledger/data/local/daily_backup.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/data/remote/webdav.dart';
import 'package:shunshou_ledger/data/remote/webdav_vault.dart';
import 'package:shunshou_ledger/domain/webdav_account.dart';

class _Dav implements WebDavClient {
  final uploads = <Uint8List>[];
  final targets = <WebDavAccount>[];
  final names = <String>[];
  Completer<void>? firstUpload;
  final started = Completer<void>();
  bool fail = false;
  int tests = 0;

  @override
  Future<void> test(WebDavAccount account) async {
    tests++;
    if (fail) throw const WebDavException('连接失败');
  }

  @override
  Future<void> upload(
    WebDavAccount account,
    String filename,
    Uint8List bytes,
  ) async {
    if (fail) throw const WebDavException('上传失败');
    uploads.add(bytes);
    targets.add(account);
    names.add(filename);
    if (!started.isCompleted) {
      started.complete();
      await firstUpload?.future;
    }
  }
}

class _ReceiptVault extends WebDavVault {
  int receipts = 0;

  @override
  Future<void> save(String bookId, WebDavConnection? connection) async {
    if (connection?.lastUpload != null && ++receipts == 1) {
      throw StateError('storage unavailable');
    }
    await super.save(bookId, connection);
  }
}

class _DelayedVault extends WebDavVault {
  final started = Completer<void>();
  final pending = Completer<WebDavConnection?>();

  @override
  Future<WebDavConnection?> read(String bookId) {
    if (started.isCompleted) return super.read(bookId);
    started.complete();
    return pending.future;
  }
}

class _HoldDaily implements DailyBackup {
  final started = Completer<void>();
  final resume = Completer<File>();
  final calls = <String>[];
  @override
  Future<File> ensure(Book book, DateTime day, {bool Function()? isActive}) {
    calls.add(book.id);
    if (!started.isCompleted) started.complete();
    return resume.future;
  }

  @override
  Future<List<File>> history(Book book) async => const [];
}

class _Spy extends BackupController {
  _Spy(super.directory);
  int opens = 0;
  @override
  Future<void> onOpen(List<Book> books, DateTime now) async {
    opens++;
  }
}

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  late Directory dir;
  late LedgerStore store;
  late _Dav dav;
  late BackupController controller;
  final now = DateTime(2026, 11, 8);
  final account = WebDavAccount(
    url: 'https://example.invalid/dir/',
    username: 'synthetic',
    password: 'test-only-password',
  );
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('daily-backup-');
    store = await LedgerStore.open(dir);
    await store.setBudget(50100);
    await store.create('合成账本二');
    dav = _Dav();
    controller = BackupController(dir, dav: dav);
  });
  tearDown(() async {
    controller.dispose();
    store.dispose();
    await dir.delete(recursive: true);
  });

  testWidgets('冷启动检查被短暂失焦中断后只在恢复前台时继续', (t) async {
    final daily = _HoldDaily();
    final spy = BackupController(dir, daily: daily, dav: dav);
    final temp = LedgerStore.memory();
    final first = temp.book;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpWidget(LedgerApp(store: temp, backups: spy));
    await t.pumpAndSettle();
    expect(daily.calls, [first.id]);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await temp.create('打开后才新建');
    daily.resume.complete(File('${dir.path}/not-for-upload.json'));
    await t.pump();
    expect(daily.calls, [first.id]);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(daily.calls, [first.id, first.id]);
    expect(dav.uploads, isEmpty);
    await t.pumpWidget(const SizedBox());
    spy.dispose();
    temp.dispose();
  });

  testWidgets('只在前台打开或从后台返回时检查，记账、跨午夜与后台等待都不触发', (t) async {
    final memory = LedgerStore.memory();
    final spy = _Spy(dir);
    Future<void> phase(AppLifecycleState state) async {
      t.binding.handleAppLifecycleStateChanged(state);
      await t.pump();
    }

    await phase(AppLifecycleState.paused);
    await t.pumpWidget(LedgerApp(store: memory, backups: spy));
    expect(spy.opens, 0);
    await phase(AppLifecycleState.resumed);
    expect(spy.opens, 1);
    await memory.create('另一账本');
    await memory.setBudget(35000);
    await memory.save(
      Tx(
        id: 'entry',
        categoryId: 'group0.0',
        income: false,
        cents: 555,
        date: DateTime.now(),
      ),
    );
    await t.pump(const Duration(days: 1));
    expect(spy.opens, 1);
    await phase(AppLifecycleState.inactive);
    await phase(AppLifecycleState.resumed);
    expect(spy.opens, 1, reason: '短暂失焦不算重新打开');
    await phase(AppLifecycleState.paused);
    await t.pump(const Duration(days: 2));
    expect(spy.opens, 1);
    await phase(AppLifecycleState.resumed);
    expect(spy.opens, 2);
    await t.pumpWidget(const SizedBox());
    spy.dispose();
    memory.dispose();
  });

  test('本次开启时未授权的账本，不能因为另一本上传期间开启开关就被一起上传', () async {
    final first = store.books.first, next = store.books.last;
    final secondAccount = WebDavAccount(
      url: 'https://second.example/dav/',
      username: 'second',
      password: 'second-test-only',
    );
    await controller.connect(first, account);
    await controller.connect(next, secondAccount);
    await controller.setAutomatic(first, true);
    dav.firstUpload = Completer<void>();
    final pending = controller.onOpen(store.books, now);
    await dav.started.future;
    await controller.setAutomatic(next, true);
    dav.firstUpload!.complete();
    await pending;
    expect(dav.targets, [account]);
    expect(dav.uploads.single, Backup.encode(first, csv: false));
    await controller.onOpen(store.books, now);
    expect(dav.targets, [account, secondAccount]);
    expect(dav.uploads, hasLength(2));
    expect(dav.uploads.last, Backup.encode(next, csv: false));
  });

  test('短暂失焦恢复仍然使用原日期和原授权，不重做已完成的账本', () async {
    final first = store.books.first, next = store.books.last;
    await controller.connect(first, account);
    await controller.connect(next, account);
    await controller.setAutomatic(next, true);
    dav.firstUpload = Completer<void>();
    final pending = controller.onOpen(store.books, now);
    await dav.started.future;
    await controller.setAutomatic(first, true);
    controller.suspend();
    dav.firstUpload!.complete();
    await pending;
    await controller.resumeInterrupted();
    expect(dav.uploads, hasLength(1));
    expect(controller.status(first).lastUpload, isNull);
    expect(
      controller.status(first).files.single.uri.pathSegments.last,
      '自动备份_${isoDay(now)}.json',
    );
    await controller.onOpen(store.books, now);
    expect(dav.uploads, hasLength(2));
  });

  test('排队时本地快照被替换，不把其他账本内容发往已授权目录', () async {
    final first = store.books.first, next = store.books.last;
    for (final book in store.books) {
      await controller.connect(book, account);
      await controller.setAutomatic(book, true);
    }
    dav.firstUpload = Completer<void>();
    final pending = controller.onOpen(store.books, now);
    await dav.started.future;
    final swapped = controller.status(next).files.single;
    await swapped.writeAsBytes(Backup.encode(first, csv: false), flush: true);
    dav.firstUpload!.complete();
    await pending;
    expect(dav.uploads, hasLength(1));
    expect(controller.status(next).lastUpload, isNull);
    expect(controller.status(next).remoteError, isNotNull);
    await controller.onOpen(store.books, now);
    expect(dav.uploads.last, Backup.encode(next, csv: false));
  });

  test('当日快照写入失败仍显示以前的文件，允许查看配置及断开云端', () async {
    final book = store.book;
    await controller.onOpen([book], now);
    await controller.connect(book, account);
    await controller.setAutomatic(book, true);
    final saved = controller.status(book).files.single;
    final next = DateTime(2026, 11, 9);
    await Directory('${saved.parent.path}/自动备份_${isoDay(next)}.json').create();
    final reopened = BackupController(dir, dav: dav);
    addTearDown(reopened.dispose);
    await reopened.onOpen([book], next);
    expect(reopened.status(book).localError, isNotNull);
    expect(reopened.status(book).files.single.path, saved.path);
    expect(reopened.status(book).automatic, isTrue);
    expect(dav.uploads, isEmpty);
    await reopened.disconnect(book);
    expect(reopened.status(book).account, isNull);
  });

  test('每本独立自动备份，未授权不访问网盘，重复打开只存一份', () async {
    await Future.wait([
      controller.onOpen(store.books, now),
      controller.onOpen(store.books, now),
    ]);
    for (final book in store.books) {
      final files = controller.status(book).files;
      expect(files, hasLength(1));
      expect(await files.single.readAsBytes(), Backup.encode(book, csv: false));
      expect(await BackupFiles.history(dir, book), isEmpty);
    }
    expect(dav.uploads, isEmpty);
    expect(dav.tests, 0);
  });

  test('开启自动上传不立即传，开应用后仅上传授权的账本，失败重试且重启去重', () async {
    final selected = store.books.first;
    await controller.connect(selected, account);
    expect(dav.tests, 1);
    await controller.onOpen(store.books, now);
    expect(dav.uploads, isEmpty);
    await controller.setAutomatic(selected, true);
    expect(dav.uploads, isEmpty);
    dav.fail = true;
    await controller.onOpen(store.books, now);
    expect(controller.status(selected).remoteError, isNotNull);
    expect(controller.status(selected).files, hasLength(1));
    dav.fail = false;
    await controller.onOpen(store.books, now);
    expect(controller.status(selected).remoteError, isNull);
    expect(dav.uploads.single, Backup.encode(selected, csv: false));
    expect(dav.names.single, endsWith('.json'));
    final restarted = BackupController(dir, dav: dav);
    addTearDown(restarted.dispose);
    await restarted.onOpen(store.books, now);
    expect(dav.uploads, hasLength(1));
    await restarted.onOpen(store.books, DateTime(2026, 11, 9));
    expect(dav.uploads, hasLength(2));
    expect(dav.names.toSet(), hasLength(2));
    expect(dav.targets.last.directory, account.directory);
    expect(dav.targets.last.username, account.username);
    expect(dav.targets.last.password, account.password);
    await restarted.disconnect(selected);
    await restarted.onOpen(store.books, DateTime(2026, 11, 10));
    expect(dav.uploads, hasLength(2));
    expect(restarted.status(selected).account, isNull);
    await for (final item in dir.list(recursive: true)) {
      if (item is File) {
        final text = await item.readAsString();
        expect(text, isNot(contains(account.password)));
        expect(text, isNot(contains(account.directory.host)));
      }
    }
  });

  test('WebDAV 已收件但本机首次保存回执失败，下次打开只补记回执', () async {
    final vault = _ReceiptVault();
    final backups = BackupController(dir, dav: dav, vault: vault);
    addTearDown(backups.dispose);
    final book = store.book;
    await backups.connect(book, account);
    await backups.setAutomatic(book, true);
    await backups.onOpen([book], now);
    expect(dav.targets, [account]);
    expect(backups.status(book).remoteError, contains('已上传'));
    expect((await vault.read(book.id))!.lastUpload, isNull);
    await backups.onOpen([book], now);
    expect(vault.receipts, 2);
    expect(backups.status(book).remoteError, isNull);
    expect((await vault.read(book.id))!.lastUpload, startsWith(isoDay(now)));
    final reopened = BackupController(dir, dav: dav);
    addTearDown(reopened.dispose);
    await reopened.onOpen([book], now);
    expect(dav.targets, [account]);
  });

  test('手动传的是此刻完整数据而非当天旧快照，验证失败不保存新配置', () async {
    final selected = store.book;
    await controller.onOpen(store.books, now);
    await controller.connect(selected, account);
    dav.fail = true;
    await expectLater(
      controller.connect(
        selected,
        WebDavAccount(
          url: 'https://other.invalid',
          username: 'test',
          password: 'placeholder',
        ),
      ),
      throwsA(isA<WebDavException>()),
    );
    expect(controller.status(selected).account!.directory, account.directory);
    dav.fail = false;
    await store.setBudget(78900);
    await controller.uploadNow(store.book);
    expect(dav.targets.single, same(account));
    expect(dav.uploads.single, Backup.encode(store.book, csv: false));
    expect(
      jsonDecode(utf8.decode(dav.uploads.single))['book']['budget'],
      78900,
    );
    expect(
      await controller.status(selected).files.single.readAsBytes(),
      Backup.encode(selected, csv: false),
    );
  });

  test('刚开始检查就切到后台，不写入当日快照、不轮换，返回前台后再备份', () async {
    final book = store.book;
    final inspected = Completer<void>();
    controller.addListener(() {
      if (!inspected.isCompleted && controller.status(book).checking) {
        inspected.complete();
      }
    });
    final task = controller.onOpen([book], now);
    await inspected.future;
    controller.suspend();
    await task;
    expect(await DailyBackup(dir).history(book), isEmpty);
    expect(controller.status(book).localError, isNull);
    await controller.onOpen([book], now);
    expect(await DailyBackup(dir).history(book), hasLength(1));
  });

  test('旧上传尚未结束时先生成新快照，结束后不漏掉新一天的 WebDAV 上传', () async {
    final book = store.books.first;
    dav.firstUpload = Completer<void>();
    await controller.connect(book, account);
    await controller.setAutomatic(book, true);
    final old = controller.onOpen([book], now);
    await dav.started.future;
    controller.suspend();
    final nextDay = now.add(const Duration(days: 1));
    await store.select(book.id);
    await store.setBudget(62300);
    final updated = store.book;
    final local = Completer<void>();
    controller.addListener(() {
      if (!local.isCompleted && controller.status(book).files.length == 2) {
        local.complete();
      }
    });
    final resumed = controller.onOpen([updated], nextDay);
    try {
      await local.future.timeout(const Duration(seconds: 2));
      expect(dav.uploads, hasLength(1));
    } finally {
      dav.firstUpload!.complete();
      await old;
      await resumed;
    }
    expect(dav.uploads, hasLength(2));
    expect(dav.uploads.first, Backup.encode(book, csv: false));
    expect(dav.uploads.last, Backup.encode(updated, csv: false));
    expect(controller.status(book).lastUpload, startsWith(isoDay(nextDay)));
  });

  test('失焦前挂起的 WebDAV 凭据读取不会阻塞新批次，也不应用过期结果', () async {
    final book = store.books.first;
    final vault = _DelayedVault();
    final reopened = BackupController(dir, dav: dav, vault: vault);
    addTearDown(reopened.dispose);
    final old = reopened.onOpen([book], now);
    await vault.started.future;
    reopened.suspend();
    vault.pending.complete(WebDavConnection(account, automatic: true));
    await old;
    expect(reopened.status(book).account, isNull);
    await reopened.resumeInterrupted();
    expect(reopened.status(book).account, isNull);
    expect(dav.uploads, isEmpty);
  });

  test('退到后台后，尚未完成的检查不再触发云端请求或下一本', () async {
    final delayed = _HoldDaily();
    final checks = BackupController(dir, dav: dav, daily: delayed);
    addTearDown(checks.dispose);
    final first = store.books.first;
    final file = await DailyBackup(dir).ensure(first, now);
    await checks.connect(first, account);
    await checks.setAutomatic(first, true);
    final work = checks.onOpen(store.books, now);
    await delayed.started.future;
    checks.suspend();
    delayed.resume.complete(file);
    await work;
    expect(delayed.calls, [first.id]);
    expect(dav.uploads, isEmpty);
  });
}
