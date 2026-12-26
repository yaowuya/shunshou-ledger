import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import 'ledger.dart';

/// The directory belongs to the app. The in-memory constructor is for tests.
class LedgerStore extends ChangeNotifier {
  LedgerStore._(this.directory, this._books, this._active);
  factory LedgerStore.memory({DateTime? now}) =>
      LedgerStore._(null, [Book.demo(now ?? DateTime.now())], 'demo');
  final Directory? directory;
  List<Book> _books;
  String _active;
  List<Book> get books => List.unmodifiable(_books);
  Book get book => _books.firstWhere((b) => b.id == _active);
  Future<void> _pending = Future.value();

  static Future<LedgerStore> open(Directory dir, {DateTime? now}) async {
    await dir.create(recursive: true);
    final file = File('${dir.path}/ledger.json');
    if (!await file.exists()) {
      final s = LedgerStore._(dir, [Book.demo(now ?? DateTime.now())], 'demo');
      await s._persist(s._books, s._active);
      return s;
    }
    final data = jsonDecode(await file.readAsString()) as Json;
    if (data['version'] != 1) throw const FormatException('不支持的账本版本');
    final books = (data['books'] as List)
        .cast<Json>()
        .map(Book.fromJson)
        .toList();
    if (!books.any((b) => b.id == data['active']) ||
        books.map((e) => e.id).toSet().length != books.length) {
      throw const FormatException('账本编号错误');
    }
    return LedgerStore._(dir, books, data['active']);
  }

  Future<void> _persist(List<Book> books, String active) async {
    if (directory == null) return;
    final file = File('${directory!.path}/ledger.json');
    final tmp = File('${file.path}.new');
    final json = jsonEncode({
      'version': 1,
      'active': active,
      'books': books.map((b) => b.toJson()).toList(),
    });
    await tmp.writeAsString(json, flush: true);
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
  Future<void> resetDemo({required Book expected}) => _change((b) {
    if (b.id != 'demo') throw const FormatException('只能重置示例账本');
    return Book.demo(DateTime.now());
  }, expected: expected);
}
