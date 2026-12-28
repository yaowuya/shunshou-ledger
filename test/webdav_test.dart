import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/data/remote/webdav.dart';
import 'package:shunshou_ledger/domain/webdav_account.dart';

const _url = 'https://dav.example:8443/账本/每日%20备份';

WebDavAccount _account({
  String url = _url,
  String username = '示例用户',
  String password = '示例:密码',
}) => WebDavAccount(url: url, username: username, password: password);

final _safeError = throwsA(
  isA<WebDavException>().having(
    (e) => e.message,
    '安全中文提示',
    allOf(
      matches(RegExp(r'[\u4e00-\u9fff]')),
      isNot(contains(RegExp('示例|dav.example|机密|Authorization|Basic'))),
    ),
  ),
);

_Http _xml(String xml, {int status = 207}) =>
    _Http(status, body: Stream.value(utf8.encode(xml)));

String _result({String? href, String? propstats}) =>
    '''
<?xml version="1.0" encoding="utf-8"?>
<D:multistatus xmlns:D="DAV:">
  <D:response>
    <D:href>${href ?? Uri.parse('$_url/').path}</D:href>
    ${propstats ?? _propstat()}
  </D:response>
</D:multistatus>''';

String _propstat({String status = '200 OK', String type = '<D:collection/>'}) =>
    '''
<D:propstat>
  <D:prop><D:resourcetype>$type</D:resourcetype></D:prop>
  <D:status>HTTP/1.1 $status</D:status>
</D:propstat>''';

void main() {
  test('HTTPS 目录补齐结尾斜杠，保留端口、中文和已编码的路径', () {
    final account = _account();
    expect(account.directory, Uri.parse('$_url/'));
    expect(account.directory.pathSegments, ['账本', '每日 备份', '']);
    expect(account.username, '示例用户');
    expect(account.password, '示例:密码');
    expect(_account(url: 'https://dav.example').directory.path, '/');
    expect(_account(url: 'https://[::1]:7443/dav/').directory.port, 7443);
  });

  test('主机名使用 ASCII 或 IDNA，保留 Unicode 目录，拒绝无法直连的转义域名', () {
    for (final host in [
      '网盘.example',
      'dav%2Eexample',
      '%E7%BD%91%E7%9B%98.example',
    ]) {
      expect(() => _account(url: 'https://$host/用户/'), _safeError);
    }
    for (final url in [_url, 'https://xn--bcher-kva.example:9876/用户/每日 备份/']) {
      final directory = _account(url: url).directory;
      expect(_account(url: directory.toString()).directory, directory);
    }
  });

  test('拒绝非 HTTPS、夹带凭据和可能被解析为其他目录的地址', () {
    for (final url in [
      '',
      'http://dav.example',
      'https:///a',
      'https://./',
      'https://dav..example/',
      'https://[abc]/',
      'https://dav.example:99999999999999999999999999999/',
      'https://dav.example:65536',
      'https://dav.example:0',
      'https://dav.example:abc',
      'https://dav example',
      'https://dav%2Fexample/',
      'https://dav%40example/',
      'https://dav%00example/',
      'https://dav%FFexample/',
      'https://dav%3A1234/',
      'https://@dav.example',
      'https://示例:机密@dav.example/',
      '$_url?',
      '$_url#',
      '$_url?token=机密',
      '$_url#机密',
      for (final part in [
        'a//b',
        './b',
        'a/../b',
        '%2e./b',
        '%2F',
        r'a\b',
        '%5c',
        '%252F',
        '%00',
        '%0D',
        '%XX',
        '%ff',
      ])
        'https://dav.example/$part',
    ]) {
      expect(() => _account(url: url), _safeError, reason: url);
    }
  });

  test('拒绝空白、控制字符或含冒号的 Basic 用户名，密码允许冒号', () {
    for (final value in ['', ' ', '示例\n', '示例\x00', '示例\x7f', '示例\ud800']) {
      expect(() => _account(username: value), _safeError);
      expect(() => _account(password: value), _safeError);
    }
    expect(() => _account(username: '示例:机密'), _safeError);
  });

  test('仅向指定目录发送 Depth 0 PROPFIND，请求资源类型并匹配相对或绝对地址', () async {
    for (final xml in [
      _result(),
      _result(href: _url).replaceAll('D:', '').replaceAll('xmlns:D', 'xmlns'),
      _result(
        propstats: _propstat(status: '404 Not Found', type: '') + _propstat(),
      ),
    ]) {
      final http = _xml(xml);
      await http.client.test(_account());
      expect(http.calls, [('PROPFIND', Uri.parse('$_url/'))]);
      final request = http.request;
      expect(request.followRedirects, isFalse);
      expect(request.headers.values['authorization'], startsWith('Basic '));
      expect(request.headers.values['depth'], '0');
      expect(
        request.headers.values['content-type'],
        startsWith('application/xml'),
      );
      expect(utf8.decode(request.bytes), contains('resourcetype'));
      expect(http.closed, isTrue);
    }
  });

  test('拒绝错误状态、非 DAV 文档、错误目录和失败属性，不混用多个 propstat 的结果', () async {
    for (final http in [
      for (final status in [200, 204, 301, 307, 401, 404, 405, 500])
        _xml(_result(), status: status),
      _xml('机密 <D:multistatus>'),
      _xml('<html>已登录</html>'),
      _xml(_result().replaceAll('DAV:', 'other:')),
      _xml(_result().replaceAll('D:multistatus', 'D:other')),
      _xml(_result(href: '/账本/其他/')),
      _xml(_result(href: _url.replaceAll('dav.example', 'other.example'))),
      _xml(_result(href: '$_url?token=机密')),
      _xml(_result(href: '$_url/child/../')),
      _xml(_result(propstats: _propstat(type: ''))),
      _xml(
        _result(
          propstats: _propstat(status: '403 Forbidden') + _propstat(type: ''),
        ),
      ),
      _xml(_result(propstats: _propstat(status: '404 Not Found 200 OK'))),
      _xml(_result(propstats: _propstat(status: '2000'))),
      _xml(
        _result(
          propstats: _propstat(type: '<D:other><D:collection/></D:other>'),
        ),
      ),
      _xml(
        _result().replaceFirst(
          '<D:propstat>',
          '<D:status>HTTP/1.1 404 Not Found</D:status><D:propstat>',
        ),
      ),
    ]) {
      await expectLater(http.client.test(_account()), _safeError);
      expect(http.request.followRedirects, isFalse);
      expect(http.closed, isTrue);
    }
  });

  test('拒绝 DTD，按实际接收的分块字节限制目录响应大小', () async {
    final dtd = _result().replaceFirst(
      '<D:multistatus',
      '<!DOCTYPE D:multistatus><D:multistatus',
    );
    await expectLater(_xml(dtd).client.test(_account()), _safeError);
    var readAll = false;
    Stream<List<int>> oversized() async* {
      yield utf8.encode(_result());
      yield List.filled(65536, 32);
      readAll = true;
    }

    final http = _Http(207, body: oversized());
    await expectLater(http.client.test(_account()), _safeError);
    expect(readAll, isFalse);
    expect(http.closed, isTrue);
  });

  final bytes = utf8.encode('{"note":"合成"}');
  const filename = '家庭账本（每日） 2026-01-01.json';

  test('单次 PUT 仅在目标不存在时写入原始 JSON，保留目录和 Basic 编码', () async {
    for (final status in [200, 201, 204]) {
      final http = _Http(status);
      await http.client.upload(_account(), filename, bytes);
      expect(http.calls, [('PUT', Uri.parse('$_url/$filename'))]);
      final request = http.request;
      expect(request.followRedirects, isFalse);
      expect(request.headers.values, containsPair('if-none-match', '*'));
      expect(
        request.headers.values,
        containsPair('content-type', 'application/json'),
      );
      expect(
        request.headers.values['authorization'],
        'Basic ${base64.encode(utf8.encode('示例用户:示例:密码'))}',
      );
      expect(request.contentLength, bytes.length);
      expect(request.bytes, bytes);
      expect(http.closed, isTrue);
    }
  });

  test('上传前拒绝空内容、多段、转义或非 JSON 的文件名', () async {
    final http = _Http(201);
    for (final name in [
      '',
      '.json',
      'a.csv',
      'a.json/',
      '../a.json',
      r'a\b.json',
      'a%2fb.json',
      'a?b.json',
      'a#b.json',
      'a\nb.json',
      'a\x00.json',
    ]) {
      await expectLater(
        http.client.upload(_account(), name, bytes),
        _safeError,
        reason: name,
      );
    }
    await expectLater(
      http.client.upload(_account(), filename, Uint8List(0)),
      _safeError,
    );
    expect(http.calls, isEmpty);
  });

  test('PUT 拒绝未完成、重定向、同名冲突和其他错误，不重试也不读取错误正文', () async {
    for (final status in [
      202,
      206,
      207,
      301,
      307,
      308,
      401,
      403,
      404,
      409,
      412,
      500,
      507,
    ]) {
      final body = StreamController<List<int>>();
      final http = _Http(status, body: body.stream);
      await expectLater(
        http.client.upload(_account(), filename, bytes),
        _safeError,
        reason: '$status',
      );
      expect(http.calls, hasLength(1));
      expect(http.request.followRedirects, isFalse);
      expect(body.hasListener, isFalse);
      expect(http.closed, isTrue);
      unawaited(body.close());
    }
  });

  test('仅 PUT 把 412 提示为同名冲突', () async {
    final conflict = isA<WebDavException>().having(
      (e) => e.message,
      '冲突提示',
      contains('同名'),
    );
    await expectLater(
      _Http(412).client.upload(_account(), filename, bytes),
      throwsA(conflict),
    );
    await expectLater(
      _Http(412).client.test(_account()),
      throwsA(allOf(isA<WebDavException>(), isNot(conflict))),
    );
  });

  test('错误提示区分常见 HTTP 状态码且不泄露敏感信息', () async {
    for (final (status, keyword) in [
      (401, '应用密码'),
      (403, '根目录'),
      (404, '子目录'),
      (405, '不允许直接上传'),
      (409, '子目录'),
      (423, '锁定'),
      (429, '限流'),
      (503, '限流'),
      (507, '空间不足'),
      (500, 'HTTP 500'),
    ]) {
      await expectLater(
        _Http(status).client.upload(_account(), filename, bytes),
        throwsA(
          isA<WebDavException>().having(
            (e) => e.message,
            '$status 提示',
            allOf(
              contains('$status'),
              contains(keyword),
              isNot(contains(RegExp('示例|dav.example|机密|Authorization|Basic'))),
            ),
          ),
        ),
        reason: '$status',
      );
    }
    await expectLater(
      _Http(405).client.test(_account()),
      throwsA(
        isA<WebDavException>().having(
          (e) => e.message,
          '目录探测状态码',
          contains('HTTP 405'),
        ),
      ),
    );
  });

  test('证书错误和请求超时均安全报错并强制关闭连接', () async {
    for (final http in [
      _Http(201)
        ..beforeOpen = () async =>
            throw HandshakeException('机密 $_url Authorization: Basic 示例'),
      _Http(201)..beforeOpen = () => Completer<void>().future,
    ]) {
      await expectLater(
        http.client.upload(_account(), filename, bytes),
        _safeError,
      );
      expect(http.closed, isTrue);
    }
  });
}

class _Http extends Fake implements HttpClient {
  _Http(int status, {Stream<List<int>> body = const Stream.empty()})
    : request = _Request(_Response(status, body));

  final _Request request;
  final calls = <(String, Uri)>[];
  bool closed = false;
  Future<void> Function()? beforeOpen;

  WebDavClient get client => WebDavClient(
    createClient: () => this,
    timeout: const Duration(milliseconds: 100),
  );

  @override
  Duration? connectionTimeout;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    calls.add((method, url));
    await beforeOpen?.call();
    return request;
  }

  @override
  void close({bool force = false}) => closed = force;
}

class _Request extends Fake implements HttpClientRequest {
  _Request(this.response);
  final HttpClientResponse response;
  final bytes = <int>[];

  @override
  final _Headers headers = _Headers();
  @override
  bool followRedirects = true;
  @override
  int contentLength = -1;
  @override
  void add(List<int> data) => bytes.addAll(data);
  @override
  Future<HttpClientResponse> close() async => response;
}

class _Headers extends Fake implements HttpHeaders {
  final values = <String, Object>{};
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    values[name.toLowerCase()] = value;
  }
}

class _Response extends StreamView<List<int>> implements HttpClientResponse {
  _Response(this.statusCode, super.stream);
  @override
  final int statusCode;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
