import 'dart:io';

/// 独立保存全应用共用的主题名称，账本文件和备份均不包含此偏好。
class AppearanceFile {
  /// 使用应用目录中的原有偏好文件。
  AppearanceFile(Directory directory)
    : _file = File('${directory.path}/appearance.txt');

  final File _file;

  /// 文件缺失、不可读或 UTF-8 损坏时返回空值，让应用沿用默认主题。
  Future<String?> read() async {
    try {
      if (!await _file.exists()) return null;
      return await _file.readAsString();
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// 刷盘后再替换旧偏好，失败交由调用方处理。
  Future<void> write(String name) async {
    final tmp = File('${_file.path}.new');
    await tmp.writeAsString(name, flush: true);
    await tmp.rename(_file.path);
  }
}
