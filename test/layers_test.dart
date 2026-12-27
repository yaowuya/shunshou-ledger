import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('核心代码按职责组织，禁止逆向依赖和页面直接做 IO', () {
    const allowed = {
      'main.dart': {'app'},
      'app': {'app', 'presentation', 'application', 'domain', 'data'},
      'presentation': {'presentation', 'application', 'domain'},
      'application': {'application', 'domain', 'data'},
      'data': {'data', 'domain'},
      'domain': {'domain'},
    };
    final root = Directory('lib').absolute.uri;
    const package = 'package:shunshou_ledger/';
    final problems = <String>[];
    final seen = <String>{};
    final edges = <String, Set<String>>{};
    final directive = RegExp(
      r'''^\s*(?:import|export|part(?:\s+of)?)\s+([^;]+);''',
      multiLine: true,
    );
    final quoted = RegExp(r'''['"]([^'"]+)['"]''');
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final relative = file.absolute.uri.toString().substring(
        root.toString().length,
      );
      final layer = relative.split('/').first;
      seen.add(layer);
      if (!allowed.containsKey(layer)) {
        problems.add('$relative 未归入分层目录');
        continue;
      }
      final code = file.readAsStringSync();
      if (layer == 'presentation' || layer == 'application') {
        final directIO = RegExp(
          r'\b(?:MethodChannel|EventChannel|HttpClient|FilePicker|FlutterSecureStorage)\b|\.(?:readAsBytes|writeAsBytes|readAsString|writeAsString)(?:Sync)?\(',
        );
        if (directIO.hasMatch(code)) problems.add('$relative 直接访问平台或文件');
      }
      final imports = edges[relative] = {};
      for (final statement in directive.allMatches(code)) {
        for (final match in quoted.allMatches(statement[1]!)) {
          final uri = match[1]!;
          if (uri.startsWith(package) || !Uri.parse(uri).hasScheme) {
            final resolved = uri.startsWith(package)
                ? root.resolve(uri.substring(package.length))
                : file.absolute.uri.resolve(uri);
            if (!resolved.toString().startsWith(root.toString())) {
              problems.add('$relative → $uri 越出 lib');
              continue;
            }
            final target = resolved.toString().substring(
              root.toString().length,
            );
            if (!allowed[layer]!.contains(target.split('/').first)) {
              problems.add('$relative → $target');
            }
            imports.add(target);
          } else {
            final pure =
                uri.startsWith('dart:') &&
                !{
                  'dart:ui',
                  'dart:io',
                  'dart:ffi',
                  'dart:html',
                  'dart:isolate',
                }.contains(uri);
            final ok = switch (layer) {
              'domain' =>
                pure ||
                    uri == 'package:characters/characters.dart' ||
                    uri == 'package:csv/csv.dart',
              'presentation' =>
                pure ||
                    uri == 'dart:ui' ||
                    uri.startsWith('package:flutter/') ||
                    uri.startsWith('package:flutter_svg/'),
              'application' =>
                !uri.startsWith('package:') ||
                    uri == 'package:flutter/foundation.dart',
              'data' =>
                !uri.startsWith('package:flutter/material') &&
                    !uri.startsWith('package:flutter/widgets'),
              'main.dart' => false,
              _ => true,
            };
            if (!ok) problems.add('$relative → $uri');
          }
        }
      }
    }
    expect(problems, isEmpty);
    expect(seen, allowed.keys.toSet());
    final visited = <String>{};
    void walk(String path, Set<String> parents) {
      if (parents.contains(path)) {
        fail('循环依赖：${[...parents, path].join(' → ')}');
      }
      if (!visited.add(path)) return;
      expect(edges, contains(path));
      for (final next in edges[path]!) {
        walk(next, {...parents, path});
      }
    }

    walk('main.dart', {});
    expect(visited, edges.keys.toSet(), reason: 'lib 中不应遗留无人引用的实现或转发入口');
  });
}
