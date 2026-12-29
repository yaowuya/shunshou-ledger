import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../domain/webdav_account.dart';

/// 绑定一次自动上传的连接，取消时不影响其他账本或手动请求。
final class WebDavTransfer {
  HttpClient? _active;
  bool _cancelled = false;

  /// 只在开始请求时建立连接，取消后不得再发起请求。
  late final WebDavClient client = WebDavClient(createClient: _open);

  HttpClient _open() {
    if (_cancelled) throw const WebDavException('已取消上传，请在前台重试');
    return _active = HttpClient();
  }

  /// 断开正在使用的连接。重复取消无副作用。
  void cancel() {
    _cancelled = true;
    _active?.close(force: true);
    _active = null;
  }
}

/// 独立 HTTPS 连接，仅验证指定集合或创建新文件，拒绝跳转和覆盖。
class WebDavClient {
  const WebDavClient({
    this._createClient = HttpClient.new,
    this._timeout = const Duration(seconds: 30),
  });

  final HttpClient Function() _createClient;
  final Duration _timeout;

  /// 仅探测指定目录，要求该目录自己的成功属性明确标记为集合。
  Future<void> test(WebDavAccount account) => _run((client) async {
    final request = await client.openUrl('PROPFIND', account.directory);
    request.headers.set('Depth', '0');
    request.headers.set(
      HttpHeaders.contentTypeHeader,
      'application/xml; charset=utf-8',
    );
    final response = await _send(
      account,
      request,
      utf8.encode(
        '<propfind xmlns="DAV:"><prop><resourcetype/></prop></propfind>',
      ),
    );
    if (response.statusCode != 207) {
      throw WebDavException('目录测试失败（HTTP ${response.statusCode}），请确认目录地址');
    }
    if (!await _isCollection(response, account.directory)) {
      throw const WebDavException('请确认 WebDAV 目录已存在且可访问');
    }
  });

  /// 单次条件 PUT 只创建新 JSON，遇到同名文件、重定向或未完成回执均报错。
  Future<void> upload(
    WebDavAccount account,
    String filename,
    Uint8List bytes,
  ) async {
    if (!filename.endsWith('.json') ||
        filename.startsWith('.') ||
        filename.trimLeft() != filename ||
        filename.contains(RegExp(r'[/\\%?#:*"<>|]')) ||
        RegExp(r'[\p{Cc}\p{Cs}]', unicode: true).hasMatch(filename) ||
        utf8.encode(filename).length > 255 ||
        bytes.isEmpty) {
      throw const WebDavException('请检查备份文件和文件名');
    }
    final uri = account.directory.resolve(Uri.encodeComponent(filename));
    await _run((client) async {
      final request = await client.openUrl('PUT', uri);
      request.headers.set(HttpHeaders.ifNoneMatchHeader, '*');
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      final response = await _send(account, request, bytes);
      final status = response.statusCode;
      if (status == 412) {
        throw const WebDavException('同名备份已存在，未覆盖');
      }
      if (![200, 201, 204].contains(status)) {
        throw WebDavException(switch (status) {
          404 || 409 => '上传失败（HTTP $status），请确认目标子目录已存在且不要填根目录',
          405 => '上传失败（HTTP 405），此目录不允许直接上传，请改填已创建的子目录',
          423 => '上传失败（HTTP 423），云端目录或文件被锁定，请稍后重试',
          429 || 503 => '上传失败（HTTP $status），服务器繁忙或限流，请稍后重试',
          507 => '上传失败（HTTP 507），云端存储空间不足',
          _ => '备份上传失败（HTTP $status），请检查目标子目录和服务器设置',
        });
      }
    });
  }

  Future<HttpClientResponse> _send(
    WebDavAccount account,
    HttpClientRequest request,
    Uint8List bytes,
  ) async {
    final token = base64.encode(
      utf8.encode('${account.username}:${account.password}'),
    );
    request.followRedirects = false;
    request.headers.set(HttpHeaders.authorizationHeader, 'Basic $token');
    request.contentLength = bytes.length;
    request.add(bytes);
    final response = await request.close();
    final status = response.statusCode;
    if (status >= 300 && status < 400) {
      throw const WebDavException('请使用无需重定向的 HTTPS 目录');
    }
    if (status == 401) {
      throw const WebDavException('账号或应用密码不正确（HTTP 401）');
    }
    if (status == 403) {
      throw const WebDavException('没有此目录的操作权限（HTTP 403），请确认不是根目录且有写入权限');
    }
    return response;
  }

  Future<void> _run(Future<void> Function(HttpClient client) operation) async {
    HttpClient? client;
    try {
      client = _createClient()..connectionTimeout = _timeout;
      await operation(client).timeout(_timeout);
    } on WebDavException {
      rethrow;
    } on TimeoutException {
      throw const WebDavException('连接超时，请稍后重试');
    } on TlsException {
      throw const WebDavException('无法建立安全连接，请检查服务器证书');
    } catch (_) {
      throw const WebDavException('无法连接 WebDAV，请检查网络和目录地址');
    } finally {
      // No connection reuse. Discard error and PUT bodies without buffering them.
      client?.close(force: true);
    }
  }
}

Future<bool> _isCollection(HttpClientResponse response, Uri directory) async {
  final body = BytesBuilder(copy: false);
  await for (final chunk in response) {
    if (body.length + chunk.length > 64 * 1024) return false;
    body.add(chunk);
  }
  final xml = utf8.decode(body.takeBytes());
  if (xml.contains('<!DOCTYPE')) return false;
  final root = XmlDocument.parse(xml)
      .findElements('multistatus', namespaceUri: 'DAV:')
      .singleOrNull;
  if (root == null) return false;
  for (final item in root.dav('response')) {
    final href = item.textOf('href');
    if (href == null || item.dav('status').isNotEmpty) continue;
    final target = href.startsWith('/') ? '${directory.origin}$href' : href;
    if (WebDavAccount.parseDirectory(target) != directory) continue;
    // Each propstat has its own status. A successful sibling says nothing
    // about the requested resourcetype.
    for (final stat in item.dav('propstat')) {
      final status = stat.textOf('status') ?? '';
      if (!RegExp(r'^HTTP/\d+(?:\.\d+)? +200(?: +.*)?$').hasMatch(status)) {
        continue;
      }
      final type = stat
          .dav('prop')
          .singleOrNull
          ?.dav('resourcetype')
          .singleOrNull;
      if (type != null && type.dav('collection').isNotEmpty) return true;
    }
  }
  return false;
}

extension on XmlElement {
  Iterable<XmlElement> dav(String local) =>
      findElements(local, namespaceUri: 'DAV:');

  String? textOf(String local) {
    final child = dav(local).singleOrNull;
    if (child == null || child.childElements.isNotEmpty) return null;
    return child.innerText.trim();
  }
}
