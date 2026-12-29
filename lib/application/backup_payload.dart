import 'dart:isolate';
import 'dart:typed_data';

import '../domain/backup.dart';
import '../domain/ledger.dart';

/// 以传入的账本快照生成全年份 JSON，大账本在独立 isolate 中编码。
Future<Uint8List> fullBackup(Book book) => book.rows.length >= 1000
    ? Isolate.run(() => Backup.encode(book, csv: false))
    : Future.value(Backup.encode(book, csv: false));
