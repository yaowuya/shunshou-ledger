import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import '../../domain/backup.dart';
import '../../domain/ledger.dart';
import 'backup_files.dart';

/// 读写应用私有的多账本文件，负责本地旧版本迁移。
class LedgerFile {
  LedgerFile._(this.directory) : _file = File('${directory.path}/ledger.json');

  final Directory directory;
  final File _file;

  /// 准备应用目录，首次写入前不创建账本文件。
  static Future<LedgerFile> open(Directory directory) async {
    await directory.create(recursive: true);
    return LedgerFile._(directory);
  }

  /// 仅文件不存在时返回空值。原始当前账本编号交由调用方与账本列表一起校验。
  Future<({List<Book> books, Object? active, bool needsUpgrade})?>
  read() async {
    if (!await _file.exists()) return null;
    final data = jsonDecode(await _file.readAsString()) as Json;
    final version = data['version'];
    if (version != 1 && version != 2) throw const FormatException('不支持的账本版本');
    final books = (data['books'] as List)
        .cast<Json>()
        .map(Book.fromJson)
        .toList();
    return (books: books, active: data['active'], needsUpgrade: version == 1);
  }

  /// 只升级已校验且尚未发布的本地 v1 账本，显式导入和恢复不清理样例。
  Future<void> upgrade(List<Book> books, String active) async {
    final index = books.indexWhere((b) => b.id == 'demo');
    if (index >= 0) {
      final old = books[index];
      final rows = _withoutLegacySamples(old);
      if (rows.length != old.rows.length) {
        // 先留可恢复的整本快照，失败则原文件保持不变。
        await BackupFiles.snapshot(
          directory,
          old,
          '升级前_${Backup.filename(old, csv: false)}',
          Backup.encode(old, csv: false),
        );
        books[index] = old.copyWith(rows: rows);
      }
    }
    // 即使没有匹配的样例也写回 v2，避免下次启动再次执行迁移。
    await write(books, active);
  }

  static List<int> _encode(List<Book> books, String active) =>
      JsonUtf8Encoder().convert({
        'version': 2,
        'active': active,
        'books': books.map((b) => b.toJson()).toList(),
      });

  /// 将所有账本和当前编号一起刷盘并替换原文件。调用方须串行写入。
  Future<void> write(List<Book> books, String active) async {
    final tmp = File('${_file.path}.new');
    // 仅大账本在后台编码，避免小账本承担创建 isolate 的开销。
    final count = books.fold<int>(0, (n, b) => n + b.rows.length);
    final bytes = count < 1000
        ? _encode(books, active)
        : await Isolate.run(() => _encode(books, active));
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(_file.path);
  }
}

/// 1.0.0 的示例用了固定编号。编辑后编号不会改变，故需逐字段匹配。
List<Tx> _withoutLegacySamples(Book old) {
  final start = old.created;
  if (old.name != '家庭账本' || old.catalogId != 'demo' || day(start) != start) {
    return old.rows;
  }
  // 分类编号是 1.0.0 图标目录中的固定编号，不依赖用户后来的分类排序。
  const seed = {
    'sample-0': ('group1.0', 1, 20, 57, 2940, '家庭日常补货'),
    'sample-1': ('group0.0', 1, 18, 52, 700, ''),
    'sample-2': ('group1.3', 1, 18, 51, 1650, ''),
    'sample-3': ('group14.1', 0, 22, 31, 18500, ''),
    'sample-4': ('group1.2', 0, 11, 7, 18700, ''),
    'sample-5': ('group13.0', 0, 9, 14, 9500, ''),
  };
  return old.rows.where((tx) {
    final original = seed[tx.id];
    if (original == null || tx.income || tx.conflictOf != null) return true;
    final (category, offset, hour, minute, cents, note) = original;
    return tx.categoryId != category ||
        tx.cents != cents ||
        tx.note != note ||
        tx.date !=
            DateTime(start.year, start.month, start.day + offset, hour, minute);
  }).toList();
}
