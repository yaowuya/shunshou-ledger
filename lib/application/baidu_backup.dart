import 'dart:io' show File;

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../data/local/daily_backup.dart';
import '../data/platform/baidu_auth.dart';
import '../data/remote/baidu_api.dart';
import '../data/remote/baidu_vault.dart';
import '../domain/baidu.dart';
import '../domain/ledger.dart';
import 'backup_payload.dart';

/// 页面只看到脱敏账号、有效期和回执，不暴露访问令牌。
class BaiduStatus {
  BaiduStatus._(this._clock);
  final DateTime Function() _clock;
  BaiduConnection? _connection;
  BaiduApi? _request;
  bool _loaded = false,
      _changing = false,
      _authorizing = false,
      _invalid = false;
  bool _pendingReceipt = false;
  int _revision = 0, _readSession = 0;
  BaiduError? _error;

  int get revision => _revision;

  /// 仅返回可显示给用户的文案，不暴露平台异常或授权数据。
  String? get error => expired && !_invalid ? '授权已失效，请重新登录。' : _error?.message;

  /// 权限异常也需要重新登录，但不代表现有连接已过期或应被删除。
  bool get needsLogin => expired || _error?.reauthorize == true;

  /// 官方回跳后仍需向百度核验身份；此时可以取消，但尚未绑定。
  bool get checkingUser => _authorizing && _request != null;
  BaiduUser? get user => _connection?.user;
  String? get lastUpload => _connection?.lastUpload;
  String? get fileId => _connection?.fileId;
  DateTime? get expiresAt => _connection?.token.expiresAt.toLocal();
  bool get expired => _invalid || (expiresAt?.isAfter(_clock()) == false);
  bool get automatic => !expired && _connection?.automatic == true;
  bool get authorizing => _authorizing;
  bool get saving => _changing;
  bool get loaded => _loaded;
  bool get uploading => _request != null && !_authorizing;
  bool get busy => _changing || _authorizing || _request != null;
}

/// 复用前台批次，不负责创建本地快照或调度后台任务。
class BaiduBackups extends ChangeNotifier {
  BaiduBackups(
    this.config, {
    BaiduAuth? auth,
    BaiduVault? vault,
    BaiduApi Function()? api,
    DateTime Function()? clock,
  }) : _auth = auth ?? BaiduAuth(),
       _vault = vault ?? BaiduVault(config),
       _api = api ?? BaiduApi.new,
       _clock = clock ?? DateTime.now;

  static BaiduBackups? fromBuild() {
    final config = BaiduConfig.current;
    return config == null ? null : BaiduBackups(config);
  }

  final BaiduConfig config;
  final BaiduAuth _auth;
  final BaiduVault _vault;
  final BaiduApi Function() _api;
  final DateTime Function() _clock;
  final _states = <String, BaiduStatus>{};
  bool _disposed = false;
  int _session = 0;
  BaiduStatus? _binding;

  BaiduStatus status(Book book) =>
      _states.putIfAbsent(book.id, () => BaiduStatus._(_clock));

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // 打开系统浏览器本来就会离开应用。仅保留这个等待中的授权，不保留传输。
  void suspend() {
    _session++;
    for (final state in _states.values) {
      state._request?.close();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _auth.cancel();
    suspend();
    super.dispose();
  }

  /// 只读取授权，绝不在打开设置或切换账本时启动上传。
  Future<void> load(Book book) async {
    final state = status(book);
    if (_disposed || state._loaded || state.busy) return;
    final revision = state.revision;
    final session = _session;
    state._readSession = session;
    BaiduConnection? saved;
    BaiduError? error;
    try {
      // 面板在 initState 触发读取。安全存储同步抛错时也要等当前构建结束后通知。
      saved = await Future.sync(() => _vault.read(book.id))
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      error = e is BaiduError ? e : const BaiduError('无法读取本账本的百度授权，请解锁设备后重试');
    }
    if (_disposed ||
        state.busy ||
        state._loaded ||
        state.revision != revision ||
        state._readSession != session) {
      return;
    }
    if (session != _session) {
      // 独立的面板读取不一定有前台批次接手；丢弃旧凭据，但留下重试入口。
      state._error ??= const BaiduError('百度授权读取已中断，请重新读取');
    } else if (error != null) {
      state._error = error;
    } else {
      state._connection = saved;
      state._loaded = true;
      state._error = null;
    }
    _notify();
  }

  void cancelUpload(Book book) {
    final state = status(book);
    if (!state.uploading || state.saving) return;
    state._revision++;
    state._request?.close();
  }

  void cancelBinding(Book book) {
    final state = status(book);
    if (_binding != state || state._changing) return;
    state._revision++;
    _auth.cancel();
    state._request?.close();
  }

  /// 核验官方授权对应的账号后，按 [confirm] 的决定保存本账本的绑定。
  /// 需先成功 [load]。在开始安全存储写入前，取消或离开发起页面仍可放弃。
  /// 写入开始后只等待落盘结果，不启动上传。
  Future<void> bind(
    Book book, {
    required Future<bool> Function(BaiduUser) confirm,
    bool Function()? stillWanted,
  }) async {
    final state = status(book);
    if (_disposed || state.busy || _binding != null) {
      throw const BaiduError('正在处理百度授权，请稍后再试');
    }
    if (!state.loaded) {
      throw const BaiduError('请先读取当前账本的百度授权');
    }
    _binding = state;
    final revision = ++state._revision;
    state._authorizing = true;
    _notify();
    bool current() =>
        !_disposed &&
        state.revision == revision &&
        (stillWanted?.call() ?? true);
    try {
      final grant = await _auth.authorize(config);
      if (grant == null || !current()) return;
      final session = _session;
      final api = state._request = _api();
      _notify();
      final BaiduUser user;
      try {
        user = await api.user(grant.value);
      } finally {
        api.close();
        state._request = null;
      }
      if (!current() ||
          session != _session ||
          !await confirm(user) ||
          !current()) {
        return;
      }
      if (session != _session || !grant.expiresAt.isAfter(_clock())) {
        throw const BaiduError('授权已中断，请重新登录');
      }
      await _change(book, BaiduConnection(user, grant));
    } finally {
      _binding = null;
      state._authorizing = false;
      _notify();
    }
  }

  Future<void> _change(
    Book book,
    BaiduConnection? next, {
    bool keepAuthorizationError = false,
  }) async {
    final state = status(book);
    if (_disposed || state._changing) throw const BaiduError('正在保存百度设置，请稍后');
    state._changing = true;
    state._revision++;
    state._request?.close();
    _notify();
    try {
      await _vault.save(book.id, next);
      state._connection = next;
      state._pendingReceipt = false;
      state._invalid = false;
      state._loaded = true;
      // 改自动备份开关没有刷新凭据，不能清除原账号的重新登录入口。
      if (!keepAuthorizationError || state._error?.reauthorize != true) {
        state._error = null;
      }
    } catch (_) {
      throw const BaiduError('百度设置未保存，请检查设备安全存储');
    } finally {
      state._revision++;
      state._changing = false;
      _notify();
    }
  }

  Future<void> unbind(Book book) {
    cancelBinding(book);
    return _change(book, null);
  }

  /// 改动当前绑定的每日备份许可，不上传文件，也不重置权限错误。
  Future<void> setAutomatic(Book book, bool enabled) {
    final state = status(book);
    final connection = state._connection;
    if (connection == null ||
        state.expired ||
        state.authorizing ||
        (enabled && state.busy)) {
      throw const BaiduError('请先绑定有效的百度网盘账号');
    }
    return _change(
      book,
      connection.withAutomatic(enabled),
      keepAuthorizationError: true,
    );
  }

  /// 授权版本必须与打开瞬间一致。授权、上传或安全存储的失败不影响本地或 WebDAV。
  Future<void> check(Book book, File? file, DateTime now, int revision) async {
    final state = status(book);
    final session = _session;
    bool current() =>
        !_disposed &&
        session == _session &&
        state.revision == revision &&
        !state.busy;
    if (!current()) return;
    try {
      final connection = state._connection;
      if (!state._loaded || !current() || connection == null) return;
      if (state._pendingReceipt) {
        await _saveReceipt(book, state, connection);
      }
      if (!current() ||
          file == null ||
          !state.automatic ||
          connection.dailyDate == isoDay(now)) {
        return;
      }
      await _upload(book, now, file);
    } catch (error) {
      if (current()) {
        state._error = error is BaiduError
            ? error
            : const BaiduError('百度备份未完成，请检查安全存储或本地快照');
        _notify();
      }
    }
  }

  Future<void> uploadNow(Book book) => _upload(book, _clock(), null);

  Future<void> _upload(Book book, DateTime now, File? daily) async {
    final state = status(book);
    final connection = state._connection;
    if (_disposed || state.busy || connection == null || state.expired) {
      throw const BaiduError('百度授权不可用，请重新登录');
    }
    final revision = state.revision;
    final session = _session;
    bool active() =>
        !_disposed && session == _session && revision == state.revision;
    void guard() {
      if (!active()) throw const BaiduError('百度备份已中断');
      if (state.expired) throw const BaiduError('百度授权已过期，请重新登录', expired: true);
    }

    final api = state._request = _api();
    _notify();
    try {
      final bytes = daily == null
          ? await fullBackup(book)
          : await DailyBackup.readForUpload(daily, book.id);
      guard();
      final token = connection.token.value;
      final user = await api.user(token);
      guard();
      if (user.uk != connection.user.uk) {
        throw const BaiduError('百度账号已变化，请重新登录', expired: true);
      }
      final name = daily == null
          ? 'Shunshou_${isoDay(now)}_${uid()}.json'
          : _vault.dailyName(book.id, isoDay(now));
      final id = await api.upload(
        token: token,
        appName: config.appName,
        filename: name,
        bytes: bytes,
      );
      if (!active()) throw const BaiduError('百度备份已中断，请核对网盘文件');
      final received = _clock();
      final saved = BaiduConnection(
        connection.user,
        connection.token,
        automatic: connection.automatic,
        lastUpload: '${isoDay(received)} ${clock(received)}',
        fileId: id,
        dailyDate: daily == null ? connection.dailyDate : isoDay(now),
      );
      state._connection = saved;
      state._pendingReceipt = true;
      await _saveReceipt(book, state, saved);
    } on BaiduError catch (e) {
      if (active()) {
        if (e.expired) {
          // 平台已拒绝这份凭据，重启也不能凭原自动授权再发请求。
          state._invalid = true;
          state._pendingReceipt = false;
          state._changing = true;
          try {
            await _vault.save(book.id, null);
          } catch (_) {
            const error = BaiduError('授权已失效，本机凭据未能移除，请解锁后解绑');
            state._error = error;
            throw error;
          } finally {
            state._changing = false;
          }
        }
        state._error = e;
      }
      rethrow;
    } catch (_) {
      throw const BaiduError('无法核对或上传百度备份，请重新打开应用');
    } finally {
      api.close();
      state._request = null;
      _notify();
    }
  }

  Future<void> _saveReceipt(
    Book book,
    BaiduStatus state,
    BaiduConnection saved,
  ) async {
    state._changing = true;
    try {
      await _vault.save(book.id, saved);
      state._pendingReceipt = false;
      state._error = null;
    } catch (_) {
      throw const BaiduError('已上传到百度网盘，但本机未能保存回执');
    } finally {
      state._changing = false;
      _notify();
    }
  }
}
