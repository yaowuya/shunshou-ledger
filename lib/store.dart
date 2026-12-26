import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import 'appearance.dart';
import 'backup.dart';
import 'ledger.dart';

/// The directory belongs to the app. The in-memory constructor is for tests.
class LedgerStore extends ChangeNotifier {
  LedgerStore._(this.directory, this._books, this._active, this.appearance);
  final AppearancePreference appearance;

  @override
  void dispose() {
    appearance.dispose();
    super.dispose();
  }

  factory LedgerStore._empty(
    Directory? dir,
    DateTime? now,
    AppearancePreference appearance,
  ) {
    final first = Book.empty('家庭账本', now: now);
    return LedgerStore._(dir, [first], first.id, appearance);
  }
  factory LedgerStore.memory({DateTime? now}) =>
      LedgerStore._empty(null, now, AppearancePreference.memory());
  final Directory? directory;
  List<Book> _books;
  String _active;
  List<Book> get books => List.unmodifiable(_books);
  Book get book => _books.firstWhere((b) => b.id == _active);
  Future<void> _pending = Future.value();

  static Future<LedgerStore> open(Directory dir, {DateTime? now}) async {
    await dir.create(recursive: true);
    final appearance = await AppearancePreference.open(dir);
    final file = File('${dir.path}/ledger.json');
    if (!await file.exists()) {
      final s = LedgerStore._empty(dir, now, appearance);
      await s._persist(s._books, s._active);
      return s;
    }
    final data = jsonDecode(await file.readAsString()) as Json;
    final version = data['version'];
    if (version != 1 && version != 2) throw const FormatException('不支持的账本版本');
    final books = (data['books'] as List)
        .cast<Json>()
        .map(Book.fromJson)
        .toList();
    if (!books.any((b) => b.id == data['active']) ||
        books.map((e) => e.id).toSet().length != books.length) {
      throw const FormatException('账本编号错误');
    }
    final store = LedgerStore._(dir, books, data['active'], appearance);
    if (version == 1) {
      // 本地格式 2 只迁移一次。显式导入和快照恢复永远不做样例过滤。
      final index = books.indexWhere((b) => b.id == 'demo');
      if (index >= 0) {
        final old = books[index];
        final rows = _withoutLegacySamples(old);
        if (rows.length != old.rows.length) {
          // 先留可恢复的整本快照，失败则原文件保持不变。
          await Backup.snapshot(
            dir,
            old,
            '升级前_${Backup.filename(old, csv: false)}',
            Backup.encode(old, csv: false),
          );
          books[index] = old.copyWith(rows: rows);
        }
      }
      await store._persist(books, store._active);
    }
    return store;
  }

  static List<int> _encode(List<Book> books, String active) =>
      JsonUtf8Encoder().convert({
        'version': 2,
        'active': active,
        'books': books.map((b) => b.toJson()).toList(),
      });

  Future<void> _persist(List<Book> books, String active) async {
    if (directory == null) return;
    final file = File('${directory!.path}/ledger.json');
    final tmp = File('${file.path}.new');
    // 小账本直接编码，大账本让出 UI isolate。队列仍负责落盘、替换及发布顺序。
    final count = books.fold<int>(0, (n, b) => n + b.rows.length);
    final bytes = count < 1000
        ? _encode(books, active)
        : await Isolate.run(() => _encode(books, active));
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(file.path);
  }

  // Serialize writes and publish the new state only after replacing the file.
  Future<void> _commit(String Function(List<Book>) apply) {
    final op = _pending.then((_) async {
      final next = [..._books];
      final active = apply(next);
      await _persist(next, active);
      _active = active;
      _books = next;
      notifyListeners();
    });
    _pending = op.catchError((Object _) {});
    return op;
  }

  Future<void> select(String id) => _commit((books) {
    if (!books.any((b) => b.id == id)) throw const FormatException('账本不存在');
    return id;
  });
  Future<void> create(String name) => _commit((books) {
    if (books.any((b) => b.name.toLowerCase() == name.trim().toLowerCase())) {
      throw const FormatException('该账本名称已存在');
    }
    final b = Book.empty(name);
    books.add(b);
    return b.id;
  });
  Future<void> _change(
    Book Function(Book) change, {
    Book? expected,
    String? bookId,
  }) {
    final target = bookId ?? _active;
    return _commit((books) {
      if (target != _active) throw const FormatException('账本已切换，请重试');
      final i = books.indexWhere((b) => b.id == target);
      if (expected != null && !identical(books[i], expected)) {
        throw const FormatException('当前账本已变动，请重新预览后再操作');
      }
      final next = change(books[i]);
      if (next.id != target) throw const FormatException('只能更新当前账本');
      books[i] = next;
      return target;
    });
  }

  Future<void> replace(Book next, {required Book expected}) =>
      _change((_) => next, expected: expected);
  Future<void> setCategories(List<Category> categories) =>
      _change((b) => b.copyWith(categories: categories));
  Future<void> setBudget(int cents) =>
      _change((b) => b.copyWith(budget: cents));
  Future<void> save(Tx tx, {String? bookId}) => _change(
    (b) => b.copyWith(rows: [tx, ...b.rows.where((r) => r.id != tx.id)]),
    bookId: bookId,
  );
  Future<void> delete(String id, {String? bookId}) => _change(
    (b) => b.copyWith(rows: b.rows.where((r) => r.id != id).toList()),
    bookId: bookId,
  );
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
