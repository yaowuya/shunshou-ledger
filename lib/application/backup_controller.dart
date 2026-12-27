import 'dart:io' show Directory, File;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../data/local/daily_backup.dart';
import '../data/remote/webdav.dart';
import '../data/remote/webdav_vault.dart';
import '../domain/ledger.dart';
import '../domain/webdav_account.dart';
import 'backup_payload.dart';
import 'baidu_backup.dart';

/// 设置页和前台检查共享的单账本状态，不参与账本的持久化、导入或导出。
class BackupStatus {
  List<File> files = const [];
  String? localError, remoteError;
  bool checking = false, uploading = false;
  bool _loaded = false, _changing = false, _pendingStamp = false;
  int _authorization = 0;
  WebDavConnection? _connection;
  WebDavTransfer? _automaticTransfer;
  // 跨前台会话只等同一账本、同一网盘上轮传输和回执收尾。
  Future<void>? _davCheck, _baiduCheck;

  bool get busy => checking || uploading || _changing;
  WebDavAccount? get account => _connection?.account;
  bool get automatic => _connection?.automatic ?? false;
  String? get lastUpload => _connection?.lastUpload;

  // 首次读取授权前还没有账号。读取后若自动上传失败，也要向用户显示原因。
  bool _acceptsError(WebDavAccount? original) =>
      !_changing && (original == account || !_loaded || automatic);

  void _apply(WebDavConnection? connection) {
    _connection = connection;
    _loaded = true;
    _pendingStamp = false;
    remoteError = null;
  }
}

// 一次打开只考虑打开瞬间的账本和各自的授权。短暂失焦后沿用原日期。
class _Opening {
  _Opening(this.now, this.permissions);
  final DateTime now;
  final Map<Book, ({int dav, int? baidu})> permissions;
  final local = <Book, File?>{};
  final davDone = <Book>{}, baiduDone = <Book>{};
}

/// 按前台会话串行检查本地备份，并按各账本独立的授权协调上传。
class BackupController extends ChangeNotifier {
  BackupController(
    this.directory, {
    this._dav,
    DailyBackup? daily,
    this._vault = const WebDavVault(),
    this.baidu,
  }) : _daily = daily ?? DailyBackup(directory) {
    baidu?.addListener(_notify);
  }

  final BaiduBackups? baidu;
  final WebDavVault _vault;

  final Directory directory;
  final DailyBackup _daily;
  final WebDavClient? _dav;
  final _states = <String, BackupStatus>{};

  /// 相同账本的不同快照共用一份授权和备份状态。
  BackupStatus status(Book book) =>
      _states.putIfAbsent(book.id, BackupStatus.new);

  int _session = 0;
  bool _disposed = false;
  Future<void> _checks = Future.value();

  /// 离开前台后旧会话失效，等待中的操作据此放弃后续步骤。
  int get session => _session;

  bool _active(int session) => session == _session && !_disposed;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// 使排队的检查失效，并中断各账本正在进行的自动上传。
  void suspend() {
    _session++;
    // 新一轮先做本地快照，不等待旧会话的授权读取或网盘回执。
    _checks = Future.value();
    baidu?.suspend();
    for (final state in _states.values) {
      state.checking = false;
      state._automaticTransfer?.cancel();
    }
  }

  @override
  void dispose() {
    suspend();
    _disposed = true;
    baidu?.dispose();
    super.dispose();
  }

  _Opening? _unfinished;

  /// 唯一的自动入口，打开或返回前台时按设备当天日期检查。
  Future<void> onOpen(List<Book> books, DateTime now) => _schedule(
    _Opening(now, {
      for (final book in books)
        book: (
          dav: status(book)._authorization,
          baidu: baidu?.status(book).revision,
        ),
    }),
  );

  /// 暂时失焦不算重新打开，仅继续被中断的原有检查。
  Future<void> resumeInterrupted() async {
    final opening = _unfinished;
    if (opening != null) await _schedule(opening);
  }

  Future<void> _schedule(_Opening opening) {
    final session = _session;
    _unfinished = opening;
    return _checks = _checks.then((_) async {
      await _check(opening, session);
      if (_active(session) && opening == _unfinished) _unfinished = null;
    });
  }

  Future<void> _check(_Opening opening, int session) async {
    // 先完成所有本地检查，避免一个网盘请求阻塞其他账本的快照。
    for (final book in opening.permissions.keys) {
      if (!_active(session)) return;
      if (opening.local.containsKey(book)) continue;
      final snapshot = await _checkLocal(book, opening.now, session);
      if (_active(session)) opening.local[book] = snapshot;
    }
    if (!_active(session)) return;
    // 两个网盘各自串行。百度等待回执不能阻塞其他账本的 WebDAV，反之亦然。
    await Future.wait([
      _checkDavBatch(opening, session),
      if (baidu case final pan?) _checkBaiduBatch(pan, opening, session),
    ]);
  }

  Future<void> _checkDavBatch(_Opening opening, int session) async {
    for (final entry in opening.permissions.entries) {
      if (!_active(session)) return;
      final book = entry.key;
      if (opening.davDone.contains(book)) continue;
      final state = status(book);
      if (state.busy) await state._davCheck;
      if (!_active(session)) return;
      if (state._authorization != entry.value.dav) continue;
      state._davCheck = _checkRemote(
        book,
        opening.local[book],
        opening.now,
        session,
      );
      await state._davCheck;
      if (_active(session)) opening.davDone.add(book);
    }
  }

  Future<void> _checkBaiduBatch(
    BaiduBackups pan,
    _Opening opening,
    int session,
  ) async {
    for (final book in opening.permissions.keys) {
      if (!_active(session)) return;
      await pan.load(book);
    }
    for (final entry in opening.permissions.entries) {
      if (!_active(session)) return;
      final book = entry.key;
      if (opening.baiduDone.contains(book)) continue;
      final state = status(book);
      await state._baiduCheck;
      if (!_active(session)) return;
      state._baiduCheck = pan.check(
        book,
        opening.local[book],
        opening.now,
        entry.value.baidu!,
      );
      await state._baiduCheck;
      if (_active(session)) opening.baiduDone.add(book);
    }
  }

  Future<File?> _checkLocal(Book book, DateTime now, int session) async {
    final state = status(book);
    state.checking = true;
    _notify();
    File? snapshot;
    try {
      snapshot = await _daily.ensure(
        book,
        now,
        isActive: () => _active(session),
      );
      if (_active(session)) state.localError = null;
    } catch (_) {
      if (_active(session)) state.localError = '本地自动备份失败，请检查存储空间后重新打开应用';
    }
    if (!_active(session)) return null;
    try {
      final files = await _daily.history(book);
      if (_active(session)) state.files = files;
    } catch (_) {
      if (_active(session)) state.localError ??= '无法读取自动备份记录';
    } finally {
      if (_active(session)) {
        state.checking = false;
        _notify();
      }
    }
    return snapshot;
  }

  Future<void> _checkRemote(
    Book book,
    File? snapshot,
    DateTime now,
    int session,
  ) async {
    final state = status(book);
    if (state.busy) return;
    final authorization = state.account;
    try {
      if (!state._loaded) {
        final saved = await _vault.read(book.id);
        // 读取期间用户可能已切换账号或断开连接，不能恢复旧授权。
        if (state._loaded || state.busy || !_active(session)) return;
        state._apply(saved);
        _notify();
      }
      final config = state._connection;
      if (config == null || state.busy || !_active(session)) return;
      if (state._pendingStamp) await _save(book, config);
      if (snapshot != null) {
        await _uploadDaily(book, config, snapshot, now, session);
      }
    } catch (error) {
      if (_active(session) && state._acceptsError(authorization)) {
        state.remoteError = error is WebDavException
            ? error.message
            : 'WebDAV 不可用，请检查连接和设备安全存储';
        _notify();
      }
    }
  }

  Future<void> _uploadDaily(
    Book book,
    WebDavConnection config,
    File snapshot,
    DateTime now,
    int session,
  ) async {
    final state = status(book);
    bool authorized() =>
        _active(session) && state._connection == config && !state.busy;

    if (!authorized() ||
        !config.automatic ||
        config.lastUpload?.startsWith(isoDay(now)) == true) {
      return;
    }
    final Uint8List bytes;
    try {
      bytes = await DailyBackup.readForUpload(snapshot, book.id);
    } on FormatException {
      throw const WebDavException('自动快照校验失败，未上传，请重新打开应用');
    }
    if (!authorized()) return;
    final transfer = WebDavTransfer();
    state._automaticTransfer = transfer;
    try {
      await _upload(book, config, bytes, now, _dav ?? transfer.client);
    } finally {
      state._automaticTransfer = null;
    }
  }

  Future<void> _save(Book book, WebDavConnection? connection) async {
    final state = status(book);
    if (state._changing) throw const WebDavException('正在保存连接，请稍后再试');
    state._changing = true;
    try {
      if (state.account != connection?.account ||
          connection?.automatic != true) {
        state._automaticTransfer?.cancel();
      }
      await _vault.save(book.id, connection);
      if (state.account != connection?.account ||
          state.automatic != (connection?.automatic ?? false)) {
        state._authorization++;
      }
      state._apply(connection);
    } finally {
      state._changing = false;
      _notify();
    }
  }

  /// 目录测试通过且用户仍要保存时才更新连接，新账号须重新授权自动上传。
  Future<void> connect(
    Book book,
    WebDavAccount account, {
    Future<bool> Function()? beforeSave,
  }) async {
    final session = _session;
    await (_dav ?? const WebDavClient()).test(account);
    if (_disposed || (beforeSave != null && !await beforeSave())) return;
    if (!_active(session)) throw const WebDavException('连接测试已中断，请重试');
    await _save(book, WebDavConnection(account));
  }

  /// 取消该账本的自动传输并清除本机授权，保留远端文件。
  Future<void> disconnect(Book book) => _save(book, null);

  /// 只保存授权开关，开启后等下次前台检查才自动上传。
  Future<void> setAutomatic(Book book, bool enabled) {
    final config = _connected(book);
    return _save(
      book,
      WebDavConnection(
        config.account,
        automatic: enabled,
        lastUpload: config.lastUpload,
      ),
    );
  }

  WebDavConnection _connected(Book book) {
    final config = status(book)._connection;
    if (config == null) throw const WebDavException('请先配置 WebDAV');
    return config;
  }

  /// 手动上传使用点击时的完整账本，独立于当日自动快照。
  Future<void> uploadNow(Book book) async {
    final session = _session;
    final config = _connected(book);
    final bytes = await fullBackup(book);
    if (session != _session) throw const WebDavException('已取消上传，请在前台重试');
    await _upload(
      book,
      config,
      bytes,
      DateTime.now(),
      _dav ?? const WebDavClient(),
    );
  }

  Future<void> _upload(
    Book book,
    WebDavConnection config,
    Uint8List bytes,
    DateTime now,
    WebDavClient client,
  ) async {
    final state = status(book);
    if (state._changing || state.uploading || state._connection != config) {
      throw const WebDavException('备份状态已变化，请重试');
    }
    state.uploading = true;
    _notify();
    try {
      final filename = 'Shunshou_${isoDay(now)}_${uid()}.json';
      await client.upload(config.account, filename, bytes);
      if (!state._changing && state._connection == config) {
        await _recordUpload(book, config, now);
      }
    } finally {
      state.uploading = false;
      _notify();
    }
  }

  Future<void> _recordUpload(
    Book book,
    WebDavConnection config,
    DateTime now,
  ) async {
    final state = status(book);
    final uploaded = WebDavConnection(
      config.account,
      automatic: config.automatic,
      lastUpload: '${isoDay(now)} ${clock(now)}',
    );
    // 已有远端回执。安全存储暂时不可用时，下次先重存回执，不再上传同一份。
    state._connection = uploaded;
    state._pendingStamp = true;
    try {
      await _save(book, uploaded);
    } catch (_) {
      throw const WebDavException('已上传，但设备未能保存上传时间');
    }
  }
}
