// 仅用于明确需要百度登录的 Android 构建。离线版本仍用常规 Flutter 命令。
import 'dart:convert';
import 'dart:io';

import 'package:shunshou_ledger/domain/baidu.dart';
import 'package:xml/xml.dart';

/// 复用客户端解析规则。只接收三项公开信息，错误不回显配置值或 JSON 原文。
BaiduConfig publicConfig(String json) {
  const invalid = FormatException('请检查百度公开配置，只填写 AppKey、应用名称和回调域名。');
  final Object? fields;
  try {
    final keys = <String>{};
    // Reviver 会逐个收到 JSON 属性，先拒绝重复键，再使用解码后的映射。
    fields = jsonDecode(
      json,
      reviver: (key, value) {
        if (key is String && !keys.add(key)) throw invalid;
        return value;
      },
    );
  } on FormatException {
    throw invalid;
  }
  if (fields
      case {
        'BAIDU_APP_KEY': String key,
        'BAIDU_APP_NAME': String name,
        'BAIDU_REDIRECT_HOST': String host,
      }
      when fields.length == 3) {
    final config = BaiduConfig.parse(key, name, host);
    if (config == null) throw invalid;
    if (key == 'YOUR_PUBLIC_APP_KEY' ||
        name == 'YOUR_REGISTERED_APP_NAME' ||
        RegExp(
          r'(^|\.)(example\.(com|net|org)|example|invalid|test|localhost)$',
        ).hasMatch(host)) {
      throw const FormatException('请将示例值替换为已登记的百度应用信息和受控域名。');
    }
    return config;
  }
  throw invalid;
}

/// 只检查主 Activity 的同一条回调规则，不能将浏览器可见性查询当成授权入口。
bool hasBaiduCallback(List<int> bytes, String host) {
  final XmlElement root;
  try {
    root = XmlDocument.parse(utf8.decode(bytes)).rootElement;
  } on FormatException {
    return false;
  }
  String? attribute(XmlElement node, String name) => node.getAttribute(
    name,
    namespaceUri: 'http://schemas.android.com/apk/res/android',
  );
  bool accessible(XmlElement node) =>
      (attribute(node, 'enabled') ?? 'true') == 'true' &&
      attribute(node, 'permission') == null;
  bool browserView(XmlElement filter) {
    final categories = filter
        .findElements('category')
        .map((node) => attribute(node, 'name'));
    return filter
            .findElements('action')
            .any(
              (node) => attribute(node, 'name') == 'android.intent.action.VIEW',
            ) &&
        categories.contains('android.intent.category.DEFAULT') &&
        categories.contains('android.intent.category.BROWSABLE');
  }

  final application = root.findElements('application').singleOrNull;
  if (root.name.local != 'manifest' ||
      application == null ||
      !accessible(application)) {
    return false;
  }
  final main = application
      .findElements('activity')
      .where(
        (node) =>
            attribute(node, 'name') ==
            'com.shunshou.shunshou_ledger.MainActivity',
      )
      .singleOrNull;
  if (main == null ||
      !accessible(main) ||
      attribute(main, 'exported') != 'true' ||
      !const {'singleTask', '2'}.contains(attribute(main, 'launchMode')) ||
      !main
          .findElements('meta-data')
          .any(
            (item) =>
                attribute(item, 'name') == 'BaiduRedirectHost' &&
                attribute(item, 'value') == host,
          )) {
    return false;
  }
  // 此域名专供回跳。过滤器校验不模拟 Android 的优先级，也不取代运行时域名验证。
  final competing = application.childElements
      .where(
        (node) =>
            node != main &&
            const {'activity', 'activity-alias'}.contains(node.name.local) &&
            attribute(node, 'enabled') != 'false' &&
            attribute(node, 'exported') != 'false',
      )
      .expand((node) => node.findElements('intent-filter'))
      .where(browserView)
      .any((filter) {
        final data = filter.findElements('data');
        if (!data.any((node) => attribute(node, 'scheme') == 'https')) {
          return false;
        }
        final domains = data.map((node) => attribute(node, 'host')).nonNulls;
        return domains.isEmpty ||
            domains.any(
              (domain) =>
                  domain == host ||
                  (domain.startsWith('*') &&
                      host.endsWith(domain.substring(1))),
            );
      });
  if (competing) return false;

  return main.findElements('intent-filter').any((filter) {
    final data = filter.findElements('data').singleOrNull;
    return attribute(filter, 'autoVerify') == 'true' &&
        browserView(filter) &&
        // 只允许精确的 HTTPS 地址，不接受额外端口、MIME 类型或路径规则。
        filter.getElement('uri-relative-filter-group') == null &&
        data != null &&
        data.attributes.length == 3 &&
        attribute(data, 'scheme') == 'https' &&
        attribute(data, 'host') == host &&
        attribute(data, 'path') == '/oauth/baidu';
  });
}

String _analyzer() {
  final name = Platform.isWindows ? 'apkanalyzer.bat' : 'apkanalyzer';
  for (final variable in ['ANDROID_HOME', 'ANDROID_SDK_ROOT']) {
    final sdk = Platform.environment[variable];
    if (sdk == null || sdk.trim().isEmpty) continue;
    final tool = File('$sdk/cmdline-tools/latest/bin/$name');
    if (tool.existsSync()) return tool.path;
  }
  return name; // 也支持将具体版本的 cmdline-tools/bin 加入 PATH。
}

/// 从项目根或隔离的验收副本运行，不上传任何文件，也不安装到设备。
Future<void> main(List<String> args) async {
  if (args.length > 1) {
    stderr.writeln('用法：dart run tool/build_baidu_apk.dart [公开配置.json]');
    exitCode = 2;
    return;
  }
  final source = File(args.firstOrNull ?? 'baidu-public.local.json');
  final BaiduConfig config;
  try {
    config = publicConfig(source.readAsStringSync());
  } on FileSystemException {
    stderr.writeln('找不到或无法读取百度公开配置，请参见 docs/网盘直传接入.md。未开始打包。');
    exitCode = 2;
    return;
  } on FormatException catch (e) {
    stderr.writeln(e.message);
    exitCode = 2;
    return;
  }

  // 只把已核验的字段交给 Flutter，避免把配置值、中文或特殊字符交给 shell 解析。
  final temp = (Directory('build')..createSync()).createTempSync('baidu-');
  try {
    final defines = File('${temp.path}/public.json')
      ..writeAsStringSync(
        jsonEncode({
          'BAIDU_APP_KEY': config.appKey,
          'BAIDU_APP_NAME': config.appName,
          'BAIDU_REDIRECT_HOST': config.redirect.host,
        }),
      );
    final build = await Process.start(
      'flutter',
      [
        'build',
        'apk',
        '--release',
        '--no-pub',
        '--dart-define-from-file=${defines.path}',
      ],
      mode: ProcessStartMode.inheritStdio,
      runInShell: Platform.isWindows,
    );
    exitCode = await build.exitCode;
    if (exitCode != 0) return;
    const apk = 'build/app/outputs/flutter-apk/app-release.apk';
    final manifest = await Process.run(
      _analyzer(),
      ['manifest', 'print', apk],
      stdoutEncoding: null,
      stderrEncoding: null,
      runInShell: Platform.isWindows,
    );
    if (manifest.exitCode != 0 ||
        !hasBaiduCallback(manifest.stdout as List<int>, config.redirect.host)) {
      stderr.writeln('百度回调清单验证失败，请勿发布此 APK。');
      exitCode = 1;
      return;
    }
    stdout.writeln('百度登录配置和 APK 回调清单已核对。发布前仍须验证域名关联和实际授权。');
  } on ProcessException {
    stderr.writeln('无法执行 Flutter 或 apkanalyzer，请检查 Android SDK 和命令行工具。');
    exitCode = 1;
  } finally {
    temp.deleteSync(recursive: true);
  }
}
