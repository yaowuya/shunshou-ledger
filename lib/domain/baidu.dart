import 'dart:convert';

import 'package:characters/characters.dart';

/// 只承载本地文案，不能把包含令牌的 URL、异常原文或服务端响应带入界面。
class BaiduError implements Exception {
  const BaiduError(
    this.message, {
    this.expired = false,
    this.reauthorize = false,
  });
  final String message;
  final bool expired;

  /// 权限不足时允许重新登录，但不能将尚未确认失效的凭据删除。
  final bool reauthorize;
}

/// 软件应用的公开信息。纯客户端使用简化授权，不需要也不接受开发者密钥。
class BaiduConfig {
  const BaiduConfig._(this.appKey, this.appName, this.redirect);
  final String appKey, appName;
  final Uri redirect;

  /// 网盘客户端显示的应用专属目录，末级名称须与上传时的 /apps/{appName} 一致。
  String get backupDirectory => '我的应用数据/$appName';

  static final current = parse(
    const String.fromEnvironment('BAIDU_APP_KEY'),
    const String.fromEnvironment('BAIDU_APP_NAME'),
    const String.fromEnvironment('BAIDU_REDIRECT_HOST'),
  );

  /// 校验三项公开参数，域名仅接受小写 DNS 标签，不含协议、端口或路径。
  static BaiduConfig? parse(String key, String name, String host) {
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(key) ||
        !validAppName(name) ||
        host.length > 253 ||
        !RegExp(
          r'^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{0,61}[a-z0-9]$',
        ).hasMatch(host)) {
      return null;
    }
    return BaiduConfig._(key, name, Uri.https(host, '/oauth/baidu'));
  }

  static bool validAppName(String name) =>
      name.isNotEmpty &&
      name == name.trim() &&
      !name.endsWith('.') &&
      !name.startsWith('.') &&
      utf8.encode(name).length <= 255 &&
      !RegExp(r'[\p{Cc}\p{Cf}<>|:"*?/\\%#]', unicode: true).hasMatch(name);
}

/// 仅用于当前授权期间，不允许以字符串插值暴露凭据。
class BaiduToken {
  BaiduToken(this.value, this.expiresAt) {
    if (!RegExp(r'^[\x21-\x7e]{1,4096}$').hasMatch(value)) {
      throw const BaiduError('百度授权凭据无效，请重新登录');
    }
  }
  final String value;
  final DateTime expiresAt;
}

/// 稳定的网盘账号标识与本地脱敏提示。昵称不是授权或去重依据。
class BaiduUser {
  BaiduUser(this.uk, String name) : initial = _initial(name) {
    if (!RegExp(r'^[1-9][0-9]{0,19}$').hasMatch(uk)) {
      throw const BaiduError('无法确认百度网盘账号，请重新授权');
    }
  }
  final String uk, initial;

  static String _initial(String name) {
    final safe = name
        .replaceAll(RegExp(r'[\p{Cc}\p{Cf}]', unicode: true), '')
        .trim();
    if (safe.isEmpty) return '';
    final first = safe.characters.first;
    return first.length <= 12 ? first : '';
  }

  String get label {
    final prefix = initial.isEmpty ? '账号' : '$initial***';
    final suffix = uk.length > 4 ? uk.substring(uk.length - 4) : uk;
    return '$prefix · 尾号 $suffix';
  }
}
