import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

import '../../domain/baidu.dart';

/// 百度简化模式：只在主动绑定期间接受一次匹配的 HTTPS 回调。
/// 使用系统浏览器；登录表单、密码、Cookie 都不进入应用。
class BaiduAuth {
  BaiduAuth({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static const _channel = MethodChannel('shunshou/baidu');
  static const _limit = Duration(minutes: 5);
  final DateTime Function() _clock;
  Completer<String?>? _cancelled;

  void cancel() {
    final waiting = _cancelled;
    if (waiting != null && !waiting.isCompleted) waiting.complete(null);
  }

  Future<BaiduToken?> authorize(BaiduConfig config) async {
    if (_cancelled != null) throw const BaiduError('已有绑定操作，请先结束本次授权');
    final random = Random.secure();
    final state = base64Url.encode(
      List.generate(24, (_) => random.nextInt(256)),
    );
    final link = Uri.https('openapi.baidu.com', '/oauth/2.0/authorize', {
      'client_id': config.appKey,
      'response_type': 'token',
      'redirect_uri': config.redirect.toString(),
      'scope': 'basic,netdisk',
      'state': state,
      'display': 'mobile',
    });
    final started = _clock().toUtc();
    final cancelled = _cancelled = Completer<String?>();
    try {
      final raw = await Future.any([
        _channel.invokeMethod<String>('authorize', link.toString()),
        cancelled.future,
      ]).timeout(_limit);
      if (raw == null || cancelled.isCompleted) return null;
      if (!_clock().toUtc().isBefore(started.add(_limit))) {
        throw const BaiduError('百度授权已超时，请重新绑定');
      }
      return _parse(raw, config.redirect, state, started);
    } on BaiduError {
      rethrow;
    } on TimeoutException {
      throw const BaiduError('百度授权已超时，请重新绑定');
    } on PlatformException catch (error) {
      if (error.code == 'requires_android_12') {
        throw const BaiduError('安全绑定百度网盘需要 Android 12 或更高版本');
      }
      if (error.code == 'requires_ios_17_4') {
        throw const BaiduError('安全绑定百度网盘需要 iOS 17.4 或更高版本');
      }
      throw const BaiduError('无法打开百度授权，请检查浏览器及应用链接设置');
    } catch (_) {
      throw const BaiduError('无法确认百度授权，请重新绑定');
    } finally {
      _cancelled = null;
      // 超时或用户退出时也要清理原生等待者。旧请求不能关闭新的授权。
      unawaited(_release(state));
    }
  }

  Future<void> _release(String state) async {
    try {
      await _channel.invokeMethod<void>('cancel', state);
    } on PlatformException {
      // 平台已经结束会话。
    } on MissingPluginException {
      // 非移动平台没有原生回调。
    }
  }

  BaiduToken? _parse(String raw, Uri redirect, String state, DateTime start) {
    const invalid = BaiduError('百度授权返回无效，请重新绑定');
    final prefix = '$redirect#';
    if (raw.length > 8192 || !raw.startsWith(prefix)) throw invalid;
    final fragment = raw.substring(prefix.length);
    if (fragment.contains('#') ||
        RegExp(r'%(?![a-fA-F0-9]{2})|[\x00-\x20]').hasMatch(fragment)) {
      throw invalid;
    }
    final fields = Uri(query: fragment).queryParametersAll;
    if (fields.values.any((v) => v.length != 1) ||
        fields['state']?.single != state) {
      throw invalid;
    }
    String? field(String key) => fields[key]?.single;
    if (field('error') == 'access_denied' &&
        !fields.containsKey('access_token')) {
      return null;
    }
    final token = field('access_token');
    final seconds = int.tryParse(field('expires_in') ?? '', radix: 10);
    final scopes = (field('scope') ?? '').split(RegExp(r'[,\s]+'));
    if (fields.containsKey('error') ||
        token == null ||
        seconds == null ||
        seconds <= 0 ||
        seconds > 366 * 86400 ||
        !scopes.contains('netdisk')) {
      throw invalid;
    }
    final result = BaiduToken(token, start.add(Duration(seconds: seconds)));
    if (!result.expiresAt.isAfter(_clock().toUtc())) throw invalid;
    return result;
  }
}
