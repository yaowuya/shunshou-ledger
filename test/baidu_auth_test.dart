import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/data/platform/baidu_auth.dart';
import 'package:shunshou_ledger/data/remote/baidu_vault.dart';
import 'package:shunshou_ledger/domain/baidu.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final config = BaiduConfig.parse('publicKey', '合成账本', 'login.example.org')!;
  const channel = MethodChannel('shunshou/baidu');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final now = DateTime.utc(2026, 12, 27);
  const fragment =
      'access_token=fixture-only&expires_in=500&scope=basic+netdisk';
  BaiduAuth makeAuth() => BaiduAuth(clock: () => now);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('系统授权仅请求公开参数；随机 state 随请求变化，且有效期取自回调', () async {
    final seen = <String>{};
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'cancel') return null;
      expect(call.method, 'authorize');
      final uri = Uri.parse(call.arguments as String);
      final q = uri.queryParameters;
      expect(uri.origin, 'https://openapi.baidu.com');
      expect(uri.path, '/oauth/2.0/authorize');
      expect(q['client_id'], 'publicKey');
      expect(q['scope'], 'basic,netdisk');
      expect(q['response_type'], 'token');
      expect(q['display'], 'mobile');
      expect(q['redirect_uri'], config.redirect.toString());
      expect(q.containsKey('client_secret'), isFalse);
      expect(q['state']!.length, greaterThanOrEqualTo(32));
      expect(seen.add(q['state']!), isTrue);
      return '${config.redirect}#$fragment&state=${q['state']}';
    });
    final auth = makeAuth();
    for (var i = 0; i < 2; i++) {
      final token = (await auth.authorize(config))!;
      expect(token.value, 'fixture-only');
      expect(token.expiresAt, now.add(const Duration(seconds: 500)));
      expect(token.toString(), isNot(contains('fixture-only')));
    }
  });

  test('拒绝其他回调、查询串凭据、错配/重复值、无网盘授权或无有效期限，不泄露原文', () async {
    for (final raw in [
      'https://attacker.invalid/oauth/baidu#$fragment&state=STATE',
      '${config.redirect}/extra#$fragment&state=STATE',
      '${config.redirect}?$fragment&state=STATE',
      '${config.redirect}?x=1#$fragment&state=STATE',
      '${config.redirect}#$fragment&state=incorrect',
      '${config.redirect}#$fragment&state=STATE&state=STATE',
      '${config.redirect}#$fragment&state=STATE&access_token=two',
      '${config.redirect}#$fragment&state=STATE&error=invalid_request',
      '${config.redirect}#${fragment.replaceAll('netdisk', 'email')}&state=STATE',
      '${config.redirect}#${fragment.replaceAll('500', '0')}&state=STATE',
      '${config.redirect}#${fragment.replaceAll('500', '1.5')}&state=STATE',
      '${config.redirect}#${fragment.replaceAll('fixture-only', 'a%0Db')}&state=STATE',
      'invalid uri',
    ]) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'cancel') return null;
        return raw.replaceAll(
          'STATE',
          Uri.parse(call.arguments as String).queryParameters['state']!,
        );
      });
      await expectLater(
        makeAuth().authorize(config),
        throwsA(
          isA<BaiduError>().having(
            (e) => e.message,
            'safe',
            isNot(contains('fixture-only')),
          ),
        ),
      );
    }
  });

  test('浏览器超时后即使收到同一个 state 的成功回调也拒绝', () async {
    var time = now;
    final auth = BaiduAuth(clock: () => time);
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'cancel') return null;
      final link = Uri.parse(call.arguments as String);
      final state = link.queryParameters['state']!;
      time = time.add(const Duration(minutes: 5));
      return '${config.redirect}#$fragment&state=$state';
    });
    await expectLater(
      auth.authorize(config),
      throwsA(isA<BaiduError>().having((e) => e.message, '超时', contains('超时'))),
    );
  });

  test('放弃绑定和授权拒绝都不保存，过期回调不能复用', () async {
    final auth = makeAuth();
    final pending = Completer<String?>();
    var previous = '';
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'cancel') return null;
      previous = Uri.parse(call.arguments as String).queryParameters['state']!;
      return pending.future;
    });
    final later = auth.authorize(config);
    await Future<void>.delayed(Duration.zero);
    await expectLater(auth.authorize(config), throwsA(isA<BaiduError>()));
    auth.cancel();
    pending.complete('${config.redirect}#$fragment&state=$previous');
    expect(await later, isNull);
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    expect(await auth.authorize(config), isNull);
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => '${config.redirect}#$fragment&state=$previous',
    );
    await expectLater(auth.authorize(config), throwsA(isA<BaiduError>()));
    messenger.setMockMethodCallHandler(
      channel,
      (call) async =>
          '${config.redirect}#error=access_denied&state=${Uri.parse(call.arguments as String).queryParameters['state']}',
    );
    expect(await auth.authorize(config), isNull);
  });

  test('安全存储损坏时不把丢失的授权内容出现在异常中', () async {
    final vault = BaiduVault(config);
    await vault.save(
      'one',
      BaiduConnection(
        BaiduUser('12345', '合成'),
        BaiduToken('fixture-only', now),
      ),
    );
    const storage = FlutterSecureStorage();
    final key = (await storage.readAll()).keys.single;
    await storage.write(key: key, value: 'fixture-only bad json');
    await expectLater(
      vault.read('one'),
      throwsA(
        isA<BaiduError>().having(
          (e) => e.message,
          '脱敏',
          isNot(contains('fixture-only')),
        ),
      ),
    );
  });

  test('Android 无法验证域名时明确说明版本限制', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'cancel') return null;
      throw PlatformException(code: 'requires_android_12');
    });
    await expectLater(
      makeAuth().authorize(config),
      throwsA(
        isA<BaiduError>().having(
          (e) => e.message,
          '说明',
          contains('Android 12'),
        ),
      ),
    );
  });

  test('旧版 iOS 不降低回调安全要求，直传登录给出版本提示', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'cancel') return null;
      throw PlatformException(code: 'requires_ios_17_4');
    });
    await expectLater(
      makeAuth().authorize(config),
      throwsA(
        isA<BaiduError>().having((e) => e.message, '说明', contains('iOS 17.4')),
      ),
    );
  });

  test('安全存储按应用和账本隔离，重启保留有效期、同意和收据，解绑只清指定连接', () async {
    final vault = BaiduVault(config);
    final account = BaiduConnection(
      BaiduUser('123456789', '合成名字'),
      BaiduToken('fixture-only', now.add(const Duration(days: 3))),
      automatic: true,
      lastUpload: '2026-12-27 11:00',
      fileId: '223344',
    );
    await vault.save('one', account);
    await vault.save('two', account);
    final again = (await BaiduVault(config).read('one'))!;
    expect(again.user.uk, account.user.uk);
    expect(again.user.label, account.user.label);
    expect(again.token.value, account.token.value);
    expect(again.token.expiresAt, account.token.expiresAt);
    expect(again.automatic, isTrue);
    expect(again.lastUpload, account.lastUpload);
    expect(again.fileId, '223344');
    final other = BaiduVault(
      BaiduConfig.parse('another', '合成账本', 'login.example.org')!,
    );
    expect(await other.read('one'), isNull);
    await vault.save('one', null);
    expect(await vault.read('one'), isNull);
    expect((await vault.read('two'))!.user.uk, account.user.uk);
  });
  test('只接受已登记的应用目录、公开 AppKey 与受控 HTTPS 回调域名', () {
    BaiduConfig? config({
      String key = 'publicExample',
      String app = '合成账本',
      String host = 'login.example.org',
    }) => BaiduConfig.parse(key, app, host);
    expect(
      config()!.redirect,
      Uri.parse('https://login.example.org/oauth/baidu'),
    );
    for (final value in ['', ' ', 'a&state=other', 'http://example.com']) {
      expect(config(key: value), isNull);
    }
    for (final value in [
      '',
      '..',
      'a/b',
      'a%2fb',
      'a\\b',
      ' b',
      'a\nb',
      'a?b',
    ]) {
      expect(config(app: value), isNull);
    }
    for (final value in [
      '',
      'a',
      'https://login.example.org',
      'a..b',
      'x@a.example',
      'a.example:777',
      'a.example?query',
      '*.example.org',
      'a.example/path',
      '127.0.0.1',
    ]) {
      expect(config(host: value), isNull, reason: value);
    }
  });

  test('用户必须可识别，提示文字不暴露完整账号或换行', () {
    final user = BaiduUser('123456789', '合成用户');
    expect(user.label, contains('6789'));
    expect(user.label, isNot(contains('123456789')));
    expect(user.label, isNot(contains('合成用户')));
    expect(BaiduUser('456789', '坏\n名字').label, isNot(contains('\n')));
    for (final id in ['', '0', 'xx', '1.2', '-1']) {
      expect(() => BaiduUser(id, ''), throwsA(isA<BaiduError>()));
    }
  });
}
