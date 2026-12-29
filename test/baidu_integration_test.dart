import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shunshou_ledger/application/backup_controller.dart';
import 'package:shunshou_ledger/application/baidu_backup.dart';
import 'package:shunshou_ledger/data/remote/baidu_api.dart';
import 'package:shunshou_ledger/domain/backup.dart';
import 'package:shunshou_ledger/domain/baidu.dart';
import 'package:shunshou_ledger/domain/ledger.dart';

// Only the OS, network transport and secure store are replaced. No external connections.
class _Drive extends http.BaseClient {
  final sent = <String, Uint8List>{};
  final steps = <String>[];
  String? path;
  Uint8List? pending;
  String? digest;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final q = request.url.queryParameters;
    final method = q['method']!;
    steps.add(method);
    expect(q['access_token'], 'temporary-synthetic');
    expect(request.followRedirects, isFalse);
    expect(request.url.scheme, 'https');
    expect(request.headers.containsKey('Cookie'), isFalse);
    Map<String, Object> result;
    switch (method) {
      case 'uinfo':
        result = {'errno': 0, 'uk': 43219876, 'netdisk_name': '合成账号'};
      case 'precreate':
        final f = (request as http.Request).bodyFields;
        path = f['path']!;
        digest = (jsonDecode(f['block_list']!) as List).single as String;
        expect(path, matches(RegExp(r'^/apps/合成直传/[^/]+\.json$')));
        expect(f['rtype'], '0');
        result = {
          'errno': 0,
          'path': path!,
          'block_list': [0],
          'uploadid': 'fixture-id',
        };
      case 'locateupload':
        expect(q['path'], path);
        result = {
          'error_code': 0,
          'servers': [
            {'server': 'https://c3.pcs.baidu.com'},
          ],
        };
      case 'upload':
        expect(request.url.host, 'c3.pcs.baidu.com');
        expect(q['path'], path);
        final file = (request as http.MultipartRequest).files.single;
        pending = await file.finalize().toBytes();
        expect(md5.convert(pending!).toString(), digest);
        result = {'md5': digest!};
      case 'create':
        final f = (request as http.Request).bodyFields;
        expect(f['path'], path);
        expect(f['size'], '${pending!.length}');
        expect(sent.containsKey(path), isFalse);
        sent[path!] = pending!;
        result = {
          'errno': 0,
          'fs_id': 91000 + sent.length,
          'size': pending!.length,
          'path': path!,
          'isdir': 0,
        };
      default:
        throw StateError('不是本次备份需要的操作');
    }
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(result))),
      200,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('官方简化授权回调 → 核对账号 → 上传最新账本 → 完成回执 → 重启日备份 → 文件恢复', () async {
    Catalog.load(File('assets/categories.json').readAsStringSync());
    final dir = await Directory.systemTemp.createTemp('baidu-synthetic-');
    addTearDown(() => dir.delete(recursive: true));
    FlutterSecureStorage.setMockInitialValues({});
    final config = BaiduConfig.parse(
      'publicTest',
      '合成直传',
      'login.example.org',
    )!;
    final drive = _Drive();
    final channel =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const auth = MethodChannel('shunshou/baidu');
    var logins = 0;
    channel.setMockMethodCallHandler(auth, (call) async {
      if (call.method == 'cancel') return null;
      expect(call.method, 'authorize');
      final link = Uri.parse(call.arguments as String);
      expect(link.queryParameters['response_type'], 'token');
      logins++;
      return '${config.redirect}#access_token=temporary-synthetic&scope=basic%20netdisk&expires_in=2592000&state=${link.queryParameters['state']}';
    });
    addTearDown(() => channel.setMockMethodCallHandler(auth, null));
    BackupController start() {
      final instance = BackupController(
        dir,
        baidu: BaiduBackups(config, api: () => BaiduApi(client: drive)),
      );
      addTearDown(instance.dispose);
      return instance;
    }

    final app = start();
    final pan = app.baidu!;
    final day = DateTime.now();
    final empty = Book.empty('测试账本');
    final unrelated = Book.empty('其他合成账本');
    final current = empty.copyWith(
      budget: 50000,
      rows: [
        Tx(
          id: 'sample',
          categoryId: 'group0.0',
          income: false,
          date: day,
          cents: 2650,
          note: '合成早餐',
        ),
      ],
    );
    await app.onOpen([empty, unrelated], day);
    expect(drive.steps, isEmpty);
    await pan.bind(current, confirm: (user) async => user.uk == '43219876');
    expect(drive.steps, ['uinfo']);
    expect(pan.status(current).automatic, isFalse);
    expect(pan.status(unrelated).user, isNull);
    expect(drive.sent, isEmpty);
    await pan.uploadNow(current);
    expect(drive.steps, [
      'uinfo',
      'uinfo',
      'precreate',
      'locateupload',
      'upload',
      'create',
    ]);
    expect(pan.status(current).fileId, '91001');
    final json = drive.sent.values.single;
    expect(utf8.decode(json), isNot(contains('temporary-synthetic')));
    final restored = Backup.preview(empty, json).replaced;
    expect(restored.toJson(), current.toJson());
    await pan.setAutomatic(current, true);
    app.suspend();
    final again = start();
    await again.onOpen([current, unrelated], day);
    expect(again.baidu!.status(current).fileId, '91002');
    expect(drive.sent.values.last, Backup.encode(empty, csv: false));
    await again.onOpen([current, unrelated], day);
    expect(drive.sent, hasLength(2));
    expect(drive.sent.keys.toSet(), hasLength(2));
    for (final path in drive.sent.keys) {
      expect(path.split('/').sublist(0, 3), ['', 'apps', config.appName]);
    }
    expect(logins, 1);
  });
}
