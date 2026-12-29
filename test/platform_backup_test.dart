import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/data/remote/webdav_vault.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String read(String path) => File(path).readAsStringSync();

  void inOrder(String source, List<String> markers) {
    var start = 0;
    for (final marker in markers) {
      final index = source.indexOf(marker, start);
      expect(index, isNonNegative, reason: '未按顺序找到 $marker');
      start = index + marker.length;
    }
  }

  test('Android WebDAV 凭据读取失败时抛出原异常，且不允许安全存储自动删除', () async {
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
    await expectLater(
      const WebDavVault().read('test'),
      throwsA(
        isA<PlatformException>().having(
          (e) => e.code,
          'code',
          'synthetic-read-failure',
        ),
      ),
    );
    expect(calls.map((call) => call.method), ['read']);
    final options = calls.single.arguments['options'] as Map;
    expect(options['resetOnError'], 'false');
  });

  test('Android 保留硬件键盘聚焦、另存、通用分享和 WebDAV 权限，不包含百度登录回调配置', () {
    const android = 'android/app/src/main';
    final manifest = read('$android/AndroidManifest.xml');
    final gradle = read('android/app/build.gradle.kts');
    final activity = read(
      '$android/kotlin/com/shunshou/shunshou_ledger/MainActivity.kt',
    );
    final sharePaths = read('$android/res/xml/backup_share_paths.xml');
    final noBaidu = isNot(matches(RegExp('baidu', caseSensitive: false)));

    inOrder(activity, [
      'override fun onCreate(',
      'findViewById<View>(FlutterActivity.FLUTTER_VIEW_ID)?.requestFocus()',
    ]);
    inOrder(activity, [
      'shunshou/backup',
      'call.method == "shareBackup"',
      'call.method != "saveCopy"',
    ]);
    inOrder(activity, [
      'Intent(Intent.ACTION_SEND)',
      'Intent.FLAG_GRANT_READ_URI_PERMISSION',
      'Intent.createChooser(send, "分享账本备份")',
    ]);
    expect(activity, noBaidu);
    expect(
      File('$android/kotlin/com/shunshou/shunshou_ledger/BaiduLogin.kt')
          .existsSync(),
      isFalse,
    );
    expect(manifest, contains('android.permission.INTERNET'));
    expect(manifest, contains('android:launchMode="singleTop"'));
    inOrder(manifest, [
      r'android:authorities="${applicationId}.backup.share"',
      'android:exported="false"',
      'android:grantUriPermissions="true"',
      'android:resource="@xml/backup_share_paths"',
    ]);
    expect(
      sharePaths,
      contains('<cache-path name="backup" path="backup-share/"'),
    );
    expect(manifest, noBaidu);
    expect(manifest, isNot(contains('autoVerify')));
    expect(manifest, isNot(contains('/oauth/baidu')));
    expect(manifest, isNot(contains('singleTask')));
    expect(gradle, noBaidu);
  });

  test('iOS 三种构建直接使用基础钥匙串权限和场景代理，不包含百度登录配置', () {
    final noBaidu = isNot(matches(RegExp('baidu', caseSensitive: false)));
    final project = read('ios/Runner.xcodeproj/project.pbxproj');
    expect(
      'CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;'.allMatches(
        project,
      ),
      hasLength(3),
    );
    expect(project, noBaidu);
    for (final mode in ['Debug', 'Release']) {
      final config = read('ios/Flutter/$mode.xcconfig');
      expect(config, contains('#include "Generated.xcconfig"'));
      expect(config, noBaidu);
    }
    final standard = read('ios/Runner/Runner.entitlements');
    inOrder(standard, [
      'keychain-access-groups',
      r'$(AppIdentifierPrefix)$(PRODUCT_BUNDLE_IDENTIFIER)',
    ]);
    expect(standard, isNot(contains('associated-domains')));
    expect(File('ios/Runner/RunnerBaidu.entitlements').existsSync(), isFalse);
    final appDelegate = read('ios/Runner/AppDelegate.swift');
    final sceneDelegate = read('ios/Runner/SceneDelegate.swift');
    final plist = read('ios/Runner/Info.plist');
    expect(appDelegate, contains('shunshou/backup'));
    expect(appDelegate + sceneDelegate + plist, noBaidu);
    expect(sceneDelegate, contains('FlutterSceneDelegate'));
    inOrder(plist, [
      '<key>UIApplicationSceneManifest</key>',
      '<key>UISceneDelegateClassName</key>',
      r'<string>$(PRODUCT_MODULE_NAME).SceneDelegate</string>',
    ]);
    expect(plist, isNot(contains('CFBundleURLSchemes')));
    expect(plist, isNot(contains('FlutterDeepLinkingEnabled')));
  });
}
