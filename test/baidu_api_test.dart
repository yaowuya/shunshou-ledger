import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shunshou_ledger/data/remote/baidu_api.dart';
import 'package:shunshou_ledger/domain/baidu.dart';

const _token = 'synthetic+token/=?&';
const _app = '记账 测试+&';
const _filename = 'backup_A-1.json';
const _path = '/apps/$_app/$_filename';
const _uploadId = 'sample+/id=';
const _host = 'upload-01.pcs.baidu.com';
const _partSize = 4 * 1024 * 1024;
const _part = [0, 255, 13, 10, 42];
const _checksum = 'a83754a020d5f94e94b2f84984b5a383';
const _zeroPartChecksum = 'b5cfa9d6c8febd618f91ac2843d50a1c';

class _Pan extends http.BaseClient {
  final requests = <http.BaseRequest>[];
  final replies = <String, Map<String, Object?>>{
    'uinfo': {
      'errno': 0,
      'uk': 1000123456,
      'netdisk_name': '样例用户',
      'baidu_name': '测试账号',
    },
    'precreate': {
      'errno': 0,
      'path': _path,
      'uploadid': _uploadId,
      'block_list': [0],
      'return_type': 1,
    },
    'locateupload': {
      'error_code': 0,
      'servers': [
        {'server': 'https://$_host'},
      ],
    },
    'upload': {'md5': _checksum, 'request_id': 300},
    'create': {
      'errno': 0,
      'fs_id': 9876543210123456,
      'size': _part.length,
      'path': _path,
      'isdir': 0,
      'server_filename': _filename,
      'md5': '1234567890abcdef1234567890abcdef',
    },
  };

  FutureOr<http.StreamedResponse> Function(http.BaseRequest request)? respond;
  int closeCount = 0;
  Object? closeError;

  @override
  void close() {
    closeCount++;
    if (closeError case final error?) throw error;
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    if (respond != null) return respond!(request);
    final data = replies[request.url.queryParameters['method']];
    return _reply(jsonEncode(data));
  }
}

http.StreamedResponse _reply(String body, {int status = 200}) =>
    http.StreamedResponse(Stream.value(utf8.encode(body)), status);

Matcher _error({bool expired = false, String containsText = ''}) => throwsA(
  isA<BaiduError>()
      .having((e) => e.expired, 'expired', expired)
      .having(
        (e) => e.message,
        'message',
        allOf(
          contains(containsText),
          matches(RegExp(r'[\u4e00-\u9fff]')),
          isNot(contains('synthetic')),
          isNot(contains('https:')),
          isNot(contains('样例用户')),
        ),
      ),
);

Future<String> _upload(
  BaiduApi api, {
  Uint8List? bytes,
  String app = _app,
  String filename = _filename,
}) => api.upload(
  token: _token,
  appName: app,
  filename: filename,
  bytes: bytes ?? Uint8List.fromList(_part),
);

void main() {
  late _Pan pan;
  late BaiduApi api;

  setUp(() {
    pan = _Pan();
    api = BaiduApi(client: pan);
  });
  tearDown(() => api.close());

  test('用 uinfo 的整数 uk 确定身份，昵称仅给出脱敏提示', () async {
    final user = await api.user(_token);
    expect(user.uk, '1000123456');
    expect(user.label, '样*** · 尾号 3456');
    final request = pan.requests.single;
    expect(request.method, 'GET');
    expect(request.followRedirects, isFalse);
    expect(
      request.url,
      Uri.https(
        'pan.baidu.com',
        '/rest/2.0/xpan/nas',
        request.url.queryParameters,
      ),
    );
    expect(request.url.queryParameters, {
      'access_token': _token,
      'method': 'uinfo',
      'vip_version': 'v2',
    });
  });

  test('网盘昵称为空则使用百度昵称，两个昵称均缺失仍能确定身份', () async {
    final info = pan.replies['uinfo']!;
    info['netdisk_name'] = ' ';
    expect((await api.user(_token)).label, '测*** · 尾号 3456');
    info.remove('baidu_name');
    expect((await api.user(_token)).label, '账号 · 尾号 3456');
  });

  test('拒绝缺失、非正整数及类型错误的 uk', () async {
    for (final uk in [null, 0, -42, 111.0, '1234', false, []]) {
      pan.replies['uinfo']!['uk'] = uk;
      await expectLater(api.user(_token), throwsA(isA<BaiduError>()));
    }
  });

  test('发请求前拒绝无效令牌、越界路径、非备份文件或空文件', () async {
    final invalid = throwsA(isA<BaiduError>());
    await expectLater(api.user('  '), invalid);
    for (final name in ['', '..', 'app/../a', '%2F', 'name\\dir']) {
      await expectLater(_upload(api, app: name), invalid);
    }
    for (final name in [
      '.json',
      '../a.json',
      'b.json.json',
      '次.json',
      'a.csv',
      'a%2fb.json',
      'a.json\n',
    ]) {
      await expectLater(_upload(api, filename: name), invalid);
    }
    await expectLater(_upload(api, bytes: Uint8List(0)), invalid);
    expect(pan.requests, isEmpty);
  });

  for (final (stage, expectedCalls, cases) in [
    (
      'precreate',
      1,
      <Map<String, Object?>>[
        {'path': '/apps/other/$_filename'},
        {'uploadid': ''},
        {'uploadid': '  '},
        {'uploadid': 12},
        {'block_list': null, 'return_type': 2},
        {'block_list': '[]'},
        {
          'block_list': [1],
        },
        {
          'block_list': [-1],
        },
        {
          'block_list': [0, 0],
        },
        {
          'block_list': [0, '1'],
        },
        {
          'block_list': [0.0],
        },
      ],
    ),
    (
      'upload',
      3,
      <Map<String, Object?>>[
        {'md5': _zeroPartChecksum},
        {'md5': null},
        {'md5': 10},
      ],
    ),
    (
      'create',
      4,
      <Map<String, Object?>>[
        {'fs_id': null},
        {'fs_id': 0},
        {'fs_id': -1},
        {'fs_id': 1.0},
        {'fs_id': false},
        {'size': 6},
        {'size': 5.0},
        {'path': '$_path.bak'},
        {'isdir': 1},
        {'isdir': null},
        {'server_filename': 'other.json'},
      ],
    ),
  ]) {
    test('$stage 回执缺失或不匹配时中止，禁止误报成功', () async {
      final original = pan.replies[stage]!;
      for (final changes in cases) {
        pan.requests.clear();
        pan.replies[stage] = {...original, ...changes};
        await expectLater(
          _upload(api),
          throwsA(isA<BaiduError>()),
          reason: '$changes',
        );
        expect(pan.requests, hasLength(expectedCalls));
      }
    });
  }

  test('仅明确的令牌错误提示重新授权，权限、空间、限流和目录问题分别处理', () async {
    for (final (code, expired, hint) in [
      (20016, true, '授权'),
      (20017, true, '授权'),
      (-6, false, '权限'),
      (31045, false, '授权'),
      (111, false, ''),
      (20013, false, '权限'),
      (20020, false, '权限'),
      (31024, false, '权限'),
      (31034, false, '频繁'),
      (-10, false, '空间'),
      (-9, false, '目录'),
      (-8, false, '已存在'),
    ]) {
      pan.replies['uinfo']!['errno'] = code;
      pan.replies['uinfo']!['errmsg'] = 'https://synthetic.example/$_token';
      await expectLater(
        api.user(_token),
        _error(expired: expired, containsText: hint),
        reason: '$code',
      );
    }
  });

  test('每一步核对对应的业务状态字段，不能忽略错误类型和相互冲突的状态', () async {
    for (final (stage, field, code, calls) in [
      ('precreate', 'errno', '0', 1),
      ('precreate', 'errno', null, 1),
      ('locateupload', 'error_code', false, 2),
      ('locateupload', 'error_code', 31024, 2),
      ('upload', 'error_code', 20016, 3),
      ('upload', 'errno', 31045, 3),
      ('create', 'errno', 0.0, 4),
      ('create', 'error_code', 20017, 4),
    ]) {
      pan.requests.clear();
      final original = pan.replies[stage]!;
      pan.replies[stage] = {...original, field: code};
      await expectLater(
        _upload(api),
        _error(expired: code == 20016 || code == 20017),
        reason: '$stage/$code',
      );
      expect(pan.requests, hasLength(calls));
      pan.replies[stage] = original;
    }
  });

  test('HTTP 401 标记过期，拒绝重定向和错误状态下的看似成功回执', () async {
    for (final status in [401, 403, 429, 302, 307, 500]) {
      pan.respond = (_) =>
          _reply(jsonEncode(pan.replies['uinfo']), status: status);
      await expectLater(
        api.user(_token),
        _error(expired: status == 401, containsText: status == 429 ? '频繁' : ''),
      );
    }
    pan.respond = (_) => _reply('{"error_code":20017}', status: 400);
    await expectLater(api.user(_token), _error(expired: true));
  });

  test('非 JSON 网关错误仍可区分空间和权限，限流不误报过期', () async {
    for (final (status, hint) in [(403, '权限'), (507, '空间')]) {
      pan.respond = (_) => _reply('<html>$_token</html>', status: status);
      await expectLater(api.user(_token), _error(containsText: hint));
    }
    for (final code in [20012, 20003]) {
      pan.respond = (_) => _reply(jsonEncode({'errno': code}));
      await expectLater(api.user(_token), _error(containsText: '频繁'));
    }
  });

  test('最终创建请求发出后取消，不把迟到的回执当作完成', () async {
    final started = Completer<void>();
    final reply = Completer<http.StreamedResponse>();
    pan.respond = (request) {
      final method = request.url.queryParameters['method'];
      if (method == 'create') {
        started.complete();
        return reply.future;
      }
      return _reply(jsonEncode(pan.replies[method]));
    };
    final pending = expectLater(_upload(api), _error(containsText: '取消'));
    await started.future;
    api.close();
    reply.complete(_reply(jsonEncode(pan.replies['create'])));
    await pending;
    expect(pan.requests, hasLength(4));
  });

  test('响应必须是有限大小的 UTF-8 JSON 对象，错误不得包含原文', () async {
    for (final data in [
      utf8.encode('<html>synthetic $_token</html>'),
      [0xff],
      utf8.encode('[{"uk":1}]'),
      utf8.encode('null'),
      utf8.encode(' {"uk":1}'),
      utf8.encode('{"errno":0,"uk":1}${' ' * (256 * 1024)}'),
    ]) {
      pan.respond = (_) => http.StreamedResponse(Stream.value(data), 200);
      await expectLater(api.user(_token), _error());
    }
  });

  test('TLS、连接、读取错误及其他异常全部转换为脱敏中文提示', () async {
    const details = 'https://synthetic.example/$_token 样例用户';
    for (final error in [
      HandshakeException(details),
      SocketException(details),
      http.ClientException(details),
      StateError(details),
    ]) {
      pan.respond = (_) => throw error;
      await expectLater(api.user(_token), _error());
    }
    pan.respond = (_) =>
        http.StreamedResponse(Stream.error(http.ClientException(details)), 200);
    await expectLater(_upload(api), _error());
  });

  test('关闭底层连接异常也只抛本地提示，后续关闭仍然安全', () async {
    pan.closeError = http.ClientException('https://synthetic.example/$_token');
    expect(api.close, _error());
    api.close();
    expect(pan.closeCount, 1);
    await expectLater(api.user(_token), _error(containsText: '取消'));
    expect(pan.requests, isEmpty);
  });

  test('关闭后即使预创建响应迟到，也不能继续定位或再次请求', () async {
    final started = Completer<void>();
    final reply = Completer<http.StreamedResponse>();
    pan.respond = (_) {
      started.complete();
      return reply.future;
    };
    final result = expectLater(_upload(api), _error(containsText: '取消'));
    await started.future;
    api.close();
    api.close();
    pan.respond = null;
    reply.complete(_reply(jsonEncode(pan.replies['precreate'])));
    await result;
    await expectLater(api.user(_token), _error(containsText: '取消'));
    await expectLater(_upload(api), _error(containsText: '取消'));
    expect(pan.closeCount, 1);
    expect(pan.requests, hasLength(1));
  });

  test('取消可立即停止等待中的响应流，并解除订阅', () async {
    final started = Completer<void>();
    final stream = StreamController<List<int>>(onListen: started.complete);
    pan.respond = (_) => http.StreamedResponse(stream.stream, 200);
    final result = expectLater(
      api.user(_token).timeout(const Duration(seconds: 1)),
      _error(containsText: '取消'),
    );
    await started.future;
    api.close();
    await result;
    expect(stream.hasListener, isFalse);
    await stream.close();
  });

  for (final delayedBody in [false, true]) {
    test('${delayedBody ? '响应流' : '连接'}超时会关闭客户端并阻止后续请求', () async {
      api.close();
      pan = _Pan();
      api = BaiduApi(client: pan, timeout: const Duration(milliseconds: 30));
      final reply = Completer<http.StreamedResponse>();
      final stream = StreamController<List<int>>();
      if (delayedBody) {
        reply.complete(http.StreamedResponse(stream.stream, 200));
        stream.add(utf8.encode('{'));
      }
      pan.respond = (_) => reply.future;
      await expectLater(
        _upload(api).timeout(const Duration(seconds: 1)),
        _error(containsText: '超时'),
      );
      if (!delayedBody) {
        reply.complete(_reply(jsonEncode(pan.replies['precreate'])));
      }
      await Future<void>.delayed(Duration.zero);
      expect(stream.hasListener, isFalse);
      if (delayedBody) await stream.close();
      expect(pan.closeCount, 1);
      expect(pan.requests, hasLength(1));
    });
  }

  test('空待传列表上传第 0 片，中文路径只编码一次，全程禁用覆盖和重定向', () async {
    pan.replies['precreate']!['block_list'] = [];
    expect(await _upload(api), '9876543210123456');
    expect(pan.requests.map((r) => r.method), ['POST', 'GET', 'POST', 'POST']);
    for (final request in pan.requests) {
      expect(request.followRedirects, isFalse);
      expect(request.url.scheme, 'https');
      expect(request.url.queryParameters['access_token'], _token);
    }
    final fields = {
      'path': _path,
      'size': '${_part.length}',
      'isdir': '0',
      'block_list': jsonEncode([_checksum]),
      'rtype': '0',
    };
    for (final request in [pan.requests.first, pan.requests.last]) {
      final precreate = request == pan.requests.first;
      expect(request.url.host, 'pan.baidu.com');
      expect(request.url.path, '/rest/2.0/xpan/file');
      expect(
        request.url.queryParameters['method'],
        precreate ? 'precreate' : 'create',
      );
      expect((request as http.Request).bodyFields, {
        ...fields,
        if (precreate) 'autoinit': '1' else 'uploadid': _uploadId,
      });
    }
    final session = {
      'access_token': _token,
      'path': _path,
      'uploadid': _uploadId,
    };
    final locate = pan.requests[1].url;
    expect(locate.host, 'd.pcs.baidu.com');
    expect(locate.path, '/rest/2.0/pcs/file');
    expect(locate.queryParameters, {
      ...session,
      'method': 'locateupload',
      'appid': '250528',
      'upload_version': '2.0',
    });
    final upload = pan.requests[2] as http.MultipartRequest;
    expect(upload.url.host, _host);
    expect(upload.url.path, '/rest/2.0/pcs/superfile2');
    expect(upload.url.queryParameters, {
      ...session,
      'method': 'upload',
      'type': 'tmpfile',
      'partseq': '0',
    });
    final body = latin1.decode(await upload.finalize().toBytes());
    expect(
      upload.headers['content-type'],
      startsWith('multipart/form-data; boundary='),
    );
    expect(body, contains('name="file"'));
    expect(body, contains('\r\n\r\n${latin1.decode(_part)}\r\n--'));
  });

  test('仅从返回列表选择有效的 HTTPS 百度 PCS 子域', () async {
    pan.replies['locateupload']!['servers'] = [
      {'server': 'https://invalid.example'},
      {'server': 'https://$_host:443/'},
    ];
    expect(await _upload(api), '9876543210123456');
    expect(pan.requests[2].url.host, _host);
  });

  test('没有可信上传地址则停在定位步骤，拒绝域名伪装及多余 URI 组件', () async {
    pan.replies['locateupload']!['servers'] = [
      for (final server in [
        'http://$_host',
        'https://pcs.baidu.com',
        'https://fakepcs.baidu.com',
        'https://$_host.example',
        'https://a..pcs.baidu.com',
        'https://a@$_host',
        'https://$_host@invalid.example',
        'https://$_host:8443',
        'https://$_host/path',
        'https://$_host/../',
        'https://$_host?url=other',
        'https://$_host#tail',
      ])
        {'server': server},
    ];
    await expectLater(_upload(api), throwsA(isA<BaiduError>()));
    expect(pan.requests, hasLength(2));
  });

  test('连续上传时逐片核对，后一片返回前一片的摘要就停止合并', () async {
    final bytes = Uint8List(_partSize + _part.length)..setAll(_partSize, _part);
    pan.replies['precreate']!['block_list'] = [0, 1];
    pan.replies['upload']!['md5'] = _zeroPartChecksum;
    await expectLater(_upload(api, bytes: bytes), _error(containsText: '分片'));
    expect(pan.requests.skip(2).map((r) => r.url.queryParameters['partseq']), [
      '0',
      '1',
    ]);
    final parts = pan.requests.whereType<http.MultipartRequest>();
    expect(parts.map((r) => r.files.single.length), [_partSize, _part.length]);
  });

  test('跨 4 MiB 只传指定的尾片，预创建与合并始终使用原序完整摘要', () async {
    final bytes = Uint8List(_partSize + _part.length)..setAll(_partSize, _part);
    pan.replies['precreate']!['block_list'] = [1];
    pan.replies['create']!['size'] = bytes.length;

    expect(await _upload(api, bytes: bytes), '9876543210123456');
    expect(pan.requests.map((r) => r.url.queryParameters['method']), [
      'precreate',
      'locateupload',
      'upload',
      'create',
    ]);
    for (final request in [pan.requests.first, pan.requests.last]) {
      final fields = (request as http.Request).bodyFields;
      expect(jsonDecode(fields['block_list']!), [_zeroPartChecksum, _checksum]);
      expect(fields['size'], '${bytes.length}');
    }
    final upload = pan.requests[2] as http.MultipartRequest;
    expect(upload.url.queryParameters['partseq'], '1');
    expect(upload.files.single.field, 'file');
    expect(await upload.files.single.finalize().toBytes(), _part);
  });
}
