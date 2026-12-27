import 'dart:io';

import 'package:flutter/foundation.dart';

enum Appearance { system, cartoon }

/// 应用级偏好，不进入账本、迁移版本或导出快照。只保存选择，不保存手机当前亮度。
class AppearancePreference extends ChangeNotifier
    implements ValueListenable<Appearance> {
  AppearancePreference.memory() : _file = null;
  AppearancePreference._(this._file);

  final File? _file;
  Appearance _value = Appearance.system;
  Future<void> _pending = Future.value();

  @override
  Appearance get value => _value;

  static Future<AppearancePreference> open(Directory directory) async {
    final file = File('${directory.path}/appearance.txt');
    final preference = AppearancePreference._(file);
    try {
      if (await file.exists() &&
          await file.readAsString() == Appearance.cartoon.name) {
        preference._value = Appearance.cartoon;
      }
    } on FileSystemException {
      // 外观设置不可读时仍可以跟随系统打开账本。
    } on FormatException {
      // 非 UTF-8 的损坏偏好也不阻塞启动。
    }
    return preference;
  }

  Future<void> select(Appearance next) {
    final operation = _pending.then((_) async {
      if (_value == next) return;
      final file = _file;
      if (file != null) {
        final tmp = File('${file.path}.new');
        await tmp.writeAsString(next.name, flush: true);
        await tmp.rename(file.path);
      }
      _value = next;
      notifyListeners();
    });
    _pending = operation.catchError((Object _) {});
    return operation;
  }
}
