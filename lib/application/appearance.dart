import 'dart:io' show Directory;

import 'package:flutter/foundation.dart';

import '../data/local/appearance_file.dart';

/// 跟随系统亮度或固定使用卡通配色。
enum Appearance { system, cartoon }

/// 应用级偏好，不进入账本、迁移版本或导出快照。只保存选择，不保存手机当前亮度。
class AppearancePreference extends ChangeNotifier
    implements ValueListenable<Appearance> {
  /// 仅在内存中记录本次选择。
  AppearancePreference.memory() : _file = null;
  AppearancePreference._(this._file);

  final AppearanceFile? _file;
  Appearance _value = Appearance.system;
  Future<void> _pending = Future.value();

  @override
  Appearance get value => _value;

  /// 读取本机偏好，缺失、损坏或未知的主题名均回退到跟随系统。
  static Future<AppearancePreference> open(Directory directory) async {
    final file = AppearanceFile(directory);
    final preference = AppearancePreference._(file);
    if (await file.read() == Appearance.cartoon.name) {
      preference._value = Appearance.cartoon;
    }
    return preference;
  }

  /// 按请求顺序保存选择，仅在保存成功且值变化后通知监听者。
  Future<void> select(Appearance next) {
    final operation = _pending.then((_) async {
      if (_value == next) return;
      final file = _file;
      if (file != null) await file.write(next.name);
      _value = next;
      notifyListeners();
    });
    // 当前调用仍收到异常，之后的选择可以继续保存。
    _pending = operation.catchError((Object _) {});
    return operation;
  }
}
