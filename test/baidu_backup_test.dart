import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/application/backup_controller.dart';
import 'package:shunshou_ledger/application/baidu_backup.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/data/platform/baidu_auth.dart';
import 'package:shunshou_ledger/data/remote/baidu_api.dart';
import 'package:shunshou_ledger/data/remote/baidu_vault.dart';
import 'package:shunshou_ledger/data/remote/webdav.dart';
import 'package:shunshou_ledger/domain/webdav_account.dart';
import 'package:shunshou_ledger/domain/backup.dart';
import 'package:shunshou_ledger/domain/baidu.dart';
import 'package:shunshou_ledger/domain/ledger.dart';

class _DelayedVault extends BaiduVault {
  _DelayedVault(super.config);
  final started = Completer<void>();
  final pending = Completer<BaiduConnection?>();

  @override
  Future<BaiduConnection?> read(String bookId) {
    if (started.isCompleted) return super.read(bookId);
    started.complete();
    return pending.future;
  }
}

class _FailingVault extends BaiduVault {
  _FailingVault(super.config);
  bool fail = false;

  @override
  Future<void> save(String bookId, BaiduConnection? connection) async {
    if (fail) throw StateError('synthetic-private-value');
    await super.save(bookId, connection);
  }
}

class _Dav implements WebDavClient {
  final submitted = Completer<Uint8List>();
  final uploads = <Uint8List>[];
  Completer<void>? hold;
  @override
  Future<void> test(WebDavAccount account) async {}
  @override
  Future<void> upload(
    WebDavAccount account,
    String filename,
    Uint8List bytes,
  ) async {
    uploads.add(bytes);
    if (!submitted.isCompleted) {
      submitted.complete(bytes);
      await hold?.future;
    }
  }
}

class _Auth implements BaiduAuth {
  BaiduToken? grant;
  Completer<BaiduToken?>? delayed;
  @override
  Future<BaiduToken?> authorize(BaiduConfig config) async =>
      delayed == null ? grant : await delayed!.future;
  @override
  void cancel() {
    if (delayed != null && !delayed!.isCompleted) delayed!.complete(null);
  }
}

class _Api implements BaiduApi {
  _Api(this.owner);
  final _Calls owner;
  bool closed = false;
  @override
  Future<BaiduUser> user(String token) async {
    owner.tokens.add(token);
    if (owner.error != null) throw owner.error!;
    return BaiduUser(owner.uk, '合成用户');
  }

  @override
  Future<String> upload({
    required String token,
    required String appName,
    required String filename,
    required Uint8List bytes,
  }) async {
    if (closed) throw StateError('closed');
    owner.uploads.add((token, appName, filename, bytes));
    if (!owner.started.isCompleted) owner.started.complete();
    await owner.hold?.future;
    return '987654';
  }

  @override
  void close() {
    closed = true;
  }
}

class _Calls {
  final tokens = <String>[];
  final uploads = <(String, String, String, Uint8List)>[];
  final started = Completer<void>();
  Completer<void>? hold;
  String uk = '12345678';
  BaiduError? error;
  _Api? current;
  _Api open() => current = _Api(this);
}

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  final config = BaiduConfig.parse('publicTest', '合成备份', 'login.example.org')!;
  final now = DateTime(2026, 12, 27, 9, 15);
  late DateTime time;
  late Directory dir;
  late _Auth auth;
  late _Calls calls;
  late LedgerStore store;
  late BackupController controller;
  late BaiduBackups pan;
  late Book first, second;
  BaiduBackups create({BaiduVault? vault}) => BaiduBackups(
    config,
    auth: auth,
    api: calls.open,
    clock: () => time,
    vault: vault,
  );
  final account = WebDavAccount(
    url: 'https://example.invalid/dav',
    username: 'test',
    password: 'fixture-only',
  );
  Future<void> bind(Book b) async {
    await pan.load(b);
    await pan.bind(b, confirm: (_) async => true);
  }

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    time = now;
    dir = await Directory.systemTemp.createTemp('synthetic-pan-');
    store = LedgerStore.memory();
    await store.setBudget(20000);
    first = store.book;
    await store.create('合成账本二');
    second = store.book;
    auth = _Auth()
      ..grant = BaiduToken('test-token', now.add(const Duration(days: 2)));
    calls = _Calls();
    pan = create();
    controller = BackupController(dir, baidu: pan);
  });
  tearDown(() async {
    controller.dispose();
    store.dispose();
    await dir.delete(recursive: true);
  });

  test('未绑定不联网；核对时取消不落盘，绑定本身不能上传，手动只发最新完整账本', () async {
    await controller.onOpen(store.books, now);
    expect(calls.tokens, isEmpty);
    await pan.bind(
      second,
      confirm: (u) async {
        expect(u.uk, calls.uk);
        return false;
      },
    );
    expect(await BaiduVault(config).read(second.id), isNull);
    await bind(second);
    expect(pan.status(second).automatic, isFalse);
    await controller.onOpen(store.books, now);
    expect(calls.uploads, isEmpty);
    await store.setBudget(15000);
    await pan.uploadNow(store.book);
    final (token, app, name, bytes) = calls.uploads.single;
    expect(token, auth.grant!.value);
    expect(app, config.appName);
    expect(name, endsWith('.json'));
    expect(bytes, Backup.encode(store.book, csv: false));
    expect(bytes, isNot(Backup.encode(second, csv: false)));
    expect(pan.status(second).fileId, '987654');
    expect(
      (await BaiduVault(config).read(second.id))!.lastUpload,
      '2026-12-27 09:15',
    );
    expect(pan.status(first).user, isNull);
    await for (final item in dir.list(recursive: true)) {
      if (item is File) {
        expect(await item.readAsString(), isNot(contains(token)));
      }
    }
  });
  test('仅授权本账本，打开时使用当日快照；重启、短暂失焦和同日重复打开不重传', () async {
    await controller.onOpen(store.books, now);
    await bind(second);
    await pan.setAutomatic(second, true);
    expect(calls.uploads, isEmpty);
    await store.setBudget(50000);
    await controller.onOpen(store.books, now);
    expect(calls.uploads.single.$4, Backup.encode(second, csv: false));
    await controller.onOpen(store.books, now);
    controller.suspend();
    await controller.resumeInterrupted();
    final restored = BackupController(dir, baidu: create());
    addTearDown(restored.dispose);
    await restored.onOpen(store.books, now);
    expect(calls.uploads, hasLength(1));
    expect(restored.baidu!.status(second).fileId, '987654');
    time = now.add(const Duration(days: 1));
    await restored.onOpen(store.books, time);
    expect(calls.uploads, hasLength(2));
    expect(calls.uploads.last.$4, Backup.encode(store.book, csv: false));
    expect(calls.uploads.first.$3, isNot(calls.uploads.last.$3));
    await restored.baidu!.unbind(second);
    expect(await BaiduVault(config).read(second.id), isNull);
    expect(await (restored.status(second).files.first).exists(), isTrue);
  });
  test('打开时尚未开启、排队等待中才获得的授权只能下次生效', () async {
    await bind(first);
    await pan.setAutomatic(first, true);
    await bind(second);
    calls.hold = Completer<void>();
    final pending = controller.onOpen(store.books, now);
    await calls.started.future;
    await pan.setAutomatic(second, true);
    calls.hold!.complete();
    await pending;
    expect(calls.uploads, hasLength(1));
    await controller.onOpen(store.books, now);
    expect(calls.uploads, hasLength(2));
    expect(calls.uploads.first.$3, isNot(calls.uploads.last.$3));
  });
  test('旧授权读取挂起时，回到前台的新批次可完成本地及两个网盘的当日备份', () async {
    await bind(first);
    await pan.setAutomatic(first, true);
    final vault = _DelayedVault(config);
    final current = create(vault: vault);
    final dav = _Dav();
    final reopened = BackupController(dir, dav: dav, baidu: current);
    addTearDown(reopened.dispose);
    final old = reopened.onOpen([first], now);
    await vault.started.future;
    reopened.suspend();
    await reopened.connect(second, account);
    await reopened.setAutomatic(second, true);
    time = now.add(const Duration(days: 1));
    final resumed = Future.wait([
      reopened.onOpen(store.books, time),
      reopened.onOpen(store.books, time),
    ]);
    try {
      await resumed.timeout(const Duration(seconds: 2));
      expect(reopened.status(first).files, hasLength(2));
      expect(dav.uploads.single, Backup.encode(second, csv: false));
      expect(calls.uploads.single.$4, Backup.encode(first, csv: false));
    } finally {
      vault.pending.complete(null);
      await old;
      await resumed;
    }
    expect(current.status(first).user!.uk, calls.uk);
    expect(calls.uploads, hasLength(1));
  });
  test('失焦前读取的旧授权即使先返回也不能参与恢复后的自动上传', () async {
    final vault = _DelayedVault(config);
    final current = create(vault: vault);
    final reopened = BackupController(dir, baidu: current);
    addTearDown(reopened.dispose);
    final old = reopened.onOpen([first], now);
    await vault.started.future;
    reopened.suspend();
    vault.pending.complete(
      BaiduConnection(BaiduUser(calls.uk, '旧账号'), auth.grant!, automatic: true),
    );
    await old;
    await reopened.resumeInterrupted();
    expect(current.status(first).user, isNull);
    expect(calls.tokens, isEmpty);
  });
  test('不属于前台批次的百度授权读取被打断后可重试，不接收旧结果', () async {
    await bind(first);
    final vault = _DelayedVault(config);
    final current = create(vault: vault);
    addTearDown(current.dispose);
    final reading = current.load(first);
    await vault.started.future;
    current.suspend();
    vault.pending.complete(null);
    await reading;
    expect(current.status(first).loaded, isFalse);
    expect(current.status(first).error, contains('重新读取'));
    await current.load(first);
    expect(current.status(first).user!.uk, calls.uk);
    expect(current.status(first).error, isNull);
    expect(calls.uploads, isEmpty);
  });
  test('未成功读取本机授权前不能绑定并覆盖旧账号', () async {
    await bind(first);
    await pan.setAutomatic(first, true);
    final oldUk = calls.uk;
    final reading = _DelayedVault(config);
    final client = create(vault: reading);
    addTearDown(client.dispose);
    calls.uk = '987654321';
    final load = client.load(first);
    reading.pending.completeError(StateError('mock vault locked'));
    await load;
    expect(client.status(first).loaded, isFalse);
    await expectLater(
      client.bind(first, confirm: (_) async => true),
      throwsA(isA<BaiduError>()),
    );
    expect(calls.tokens, hasLength(1));
    await client.load(first);
    expect(client.status(first).user!.uk, oldUk);
    expect(client.status(first).automatic, isTrue);
  });
  testWidgets('安全存储读取超时可重试，迟到的凭据不生效', (t) async {
    final vault = _DelayedVault(config);
    final current = create(vault: vault);
    addTearDown(current.dispose);
    final reading = current.load(first);
    await t.pump(const Duration(seconds: 15));
    expect(current.status(first).error, contains('读取'));
    expect(current.status(first).loaded, isFalse);
    vault.pending.complete(
      BaiduConnection(BaiduUser(calls.uk, '旧账号'), auth.grant!),
    );
    await reading;
    await current.load(first);
    expect(current.status(first).loaded, isTrue);
    expect(current.status(first).user, isNull);
    expect(current.status(first).error, isNull);
  });
  test('两个网盘旧上传尚未结束时先生成新快照，结束后不漏掉新一天的上传', () async {
    await bind(first);
    await pan.setAutomatic(first, true);
    calls.hold = Completer<void>();
    final dav = _Dav()..hold = Completer<void>();
    final reopened = BackupController(dir, dav: dav, baidu: create());
    addTearDown(reopened.dispose);
    await reopened.connect(first, account);
    await reopened.setAutomatic(first, true);
    final old = reopened.onOpen([first], now);
    await calls.started.future;
    await dav.submitted.future;
    reopened.suspend();
    time = now.add(const Duration(days: 1));
    final local = Completer<void>();
    reopened.addListener(() {
      if (!local.isCompleted && reopened.status(first).files.length == 2) {
        local.complete();
      }
    });
    final resumed = reopened.onOpen([first], time);
    try {
      await local.future.timeout(const Duration(seconds: 2));
      await Future<void>.delayed(Duration.zero);
    } finally {
      dav.hold!.complete();
      calls.hold!.complete();
      await old;
      await resumed;
    }
    expect(dav.uploads, hasLength(2));
    expect(calls.uploads, hasLength(2));
    expect(reopened.status(first).lastUpload, startsWith(isoDay(time)));
    expect(reopened.baidu!.status(first).lastUpload, startsWith(isoDay(time)));
  });
  test('百度网络缓慢时另一本账本的 WebDAV 不等待，已存百度授权可直接核对', () async {
    await bind(first);
    await pan.setAutomatic(first, true);
    await bind(second);
    final dav = _Dav();
    final current = create();
    final reopened = BackupController(dir, dav: dav, baidu: current);
    addTearDown(reopened.dispose);
    await reopened.connect(
      second,
      WebDavAccount(
        url: 'https://example.invalid/dav',
        username: 'test',
        password: 'fixture-only',
      ),
    );
    await reopened.setAutomatic(second, true);
    calls.hold = Completer<void>();
    final work = reopened.onOpen(store.books, now);
    try {
      await calls.started.future;
      final sent = await dav.submitted.future.timeout(
        const Duration(seconds: 2),
      );
      expect(sent, Backup.encode(second, csv: false));
      expect(current.status(second).user!.uk, calls.uk);
    } finally {
      calls.hold!.complete();
      await work;
    }
  });
  test('凌晨先手动再记一笔，返回前台仍上传当天第一份自动快照', () async {
    await bind(second);
    await pan.setAutomatic(second, true);
    time = now.add(const Duration(days: 1));
    await pan.uploadNow(second);
    await store.setBudget(60000);
    await controller.onOpen(store.books, time);
    await controller.onOpen(store.books, time);
    expect(calls.uploads, hasLength(2));
    expect(calls.uploads.first.$4, Backup.encode(second, csv: false));
    expect(calls.uploads.last.$4, Backup.encode(store.book, csv: false));
    expect(calls.uploads.last.$3, isNot(calls.uploads.first.$3));
  });
  test('打开期间被替换的另一账本快照不会发送', () async {
    for (final b in store.books) {
      await bind(b);
      await pan.setAutomatic(b, true);
    }
    calls.hold = Completer<void>();
    final pending = controller.onOpen(store.books, now);
    await calls.started.future;
    await controller
        .status(second)
        .files
        .single
        .writeAsBytes(Backup.encode(first, csv: false));
    calls.hold!.complete();
    await pending;
    expect(calls.uploads, hasLength(1));
    expect(pan.status(second).error, isNotNull);
    await controller.onOpen(store.books, now);
    expect(calls.uploads.last.$4, Backup.encode(second, csv: false));
  });
  test('换号登录或解绑保存失败时仍保留原账号、自动上传许可和最后回执', () async {
    final vault = _FailingVault(config);
    final client = create(vault: vault);
    addTearDown(client.dispose);
    await client.load(first);
    await client.bind(first, confirm: (_) async => true);
    await client.setAutomatic(first, true);
    await client.uploadNow(first);
    final oldUk = calls.uk;
    calls.uk = '87654321';
    vault.fail = true;
    for (final op in [
      () => client.bind(first, confirm: (_) async => true),
      () => client.unbind(first),
    ]) {
      await expectLater(
        op(),
        throwsA(
          isA<BaiduError>().having((e) => e.message, '脱敏', contains('安全存储')),
        ),
      );
      final current = client.status(first);
      expect(current.busy, isFalse);
      expect(current.user!.uk, oldUk);
      expect(current.automatic, isTrue);
      expect(current.fileId, '987654');
      final restored = (await vault.read(first.id))!;
      expect(restored.user.uk, oldUk);
      expect(restored.automatic, isTrue);
      expect(restored.fileId, '987654');
    }
    expect(calls.uploads, hasLength(1));
  });

  test('授权期满不联网，重新绑定不继承开关或回执', () async {
    await bind(first);
    await pan.setAutomatic(first, true);
    final count = calls.tokens.length;
    time = auth.grant!.expiresAt;
    await controller.onOpen(store.books, time);
    expect(calls.tokens, hasLength(count));
    expect(pan.status(first).expired, isTrue);
    await expectLater(pan.uploadNow(first), throwsA(isA<BaiduError>()));
    expect(calls.uploads, isEmpty);
    auth.grant = BaiduToken(
      'new-test-token',
      time.add(const Duration(days: 1)),
    );
    calls.uk = '987654321';
    await bind(first);
    expect(pan.status(first).user!.uk, calls.uk);
    expect(pan.status(first).automatic, isFalse);
    expect(pan.status(first).fileId, isNull);
  });
  test('授权接口拒绝、账号错配均不能发出账本，服务端失效后停止重复尝试', () async {
    await bind(first);
    await pan.setAutomatic(first, true);
    calls.error = const BaiduError('令牌失效', expired: true);
    await controller.onOpen(store.books, time);
    expect(pan.status(first).expired, isTrue);
    final count = calls.tokens.length;
    await controller.onOpen(store.books, time);
    final restarted = BackupController(dir, baidu: create());
    addTearDown(restarted.dispose);
    await restarted.onOpen(store.books, time);
    expect(calls.tokens, hasLength(count));
    expect(restarted.baidu!.status(first).automatic, isFalse);
    calls.error = null;
    await bind(first);
    calls.uk = '56789';
    await expectLater(pan.uploadNow(first), throwsA(isA<BaiduError>()));
    expect(calls.uploads, isEmpty);
    expect(pan.status(first).lastUpload, isNull);
  });
  test('跳转系统授权时会离开前台，取消或返回旧页面后不得写入账号', () async {
    auth.delayed = Completer<BaiduToken?>();
    var current = true;
    await pan.load(second);
    final work = pan.bind(
      second,
      confirm: (_) async => true,
      stillWanted: () => current,
    );
    await Future<void>.delayed(Duration.zero);
    controller.suspend();
    current = false;
    auth.delayed!.complete(auth.grant);
    await work;
    expect(pan.status(second).user, isNull);
    expect(calls.tokens, isEmpty);
    auth.delayed = Completer<BaiduToken?>();
    final pending = bind(second);
    await Future<void>.delayed(Duration.zero);
    controller.suspend();
    auth.delayed!.complete(auth.grant);
    await pending;
    expect(pan.status(second).user!.uk, calls.uk);
    expect(calls.uploads, isEmpty);
  });
  for (final revoke in [true, false]) {
    test('上传中${revoke ? '解绑' : '退后台'}会断开请求，不让迟到的回执改动授权状态', () async {
      await bind(first);
      await pan.setAutomatic(first, true);
      calls.hold = Completer<void>();
      final work = controller.onOpen(store.books, time);
      await calls.started.future;
      if (revoke) {
        await pan.unbind(first);
      } else {
        controller.suspend();
      }
      expect(calls.current!.closed, isTrue);
      calls.hold!.complete();
      await work;
      expect(pan.status(first).lastUpload, isNull);
      final saved = await BaiduVault(config).read(first.id);
      if (revoke) {
        expect(saved, isNull);
      } else {
        expect(saved!.lastUpload, isNull);
      }
    });
  }
}
