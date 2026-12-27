import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../domain/ledger.dart';

/// 本机快照的目录分隔、原子发布及历史查询。不负责账本格式转换。
abstract final class BackupFiles {
  /// 读取已经选中的快照，拒绝把替换后的链接或其他类型当成普通文件。
  static Future<Uint8List> read(File file) async {
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw const FileSystemException('快照不可用');
    }
    return file.readAsBytes();
  }

  /// 按账本编号隔离手动和每日快照；只解析位置，不创建目录。
  static Future<Directory> directoryFor(
    Directory directory,
    Book book, {
    bool daily = false,
  }) async {
    // Encoding, rather than stripping characters, keeps IDs distinct even on
    // case-insensitive filesystems and prevents path separators in IDs.
    final key = utf8
        .encode(book.id)
        .map((v) => v.toRadixString(16).padLeft(2, '0'))
        .join();
    final path =
        '${directory.path}${Platform.pathSeparator}backups-$key'
        '${daily ? '-daily' : ''}';
    if (await FileSystemEntity.type(path, followLinks: false) ==
        FileSystemEntityType.link) {
      throw const FileSystemException('备份目录不能是链接');
    }
    return Directory(path);
  }

  static final _safeName = RegExp(
    r'^(?!(?:con|prn|aux|nul|com\p{N}|lpt\p{N})\.)[\p{L}\p{N}_-]+(?: [\p{L}\p{N}_-]+)*\.(?:json|csv)$',
    unicode: true,
    caseSensitive: false,
  );

  /// 为每次手动导出或保护快照创建独立目录，同名快照也互不覆盖。
  static Future<File> snapshot(
    Directory directory,
    Book book,
    String filename,
    Uint8List bytes,
  ) async {
    if (!_safeName.hasMatch(filename) || utf8.encode(filename).length > 255) {
      throw const FormatException('备份文件名无效，请使用安全的 JSON 或 CSV 文件名');
    }
    if (bytes.isEmpty) throw const FormatException('无法保存空文件');
    final root = await directoryFor(directory, book);
    await root.create(recursive: true);
    // Unique subdirectories allow even concurrent exports to retain their name.
    final slot = await root.createTemp(
      '${DateTime.now().microsecondsSinceEpoch}-',
    );
    final prefix = '${slot.path}${Platform.pathSeparator}';
    try {
      final tmp = await File('$prefix.part').writeAsBytes(bytes, flush: true);
      return await tmp.rename('$prefix$filename');
    } on FileSystemException {
      await slot.delete(recursive: true);
      rethrow;
    }
  }

  /// 按创建时间倒序读取手动和保护快照，忽略非普通文件和写入中的临时文件。
  static Future<List<File>> history(Directory directory, Book book) async {
    final root = await directoryFor(directory, book);
    if (!await root.exists()) return [];
    final files = <File>[];
    await for (final item in root.list(recursive: true, followLinks: false)) {
      if (item is File && _safeName.hasMatch(item.uri.pathSegments.last)) {
        files.add(item);
      }
    }
    // The slot's creation timestamp comes before the file name in each path.
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }
}
