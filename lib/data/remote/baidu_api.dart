import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../../domain/baidu.dart';

class BaiduApi {
  BaiduApi({http.Client? client, this._timeout = const Duration(seconds: 60)})
    : _client = client ?? http.Client();

  static const _partSize = 4 * 1024 * 1024;
  final http.Client _client;
  final Duration _timeout;
  final _inFlight = <Completer<Never>>{};
  bool _closed = false;

  static const _invalid = BaiduError('百度网盘返回的信息不完整，请稍后重试');
  static const _cancelled = BaiduError('已取消百度网盘请求');

  void _ensureOpen() {
    if (_closed) throw _cancelled;
  }

  Future<T> _run<T>(String token, Future<T> Function() work) async {
    _ensureOpen();
    if (!RegExp(r'^[\x21-\x7e]+$').hasMatch(token)) {
      throw const BaiduError('百度网盘授权无效，请重新授权', expired: true);
    }
    try {
      final result = await work();
      _ensureOpen();
      return result;
    } on BaiduError {
      rethrow;
    } on TimeoutException {
      close();
      throw const BaiduError('百度网盘请求超时，请检查网络后重试');
    } on TlsException {
      throw const BaiduError('无法与百度网盘建立安全连接，请检查设备时间和网络');
    } on FormatException {
      throw _invalid;
    } catch (_) {
      throw const BaiduError('百度网盘请求失败，请检查网络后重试');
    }
  }

  Future<BaiduUser> user(String token) => _run(token, () async {
    final url = Uri.https('pan.baidu.com', '/rest/2.0/xpan/nas', {
      'method': 'uinfo',
      'vip_version': 'v2',
      'access_token': token,
    });
    final info = await _send(http.Request('GET', url));
    final uk = info['uk'];
    if (uk is! int || uk <= 0) throw _invalid;
    final names = [
      info['netdisk_name'],
      info['baidu_name'],
    ].whereType<String>();
    final name = names.firstWhere((s) => s.trim().isNotEmpty, orElse: () => '');
    return BaiduUser('$uk', name);
  });

  Future<String> upload({
    required String token,
    required String appName,
    required String filename,
    required Uint8List bytes,
  }) => _run(token, () async {
    if (!BaiduConfig.validAppName(appName) ||
        !RegExp(r'^[a-zA-Z0-9_-]{1,250}\.json$').hasMatch(filename)) {
      throw const BaiduError('请检查百度网盘应用目录和备份文件名');
    }
    if (bytes.isEmpty || bytes.length > 1024 * _partSize) {
      throw const BaiduError('备份文件为空或超过百度网盘分片上传限制');
    }
    final path = '/apps/$appName/$filename';
    final hashes = <String>[];
    for (var start = 0; start < bytes.length; start += _partSize) {
      hashes.add(await _checksum(_part(bytes, start)));
      _ensureOpen();
    }
    final fields = {
      'path': path,
      'size': '${bytes.length}',
      'isdir': '0',
      'block_list': jsonEncode(hashes),
      'rtype': '0',
    };
    Uri file(String method) => Uri.https(
      'pan.baidu.com',
      '/rest/2.0/xpan/file',
      {'method': method, 'access_token': token},
    );
    final pre = await _send(
      http.Request('POST', file('precreate'))
        ..bodyFields = {...fields, 'autoinit': '1'},
    );
    final (uploadId, pending) = _uploadPlan(pre, path, hashes.length);

    final session = {'access_token': token, 'path': path, 'uploadid': uploadId};
    final locate = Uri.https('d.pcs.baidu.com', '/rest/2.0/pcs/file', {
      ...session,
      'method': 'locateupload',
      'appid': '250528',
      'upload_version': '2.0',
    });
    final location = await _send(
      http.Request('GET', locate),
      requiredCode: 'error_code',
    );
    final host = _uploadHost(location['servers']);
    for (final index in pending) {
      final url = Uri.https(host, '/rest/2.0/pcs/superfile2', {
        ...session,
        'method': 'upload',
        'type': 'tmpfile',
        'partseq': '$index',
      });
      final part = _part(bytes, index * _partSize);
      // PCS 分片成功回执仅有 md5 和 request_id。
      final receipt = await _send(
        http.MultipartRequest('POST', url)
          ..files.add(
            http.MultipartFile.fromBytes('file', part, filename: filename),
          ),
        requiredCode: null,
      );
      if (receipt['md5'] != hashes[index]) {
        throw const BaiduError('百度网盘分片校验失败，请重新上传');
      }
    }
    // 整文件的云端 md5 可能不同。分片已逐一校验，此处核对最终文件元数据。
    final created = await _send(
      http.Request('POST', file('create'))
        ..bodyFields = {...fields, 'uploadid': uploadId},
    );
    final id = created['fs_id'];
    if (id is! int ||
        id <= 0 ||
        created['path'] != path ||
        created['size'] is! int ||
        created['size'] != bytes.length ||
        (created.containsKey('isdir') &&
            (created['isdir'] is! int || created['isdir'] != 0)) ||
        (created.containsKey('server_filename') &&
            created['server_filename'] != filename)) {
      throw const BaiduError('无法确认百度网盘备份结果，请检查网盘中的文件');
    }
    return '$id';
  });

  // 校验全部待传序号之后才能定位上传服务器。空清单按百度约定仍需上传第 0 片。
  static (String, Set<int>) _uploadPlan(
    Map<String, Object?> pre,
    String path,
    int count,
  ) {
    final uploadId = pre['uploadid'];
    final blocks = pre['block_list'];
    if (pre['path'] != path ||
        uploadId is! String ||
        !RegExp(r'^[\x21-\x7e]{1,1024}$').hasMatch(uploadId) ||
        blocks is! List) {
      throw _invalid;
    }
    final pending = <int>{};
    for (final index in blocks) {
      if (index is! int || index < 0 || index >= count || !pending.add(index)) {
        throw _invalid;
      }
    }
    if (pending.isEmpty) pending.add(0);
    return (uploadId, pending);
  }

  static Uint8List _part(Uint8List bytes, int start) =>
      Uint8List.sublistView(bytes, start, min(start + _partSize, bytes.length));

  // 只传当前分片到工作 isolate，避免复制整个账本的底层缓冲区。
  static Future<String> _checksum(Uint8List part) async {
    if (part.length < 64 * 1024) return md5.convert(part).toString();
    final data = TransferableTypedData.fromList([part]);
    return Isolate.run(
      () => md5.convert(data.materialize().asUint8List()).toString(),
    );
  }

  // 校验原文，避免 URI 规范化吞掉路径中的 .. 等异常组件。
  static final _server = RegExp(
    r'^https://((?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+pcs\.baidu\.com)(?::443)?/?$',
    caseSensitive: false,
  );

  static String _uploadHost(Object? servers) {
    if (servers is List) {
      for (final item in servers) {
        if (item case {'server': final String server}) {
          // 253 字符的主机名，加上 https 协议头、默认端口和根路径。
          if (server.length > 266) continue;
          final host = _server.firstMatch(server)?.group(1);
          if (host != null && host.length <= 253) return host;
        }
      }
    }
    throw const BaiduError('百度网盘未提供可信的上传地址，请稍后重试');
  }

  static BaiduError _failure(int code) => switch (code) {
    401 || 20016 || 20017 => const BaiduError('百度网盘授权已失效，请重新授权', expired: true),
    -6 ||
    31045 => const BaiduError('百度网盘权限不足或授权失效，请重新登录并授权', reauthorize: true),
    403 || 20013 || 20020 || 31024 => const BaiduError('百度网盘应用权限不足，请检查应用授权设置'),
    429 || 20012 || 20003 || 31034 => const BaiduError('百度网盘请求过于频繁，请稍后重试'),
    -10 || 507 || 31112 => const BaiduError('百度网盘空间不足，请清理后重试'),
    -9 || 31066 => const BaiduError('百度网盘应用目录不存在，请检查应用目录设置'),
    -8 || 31061 => const BaiduError('百度网盘中已存在同名文件，请重新生成备份'),
    _ => const BaiduError('百度网盘请求失败，请稍后重试'),
  };

  Future<Map<String, Object?>> _send(
    http.BaseRequest request, {
    String? requiredCode = 'errno',
  }) async {
    _ensureOpen();
    request.followRedirects = false;
    request.headers['User-Agent'] = 'pan.baidu.com';
    final cancelled = Completer<Never>();
    _inFlight.add(cancelled);
    StreamIterator<List<int>>? active;

    Future<Map<String, Object?>> exchange() async {
      final response = await _client.send(request);
      final status = response.statusCode;
      const maxBytes = 256 * 1024;
      if (_closed ||
          status == 401 ||
          status == 429 ||
          response.isRedirect ||
          (status >= 300 && status < 400) ||
          (response.contentLength ?? 0) > maxBytes) {
        response.stream.listen(null).cancel().ignore();
        _ensureOpen();
        throw _failure(status);
      }
      final stream = active = StreamIterator(response.stream);
      final body = BytesBuilder(copy: false);
      while (await stream.moveNext()) {
        if (body.length + stream.current.length > maxBytes) throw _invalid;
        body.add(stream.current);
      }
      _ensureOpen();
      return _decode(body.takeBytes(), status, requiredCode);
    }

    // 同一个截止时间覆盖请求与整个响应体。客户端关闭后迟到的数据不能推进上传。
    try {
      return await Future.any([cancelled.future, exchange()]).timeout(_timeout);
    } finally {
      _inFlight.remove(cancelled);
      active?.cancel().ignore();
    }
  }

  static Map<String, Object?> _decode(
    Uint8List body,
    int status,
    String? requiredCode,
  ) {
    final Object? data;
    try {
      data = jsonDecode(utf8.decode(body));
    } on FormatException {
      if (status != 200) throw _failure(status);
      throw _invalid;
    }
    if (data is! Map<String, dynamic>) {
      if (status != 200) throw _failure(status);
      throw _invalid;
    }
    for (final key in ['errno', 'error_code']) {
      if (!data.containsKey(key)) continue;
      final code = data[key];
      if (code is! int) throw _invalid;
      if (code != 0) throw _failure(code);
    }
    if (status != 200) throw _failure(status);
    if (requiredCode != null && !data.containsKey(requiredCode)) throw _invalid;
    return data;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    for (final pending in _inFlight) {
      pending.completeError(_cancelled);
    }
    try {
      _client.close();
    } catch (_) {
      throw const BaiduError('关闭百度网盘连接失败');
    }
  }
}
