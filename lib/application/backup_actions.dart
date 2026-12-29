import 'dart:io' show Directory, File;
import 'dart:typed_data';

import '../data/local/backup_files.dart';
import '../data/platform/backup_transfer.dart';
import '../domain/backup.dart';
import '../domain/ledger.dart';
import 'backup_controller.dart';
import 'backup_payload.dart';
import 'ledger_store.dart';

/// 只向界面提供快照名称和允许的操作，不暴露可随意写入的路径。
class BackupSnapshot {
  BackupSnapshot._(this._file, this._bookId);
  final File _file;
  final String _bookId;
  String get name => _file.uri.pathSegments.last;
  String get date => name.replaceFirst('自动备份_', '').split('.').first;

  /// 只导出副本，取消时仍保留原始快照。
  Future<String> saveCopy() => BackupTransfer.saveCopy(_file);

  /// 返回客户端交接结果，并非服务器上传回执。
  Future<String> share() => BackupTransfer.share(_file);
}

/// 每日快照也沿用手动快照的恢复与另存操作。
extension DailySnapshots on BackupController {
  /// 在生成引用时绑定来源账本，旧页面的回调不能对新账本恢复。
  List<BackupSnapshot> snapshots(Book book) =>
      status(book).files
          .map((file) => BackupSnapshot._(file, book.id))
          .toList(growable: false);
}

/// 展示的文件大小和最终写入内容来自同一份、同一账本的不可变导出结果。
class BackupDraft {
  BackupDraft(this.book, {required this.csv, this.year})
    : name = Backup.filename(book, csv: csv, year: year),
      _bytes = Backup.encode(book, csv: csv, year: year);
  final Book book;
  final bool csv;
  final int? year;
  final String name;
  final Uint8List _bytes;
  int get size => _bytes.length;
}

/// 预览与确认必须绑定到同一个账本版本，避免对话框等待期间切换账本。
class RestorePreview {
  RestorePreview._(this.name, this.expected, Uint8List bytes)
    : plan = Backup.preview(expected, bytes);
  final String name;
  final Book expected;
  final ImportPlan plan;
}

/// 手动导入、导出与恢复。自动轮换不经过这里，因此不会清理手动或保护快照。
class BackupActions {
  BackupActions(this._store, [BackupController? controller])
    : _directory = controller?.directory ?? _store.directory;
  final LedgerStore _store;
  final Directory? _directory;

  bool get usesDownloads => BackupTransfer.usesDownloads;

  /// 当前账本的手动导出及升级、覆盖前快照，不包含每日自动备份。
  Future<List<BackupSnapshot>> history() async {
    final directory = _directory;
    if (directory == null) return const [];
    final book = _store.book;
    final files = await BackupFiles.history(directory, book);
    return files
        .map((file) => BackupSnapshot._(file, book.id))
        .toList(growable: false);
  }

  void _requireCurrent(Book expected) {
    if (!identical(_store.book, expected)) {
      throw const FormatException('当前账本已变动，请重新预览后再操作');
    }
  }

  /// 保存界面确认的版本。分享或覆盖前保护默认使用全量 JSON。
  Future<BackupSnapshot> save({BackupDraft? draft}) async {
    final directory = _directory;
    if (directory == null) throw const FormatException('当前账本没有存储目录');
    final book = draft?.book ?? _store.book;
    _requireCurrent(book);
    final bytes = draft?._bytes ?? await fullBackup(book);
    final filename = draft?.name ?? Backup.filename(book, csv: false);
    return BackupSnapshot._(
      await BackupFiles.snapshot(directory, book, filename, bytes),
      book.id,
    );
  }

  /// 文件选择可能暂停应用；返回时重新核对账本，避免导入到另一账本。
  Future<RestorePreview?> pick(Future<bool> Function() confirmLarge) async {
    final book = _store.book;
    final selected = await BackupTransfer.pick(confirmLarge);
    if (selected == null) return null;
    _requireCurrent(book);
    return RestorePreview._(selected.name, book, selected.bytes);
  }

  /// 只预览，不更改当前数据或触发升级清理。
  Future<RestorePreview> preview(BackupSnapshot snapshot) async {
    final book = _store.book;
    if (snapshot._bookId != book.id) throw const FormatException('账本已切换，请重试');
    final bytes = await BackupFiles.read(snapshot._file);
    _requireCurrent(book);
    return RestorePreview._(snapshot.name, book, bytes);
  }

  /// 仅在界面完成必要确认后执行。保护快照失败时不得继续覆盖。
  Future<void> apply(
    RestorePreview preview, {
    required bool replace,
    Future<void> Function()? onSnapshotSaved,
  }) async {
    _requireCurrent(preview.expected);
    if (replace) {
      await save();
      // 保护快照已经落盘。即使接下来的账本写入失败，用户仍应能看到这份快照。
      await onSnapshotSaved?.call();
    }
    final plan = preview.plan;
    await _store.replace(
      replace ? plan.replaced : plan.merged,
      expected: preview.expected,
    );
  }
}
