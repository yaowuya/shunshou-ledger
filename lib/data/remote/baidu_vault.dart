import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/baidu.dart';

/// 一次绑定不可变。切换账号时不能继承上一账号的自动上传同意或回执。
class BaiduConnection {
  const BaiduConnection(
    this.user,
    this.token, {
    this.automatic = false,
    this.lastUpload,
    this.fileId,
    this.dailyDate,
  });
  final BaiduUser user;
  final BaiduToken token;
  final bool automatic;
  final String? lastUpload, fileId;
  // 最近一次完成的日快照日期，独立于手动备份回执。
  final String? dailyDate;

  BaiduConnection withAutomatic(bool value) => BaiduConnection(
    user,
    token,
    automatic: value,
    lastUpload: lastUpload,
    fileId: fileId,
    dailyDate: dailyDate,
  );
}

/// 令牌与收据仅保存在系统安全存储，隔离不同的应用配置和本地账本。
class BaiduVault {
  BaiduVault(this.config);
  final BaiduConfig config;
  static const _storage = FlutterSecureStorage(
    // 读失败应交给面板重试或确认清除，不能由插件自动删除共享存储中的凭据。
    aOptions: AndroidOptions(resetOnError: false),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );

  /// 同一账本的同一天复用文件名，回执不明时重试也不覆盖或生成新副本。
  String dailyName(String bookId, String day) {
    final tag = sha256.convert(utf8.encode(bookId)).toString().substring(0, 24);
    return 'Shunshou_${day}_$tag.json';
  }

  String _key(String bookId) {
    final scope = jsonEncode([
      config.appKey,
      config.appName,
      config.redirect.host,
      bookId,
    ]);
    return 'baidu.${base64Url.encode(utf8.encode(scope))}';
  }

  Future<BaiduConnection?> read(String bookId) async {
    final saved = await _storage.read(key: _key(bookId));
    if (saved == null) return null;
    try {
      return _decode(saved);
    } catch (_) {
      throw const BaiduError('本机的百度授权信息已损坏，请清除本机授权后重新登录');
    }
  }

  BaiduConnection _decode(String saved) {
    final value = jsonDecode(saved) as Map<String, dynamic>;
    return BaiduConnection(
      BaiduUser(value['uk'] as String, value['initial'] as String),
      BaiduToken(
        value['token'] as String,
        DateTime.fromMillisecondsSinceEpoch(
          value['expires'] as int,
          isUtc: true,
        ),
      ),
      automatic: value['automatic'] == true,
      lastUpload: value['lastUpload'] as String?,
      fileId: value['fileId'] as String?,
      dailyDate: value['dailyDate'] as String?,
    );
  }

  Future<void> save(String bookId, BaiduConnection? connection) {
    final key = _key(bookId);
    if (connection == null) return _storage.delete(key: key);
    return _storage.write(
      key: key,
      value: jsonEncode({
        'uk': connection.user.uk,
        'initial': connection.user.initial,
        'token': connection.token.value,
        'expires': connection.token.expiresAt.millisecondsSinceEpoch,
        'automatic': connection.automatic,
        'lastUpload': connection.lastUpload,
        'fileId': connection.fileId,
        'dailyDate': connection.dailyDate,
      }),
    );
  }
}
