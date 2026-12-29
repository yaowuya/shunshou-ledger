import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/webdav_account.dart';

/// 每次配置变更都生成新实例，便于识别仍在使用旧授权的异步操作。
final class WebDavConnection {
  /// 新连接默认只允许手动上传，上传时间来自已成功的远端回执。
  const WebDavConnection(
    this.account, {
    this.automatic = false,
    this.lastUpload,
  });

  final WebDavAccount account;
  final bool automatic;
  final String? lastUpload;
}

/// 按账本隔离 WebDAV 凭据、授权和回执，存储失败交由调用方处理。
class WebDavVault {
  const WebDavVault();

  static const _storage = FlutterSecureStorage(
    // 读写失败应报告给当前账本，不让插件重置共享存储中的其他网盘凭据。
    aOptions: AndroidOptions(resetOnError: false),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );

  // 沿用既有键名和带填充的 Base64URL 编码，升级后仍能读取原账本授权。
  static String _key(String bookId) =>
      'webdav.${base64Url.encode(utf8.encode(bookId))}';

  /// 未配置时返回空值。读取时重新校验地址和凭据，仅显式 true 允许自动上传。
  Future<WebDavConnection?> read(String bookId) async {
    final value = await _storage.read(key: _key(bookId));
    if (value == null) return null;
    final data = jsonDecode(value) as Map<String, dynamic>;
    return WebDavConnection(
      WebDavAccount(
        url: data['directory'] as String,
        username: data['username'] as String,
        password: data['password'] as String,
      ),
      automatic: data['automatic'] == true,
      lastUpload: data['lastUpload'] as String?,
    );
  }

  /// 一次写入整份配置，传入空值时只删除该账本的连接。
  Future<void> save(String bookId, WebDavConnection? connection) {
    final key = _key(bookId);
    if (connection == null) return _storage.delete(key: key);
    final account = connection.account;
    return _storage.write(
      key: key,
      value: jsonEncode({
        'directory': account.directory.toString(),
        'username': account.username,
        'password': account.password,
        'automatic': connection.automatic,
        'lastUpload': connection.lastUpload,
      }),
    );
  }
}
