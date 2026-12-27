import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;

import '../../domain/backup.dart';
import '../../domain/ledger.dart';
import 'backup_files.dart';

typedef _Stamp = (String path, DateTime modified, DateTime changed, int size);

/// 实例按账本缓存最近校验过的文件信息，供回到前台时复用。
class DailyBackup {
  DailyBackup(this._directory);
  final Directory _directory;
  final _verified = <String, _Stamp>{};

  // 各入口共用队列，先触发的快照优先。失败不阻塞下次检查。
  static Future<void> _pending = Future.value();

  /// 复用当天有效快照，或校验临时文件后原子发布。在前台会话失效时中止轮换。
  Future<File> ensure(Book book, DateTime day, {bool Function()? isActive}) {
    final name = '自动备份_${isoDay(day)}.json';
    final operation = _pending.then((_) => _ensure(book, name, isActive));
    _pending = operation.then<void>((_) {}, onError: (Object _) {});
    return operation;
  }

  Future<File> _ensure(
    Book book,
    String name,
    bool Function()? isActive,
  ) async {
    void guard() {
      if (isActive?.call() == false) throw StateError('应用已离开前台');
    }

    guard();
    if (!_datedName(name)) throw const FormatException('自动备份日期无效');
    final root = await BackupFiles.directoryFor(_directory, book, daily: true);
    guard();
    await root.create(recursive: true);
    final file = File('${root.path}${Platform.pathSeparator}$name');
    final stamp = await _stamp(file);
    guard();
    if (stamp == null || stamp != _verified[book.id]) {
      if (stamp == null || !await _checkExisting(file, book.id)) {
        guard();
        // 工作线程只生成并校验临时文件。回到主线程后再次确认前台状态才发布。
        final tmp = await _prepare(file, book);
        try {
          final current = await _stamp(file);
          guard();
          if (current != stamp) {
            throw const FileSystemException('备份文件已变动，请重新检查');
          }
          await tmp.rename(file.path);
        } finally {
          if (await tmp.exists()) await tmp.delete();
        }
      }
      final verified = await _stamp(file);
      if (verified == null) throw const FileSystemException('自动备份文件已丢失');
      _verified[book.id] = verified;
    }
    guard();
    // 回拨时钟后，当天可能比现有七份都早。先留出当天，再保留最近六份。
    final files = await history(book);
    for (final old in files.where((f) => f.path != file.path).skip(6)) {
      if (await FileSystemEntity.type(old.path, followLinks: false) ==
          FileSystemEntityType.file) {
        guard();
        await old.delete();
      }
    }
    return file;
  }

  static Future<_Stamp?> _stamp(File file) async {
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return null;
    if (type != FileSystemEntityType.file) {
      throw const FileSystemException('自动备份目标必须为普通文件');
    }
    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file) return null;
    return (file.path, stat.modified, stat.changed, stat.size);
  }

  static Future<T> _inWorker<T>(T Function() work) {
    // Book.fromJson 校验分类需要主 isolate 已加载的图标表。
    final icons = Catalog.icons;
    return Isolate.run(() {
      Catalog.icons.addAll(icons);
      return work();
    });
  }

  // 冷启动遇到已有快照时只传文件和编号，避免复制整本流水。
  static Future<bool> _checkExisting(File file, String id) =>
      _inWorker(() => _valid(file.readAsBytesSync(), id));

  /// 其他账本可能已占用网络很久。只发送这次重新校验过的原始字节，避免二次读取。
  static Future<Uint8List> readForUpload(File file, String bookId) async {
    final bytes = await BackupFiles.read(file);
    if (!await _inWorker(() => _valid(bytes, bookId))) {
      throw const FormatException('快照与账本不一致');
    }
    return bytes;
  }

  static bool _valid(List<int> bytes, String id) {
    try {
      return Backup.decodeJson(utf8.decode(bytes)).id == id;
    } on FormatException {
      return false;
    }
  }

  static Future<File> _prepare(File file, Book book) => _inWorker(() {
    final bytes = Backup.encode(book, csv: false);
    final tmp = File('${file.path}.${uid()}.part')..createSync(exclusive: true);
    try {
      tmp.writeAsBytesSync(bytes, flush: true);
      final saved = tmp.readAsBytesSync();
      if (!listEquals(saved, bytes)) {
        throw const FileSystemException('自动备份写入不完整');
      }
      if (!_valid(saved, book.id)) throw const FormatException('自动备份内容无效');
      return tmp;
    } catch (_) {
      if (tmp.existsSync()) tmp.deleteSync();
      rethrow;
    }
  });

  static final _pattern = RegExp(r'^自动备份_(\d{4}-\d{2}-\d{2})\.json$');

  static bool _datedName(String name) {
    final date = _pattern.firstMatch(name)?[1];
    if (date == null) return false;
    // DateTime 会把不存在的月日进位到下一年或下个月。
    final parsed = DateTime.tryParse('${date}T00:00:00Z');
    return parsed != null && isoDay(parsed) == date;
  }

  /// 仅枚举本账本目录中命名符合约定的普通文件，按本地日期倒序。
  Future<List<File>> history(Book book) async {
    final root = await BackupFiles.directoryFor(_directory, book, daily: true);
    if (!await root.exists()) return [];
    final files = [
      await for (final entry in root.list(followLinks: false))
        if (entry is File && _datedName(entry.uri.pathSegments.last)) entry,
    ];
    return files..sort((a, b) => b.path.compareTo(a.path));
  }
}
