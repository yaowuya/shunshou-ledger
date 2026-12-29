import 'dart:io' show Directory;

import 'package:flutter/foundation.dart';

import '../data/local/appearance_file.dart';

/// 仅跟随系统时按设备亮度切换。枚举名用于本机存储，与显示名称无关。
enum Appearance {
  system('跟随系统'),
  cartoon('卡通版'),
  mint('薄荷留白'),
  midnight('午夜节拍'),
  coast('蓝调海岸'),
  receipt('周末小票');

  const Appearance(this.label);
  final String label;
}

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
    final name = await file.read();
    preference._value =
        Appearance.values.asNameMap()[name] ?? Appearance.system;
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
