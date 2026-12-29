import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../tool/build_baidu_apk.dart' as build;

void main() {
  const settings = {
    'BAIDU_APP_KEY': 'syntheticAppKey',
    'BAIDU_APP_NAME': '合成应用',
    'BAIDU_REDIRECT_HOST': 'login.example.org',
  };

  test('百度版只接受三项公开信息，缺项、误放凭据和文档占位值都不打包', () {
    final valid = {...settings, 'BAIDU_REDIRECT_HOST': 'login.example.cn'};
    final config = build.publicConfig(jsonEncode(valid));
    expect(config.backupDirectory, '我的应用数据/合成应用');
    expect(config.redirect.toString(), 'https://login.example.cn/oauth/baidu');
    for (final bad in [
      for (final field in valid.keys) {...valid}..remove(field),
      {...valid, 'BAIDU_APP_KEY': 'YOUR_PUBLIC_APP_KEY'},
      {...valid, 'BAIDU_APP_NAME': 'YOUR_REGISTERED_APP_NAME'},
      {...valid, 'BAIDU_APP_NAME': '../错误目录'},
      {...valid, 'BAIDU_REDIRECT_HOST': 'https://example.cn/oauth/baidu'},
      {...valid, 'BAIDU_REDIRECT_HOST': 'login.example-'},
      {...valid, 'SecretKey': 'do-not-print'},
      {...valid, 'BAIDU_APP_KEY': 123},
      settings,
      <String>[],
    ]) {
      expect(
        () => build.publicConfig(jsonEncode(bad)),
        throwsA(
          isA<FormatException>().having(
            (e) => e.toString(),
            '错误不能带入原文',
            isNot(contains('do-not-print')),
          ),
        ),
      );
    }
  });

  test('重复的公开配置键不会被当作有效配置', () {
    final encoded = jsonEncode({
      ...settings,
      'BAIDU_REDIRECT_HOST': 'login.example.cn',
    });
    for (final key in ['BAIDU_APP_KEY', r'BAIDU\u005fAPP_KEY']) {
      final duplicate = '{"$key":"do-not-print",${encoded.substring(1)}';
      expect(
        () => build.publicConfig(duplicate),
        throwsA(
          isA<FormatException>().having(
            (e) => e.toString(),
            '不回显重复值',
            isNot(contains('do-not-print')),
          ),
        ),
      );
    }
  });

  test('清单内容损坏时安全拒绝，不回显输入', () {
    for (final bytes in [
      <int>[],
      [0xff, 0xfd],
      utf8.encode('not-xml'),
      utf8.encode('<manifest>do-not-print'),
      utf8.encode('<unexpected/>'),
    ]) {
      expect(build.hasBaiduCallback(bytes, 'login.example.org'), isFalse);
    }
  });

  test('只认可主 Activity 同一个已验证回调过滤器，浏览器查询和其他 Activity 不算', () {
    const filter = '''<intent-filter android:autoVerify="true">
          <action android:name="android.intent.action.VIEW"/>
          <category android:name="android.intent.category.BROWSABLE"/>
          <category android:name="android.intent.category.DEFAULT"/>
          <data android:scheme="https" android:host="login.example.org" android:path="/oauth/baidu"/>
        </intent-filter>''';
    const xml =
        '''<manifest xmlns:android="http://schemas.android.com/apk/res/android">
      <queries><intent><action android:name="android.intent.action.VIEW"/></intent></queries>
      <application>
        <activity android:name="com.shunshou.shunshou_ledger.MainActivity" android:exported="true" android:launchMode="2">
          <meta-data android:name="BaiduRedirectHost" android:value="login.example.org"/>
          $filter
        </activity>
        <activity android:name="OtherActivity" android:exported="false">$filter</activity>
      </application>
    </manifest>''';
    bool enabled(String source) =>
        build.hasBaiduCallback(utf8.encode(source), 'login.example.org');
    expect(enabled(xml), isTrue);
    expect(
      enabled(xml.replaceFirst('launchMode="2"', 'launchMode="singleTask"')),
      isTrue,
    );
    for (final bad in [
      xml.replaceFirst(
        'OtherActivity" android:exported="false"',
        'OtherActivity" android:exported="true"',
      ),
      xml.replaceFirst(
        '</application>',
        '<activity-alias android:name="Alias" android:targetActivity="OtherActivity" android:exported="true">$filter</activity-alias></application>',
      ),
      xml.replaceFirst(
        '</application>',
        '<activity android:name="Generic" android:exported="true">${filter.replaceFirst(' android:host="login.example.org" android:path="/oauth/baidu"', '')}</activity></application>',
      ),
      xml.replaceFirst('android:exported="true"', 'android:exported="false"'),
      xml.replaceFirst('android:exported="true"', ''),
      xml.replaceFirst(
        '<application>',
        '<application android:enabled="false">',
      ),
      xml.replaceFirst('<activity ', '<activity android:enabled="false" '),
      xml.replaceFirst(
        '<activity ',
        '<activity android:permission="private.only" ',
      ),
      xml.replaceFirst(
        '<application>',
        '<application android:permission="private.only">',
      ),
      xml.replaceFirst('<data ', '<data android:port="9443" '),
      xml.replaceFirst('<data ', '<data android:mimeType="text/plain" '),
      xml.replaceFirst('<data ', '<data android:pathPrefix="/oauth/" '),
      xml.replaceFirst('<data ', '<data android:scheme="https"/><data '),
      xml.replaceFirst(
        '<data ',
        '<uri-relative-filter-group android:allow="false"/><data ',
      ),
      xml.replaceFirst(filter, ''),
      xml.replaceFirst('android:launchMode="2"', 'android:launchMode="1"'),
      xml.replaceFirst(
        'android:autoVerify="true"',
        'android:autoVerify="false"',
      ),
      xml.replaceFirst(
        'android:value="login.example.org"',
        'android:value="disabled.invalid"',
      ),
      xml.replaceFirst(
        'android:host="login.example.org"',
        'android:host="other.example.org"',
      ),
      xml.replaceFirst('android:scheme="https"', 'android:scheme="http"'),
      xml.replaceFirst('/oauth/baidu', '/other'),
      xml.replaceFirst('android.intent.category.BROWSABLE', 'wrong'),
      xml.replaceFirst(
        filter,
        filter.replaceFirst('android.intent.action.VIEW', 'BAIDU_DISABLED'),
      ),
      xml.replaceFirst(
        '<data',
        '</intent-filter><intent-filter android:autoVerify="true"><data',
      ),
    ]) {
      expect(enabled(bad), isFalse);
    }
  });
}
