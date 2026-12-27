import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

import '../local/backup_files.dart';

/// Android / iOS 的文件交接。网盘是否保存成功只能在接收客户端确认。
abstract final class BackupTransfer {
  static const _channel = MethodChannel('shunshou/backup');
  static bool get usesDownloads => Platform.isAndroid;

  /// 选择单个本地文件；超过阈值时先由调用方确认，取消不读取内容。
  static Future<({String name, Uint8List bytes})?> pick(
    Future<bool> Function() confirmLarge,
  ) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: false,
      withData: false,
      dialogTitle: '选择 JSON 或 CSV 账单文件',
    );
    if (result == null) return null;
    final f = result.files.single;
    if (f.size > 32 * 1024 * 1024 && !await confirmLarge()) return null;
    final bytes =
        f.bytes ?? (f.path == null ? null : await File(f.path!).readAsBytes());
    if (bytes == null) throw const FormatException('无法读取所选文件');
    return (name: f.name, bytes: bytes);
  }

  /// Android 使用 MediaStore 或系统文件选择器；其他平台让用户选择位置。
  static Future<String> saveCopy(File file) async {
    const cancelled = '已取消另存，本地快照已保留';
    if (Platform.isAndroid) {
      try {
        return await _channel.invokeMethod<String>('saveCopy', {
              'path': file.path,
            }) ??
            cancelled;
      } on PlatformException {
        return '另存失败，本地快照已保留';
      }
    }
    final path = await FilePicker.platform.saveFile(
      dialogTitle: '另存备份文件',
      fileName: file.uri.pathSegments.last,
      bytes: await BackupFiles.read(file),
    );
    return path == null ? cancelled : '已保存到所选位置';
  }

  /// 仅向系统交接刚才确认的 JSON；未安装接收客户端时仍可从本地另存。
  static Future<String> share(File file) async {
    try {
      final sent = await _channel.invokeMethod<bool>('shareBackup', {
        'path': file.path,
      });
      return sent == true ? '请在网盘中确认保存结果。找不到客户端时，可另存文件再上传。' : '已取消分享，本地快照已保留。';
    } on PlatformException {
      return '无法打开分享面板，可另存文件后在网盘中上传。';
    } on MissingPluginException {
      return '当前系统不支持分享，可另存文件后上传。';
    }
  }
}
