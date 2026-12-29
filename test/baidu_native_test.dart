import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/data/remote/baidu_vault.dart';
import 'package:shunshou_ledger/data/remote/webdav_vault.dart';
import 'package:shunshou_ledger/domain/baidu.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Android 网盘凭据读取失败时不允许安全存储自动删除', () async {
    const channel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
    });
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      throw PlatformException(code: 'synthetic-read-failure');
    });
    final config = BaiduConfig.parse(
      'fixtureKey',
      '合成备份',
      'login.example.org',
    )!;
    await expectLater(
      BaiduVault(config).read('test'),
      throwsA(isA<PlatformException>()),
    );
    await expectLater(
      const WebDavVault().read('test'),
      throwsA(isA<PlatformException>()),
    );
    expect(calls.map((call) => call.method), ['read', 'read']);
    for (final call in calls) {
      final options = call.arguments['options'] as Map;
      expect(options['resetOnError'], 'false');
    }
  });

  String read(String path) => File(path).readAsStringSync();
  const android = 'android/app/src/main';
  const kotlin = '$android/kotlin/com/shunshou/shunshou_ledger';
  final manifest = read('$android/AndroidManifest.xml');
  final gradle = read('android/app/build.gradle.kts');
  final activity = read('$kotlin/MainActivity.kt');
  final login = read('$kotlin/BaiduLogin.kt');
  final scene = read('ios/Runner/SceneDelegate.swift');
  final plist = read('ios/Runner/Info.plist');

  void inOrder(String source, List<String> markers) {
    var start = 0;
    for (final marker in markers) {
      final index = source.indexOf(marker, start);
      expect(index, isNonNegative, reason: '未按顺序找到 $marker');
      start = index + marker.length;
    }
  }

  test('两端只用系统浏览器，授权通道不带开发者密钥、不记录回调', () {
    for (final code in [read('ios/Runner/AppDelegate.swift') + scene, login]) {
      expect(code, contains('shunshou/baidu'));
      expect(code, contains('openapi.baidu.com'));
      expect(code, contains('/oauth/baidu'));
      expect(code, isNot(contains('WebView(')));
      expect(code, isNot(contains('client_secret')));
      expect(code, isNot(matches(RegExp(r'\b(Log\.|NSLog\(|print\()'))));
    }
    expect(scene, isNot(contains('UIApplication.shared.open(')));
    expect(scene, contains('ASWebAuthenticationSession('));
    expect(scene, contains('.https(host: host, path: "/oauth/baidu")'));
    expect(scene, contains('requires_ios_17_4'));
    expect(scene, contains('BaiduEntitlementsSuffix'));
    expect(plist, contains(r'$(BAIDU_ENTITLEMENTS_SUFFIX)'));
  });

  test('Android 分享备份使用通用系统选择器，不指定网盘客户端', () {
    inOrder(activity, [
      'Intent(Intent.ACTION_SEND)',
      'Intent.FLAG_GRANT_READ_URI_PERMISSION',
      'Intent.createChooser(send, "分享账本备份")',
    ]);
  });

  test('Android 仅允许系统默认的通用 HTTPS 浏览器接收授权参数', () {
    inOrder(manifest, [
      '<queries>',
      'android.intent.action.VIEW',
      'android:scheme="https"',
    ]);
    inOrder(login, [
      'https://example.invalid/',
      'PackageManager.MATCH_DEFAULT_ONLY',
      'PackageManager.GET_RESOLVED_FILTER',
      'resolveActivity(',
      'queryIntentActivities(',
      'hasDataScheme("https")',
      'countDataAuthorities() == 0',
      'countDataPaths() == 0',
      'countDataSchemeSpecificParts() == 0',
    ]);
    inOrder(login, [
      'requireNotNull(defaultBrowser())',
      '.setComponent(',
      'activity.startActivity(',
    ]);
    expect('activity.startActivity('.allMatches(login), hasLength(1));
    expect(login, isNot(contains('handleAllWebDataURI')));
  });

  test('Android 12 以下明确拒绝，域名未验证或回调默认处理器不匹配时禁止授权', () {
    inOrder(login, [
      'Build.VERSION.SDK_INT < Build.VERSION_CODES.S',
      'result.error("requires_android_12"',
      'return',
      'verified(redirect)',
      'activity.startActivity(',
    ]);
    inOrder(login, [
      'fun verified(',
      'resolveActivity(',
      'activity.packageName',
      'activity.javaClass.name',
      'isLinkHandlingAllowed',
      'DomainVerificationUserState.DOMAIN_STATE_VERIFIED',
    ]);
    expect(login, isNot(contains('DOMAIN_STATE_SELECTED')));
  });

  test('Android 仅为完整有效的公开配置启用主 Activity 的精确 HTTPS 回调', () {
    inOrder(gradle, [
      'host.length <= 253',
      '[a-z0-9-]{0,61}[a-z0-9]',
      '[a-zA-Z0-9_-]{1,128}',
      'name.trim()',
      'toByteArray(Charsets.UTF_8).size <= 255',
      r'\p{Cc}\p{Cf}',
    ]);
    expect(gradle, contains('if (enabled) "singleTask" else "singleTop"'));
    expect(gradle, contains('if (enabled) "android.intent.action.VIEW" else'));
    final main = manifest
        .split(RegExp(r'<activity\s'))
        .last
        .split('</activity>')
        .first;
    inOrder(main, [
      'android:name=".MainActivity"',
      r'android:launchMode="${baiduLaunchMode}"',
      r'android:autoVerify="${baiduEnabled}"',
      r'android:name="${baiduLinkAction}"',
      r'android:scheme="https" android:host="${baiduHost}" android:path="/oauth/baidu"',
    ]);
    expect(manifest, isNot(contains('<activity-alias')));
    expect(manifest, isNot(contains('android:scheme="http"')));
    inOrder(activity, ['onCreate(', 'intent.data = null', 'super.onCreate(']);
    inOrder(activity, [
      'onNewIntent(',
      'intent.data = null',
      'baidu.receive(',
      'return',
      'super.onNewIntent(',
    ]);
  });

  test('Android 只取回调域名与路径，等待期间失去系统验证时不再接受返回值', () {
    inOrder(activity, [
      'onCreate(',
      'baidu.isCallback(intent.data)',
      'intent.data = null',
      'onNewIntent(',
      'baidu.isCallback(intent.data)',
      'intent.action == Intent.ACTION_VIEW',
      'baidu.receive(',
    ]);
    inOrder(login, [
      'fun isCallback(',
      'host.equals(uri.host',
      'uri.path == "/oauth/baidu"',
      'fun receive(',
      '!= request.state) return',
      'if (!verified(Uri.parse(request.redirect))) return',
      'request.callback = value',
    ]);
  });

  test('Android 只接收一次与当前请求匹配的唯一 state，放弃也检查原状态', () {
    expect(login, contains('pending?.state == call.arguments'));
    inOrder(login, [
      'fun receive(',
      'request.callback != null',
      'request.redirect + "#"',
      "Uri.decode(it.substringBefore('=')) == \"state\"",
      'singleOrNull() ?: return',
      '!= request.state) return',
      'request.callback = value',
      'pending = null',
      'request.result.success(link)',
    ]);
  });

  test('iOS 只接收一次与当前请求匹配的唯一 state，放弃也检查原状态', () {
    expect(scene, contains('current.state == state'));
    inOrder(scene, [
      'func receive(',
      'request.callback == nil',
      'request.redirect + "#"',
      '.queryItems',
      r'filter({ $0.name == "state" })',
      'states.count == 1',
      'states[0].value == request.state',
      'pending?.callback = link',
      'clearSession()',
      'request.result(link)',
    ]);
  });

  test('iOS 冷启动与运行中都清除授权链接，其他网页仍交给父类', () {
    inOrder(scene, [
      'NSUserActivityTypeBrowsingWeb',
      'isCallback(url)',
      'activity.webpageURL = nil',
      'connectionOptions.userActivities',
      'super.scene(scene, willConnectTo:',
      'continue userActivity:',
      'if handleBaidu(userActivity) { return }',
      'super.scene(scene, continue: userActivity)',
    ]);
    inOrder(scene, [
      'func isCallback(',
      'url.host',
      'url.path == "/oauth/baidu"',
    ]);
    inOrder(plist, ['<key>FlutterDeepLinkingEnabled</key>', '<false/>']);
    expect(plist, contains(r'$(BAIDU_REDIRECT_HOST)'));
    expect(plist, isNot(contains('CFBundleURLSchemes')));
  });

  test('iOS 三种构建默认保留钥匙串，百度可选配置只追加关联域名', () {
    final project = read('ios/Runner.xcodeproj/project.pbxproj');
    expect(
      r'CODE_SIGN_ENTITLEMENTS = "Runner/Runner$(BAIDU_ENTITLEMENTS_SUFFIX).entitlements";'
          .allMatches(project),
      hasLength(3),
    );
    for (final mode in ['Debug', 'Release']) {
      inOrder(read('ios/Flutter/$mode.xcconfig'), [
        '#include "Generated.xcconfig"',
        '#include? ".generated/Baidu.xcconfig"',
      ]);
    }
    final standard = read('ios/Runner/Runner.entitlements');
    final baidu = read('ios/Runner/RunnerBaidu.entitlements');
    for (final entitlements in [standard, baidu]) {
      inOrder(entitlements, [
        'keychain-access-groups',
        r'$(AppIdentifierPrefix)$(PRODUCT_BUNDLE_IDENTIFIER)',
      ]);
    }
    expect(standard, isNot(contains('associated-domains')));
    expect(baidu, contains(r'applinks:$(BAIDU_REDIRECT_HOST)'));
  });
}
