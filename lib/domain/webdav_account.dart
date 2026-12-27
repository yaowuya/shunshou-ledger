/// 可安全呈现的 WebDAV 错误，不包含服务器原文或凭据。
class WebDavException implements Exception {
  const WebDavException(this.message);
  final String message;
}

/// 已校验的 HTTPS 备份目标。不得序列化进账本或显示应用密码。
class WebDavAccount {
  factory WebDavAccount({
    required String url,
    required String username,
    required String password,
  }) {
    final directory = _directory(url);
    if (directory == null) {
      throw const WebDavException('请输入有效的 HTTPS 目录地址');
    }
    if (username.contains(':') ||
        username.trim().isEmpty ||
        password.trim().isEmpty ||
        _invalidText.hasMatch(username) ||
        _invalidText.hasMatch(password)) {
      throw const WebDavException('请检查用户名和应用密码');
    }
    return WebDavAccount._(directory, username, password);
  }

  /// 目录回执和用户输入使用同一套规范化规则。
  static Uri? parseDirectory(String input) => _directory(input);

  const WebDavAccount._(this.directory, this.username, this.password);

  final Uri directory;
  final String username, password;
}

final _invalidText = RegExp(r'[\p{Cc}\p{Cs}]', unicode: true);
final _address = RegExp(
  r'^https://(?:\[[0-9a-f:.]+\]|[a-z0-9._-]+)(?::[0-9]+)?(/[^?#\\]*)?$',
  caseSensitive: false,
);

Uri? _directory(String url) {
  final match = _address.firstMatch(url);
  if (match == null || _invalidText.hasMatch(url)) return null;
  // Uri.parse normalizes away dot segments and repairs malformed escapes.
  final path = match[1] ?? '';
  if (RegExp(r'//|/(?:\.|%2[eE]){1,2}(?:/|$)|%(?![\da-fA-F]{2})')
      .hasMatch(path)) {
    return null;
  }
  try {
    final uri = Uri.parse(url.endsWith('/') ? url : '$url/');
    if (uri.port < 1 ||
        uri.port > 65535 ||
        uri.host.startsWith('.') ||
        uri.host.contains('..')) {
      return null;
    }
    for (final segment in uri.pathSegments) {
      if (_invalidText.hasMatch(segment) ||
          RegExp(r'[/\\]|%[\da-fA-F]{2}').hasMatch(segment)) {
        return null;
      }
    }
    return uri;
  } on FormatException {
    return null;
  }
}
