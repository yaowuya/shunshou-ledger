import 'dart:io' show Directory;

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../data/local/ledger_file.dart';
import '../domain/ledger.dart';
import 'appearance.dart';

/// 管理当前账本和全部账本的只读快照，按请求顺序提交变更并通知监听者。
class LedgerStore extends ChangeNotifier {
  LedgerStore._(this._file, this._books, this._active, this.appearance);
  final LedgerFile? _file;
  final AppearancePreference appearance;

  @override
  void dispose() {
    appearance.dispose();
    super.dispose();
  }

  factory LedgerStore._empty(
    LedgerFile? file,
    DateTime? now,
    AppearancePreference appearance,
  ) {
    final first = Book.empty('家庭账本', now: now);
    return LedgerStore._(file, [first], first.id, appearance);
  }

  /// 从一个空的家庭账本开始，账本和外观只保存在内存中。
  factory LedgerStore.memory({DateTime? now}) =>
      LedgerStore._empty(null, now, AppearancePreference.memory());

  /// 账本所在的应用私有目录，内存模式下为空。
  Directory? get directory => _file?.directory;
  List<Book> _books;
  String _active;
  List<Book> get books => List.unmodifiable(_books);
  Book get book => _books.firstWhere((b) => b.id == _active);
  Future<void> _pending = Future.value();

  /// 分类库加载后打开本地账本，仅在账本文件不存在时创建空的家庭账本。
  static Future<LedgerStore> open(Directory dir, {DateTime? now}) async {
    final file = await LedgerFile.open(dir);
    final appearance = await AppearancePreference.open(dir);
    final data = await file.read();
    if (data == null) {
      final store = LedgerStore._empty(file, now, appearance);
      await file.write(store._books, store._active);
      return store;
    }
    // 升级可能写回文件，必须先确认编号唯一且当前账本存在。
    final (:books, :active, :needsUpgrade) = data;
    final ids = books.map((b) => b.id).toSet();
    if (active is! String ||
        !ids.contains(active) ||
        ids.length != books.length) {
      throw const FormatException('账本编号错误');
    }
    if (needsUpgrade) await file.upgrade(books, active);
    return LedgerStore._(file, books, active, appearance);
  }

  // 每次操作基于上一次成功提交的状态，文件替换完成后才能发布新状态。
  Future<void> _commit(String Function(List<Book>) apply) {
    final op = _pending.then((_) async {
      final next = [..._books];
      final active = apply(next);
      await _file?.write(next, active);
      _active = active;
      _books = next;
      notifyListeners();
    });
    // 失败只返回给本次调用，防止后续操作因前一次异常被跳过。
    _pending = op.catchError((Object _) {});
    return op;
  }

  /// 切换到已存在的账本。
  Future<void> select(String id) => _commit((books) {
    if (!books.any((b) => b.id == id)) throw const FormatException('账本不存在');
    return id;
  });

  /// 新建并选中空账本，名称去除首尾空白后不区分大小写判重。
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
    // 入队时固定目标，执行时再检查切换和预览过期，避免写到其他账本。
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

  /// 仅当当前账本仍是预览所用的 [expected] 实例时才替换。
  Future<void> replace(Book next, {required Book expected}) =>
      _change((_) => next, expected: expected);

  /// 更新当前账本的分类，已有流水必须仍引用有效分类。
  Future<void> setCategories(List<Category> categories) =>
      _change((b) => b.copyWith(categories: categories));

  /// 以分设置当前账本月预算，零表示未设置。
  Future<void> setBudget(int cents) =>
      _change((b) => b.copyWith(budget: cents));

  // 流水不可变。保留原实例的其他操作（例如新增另一笔）不妨碍用户继续修改。
  void _checkRow(Book book, String id, Tx? expected) {
    if (expected != null &&
        (expected.id != id || !book.rows.contains(expected))) {
      throw const FormatException('这笔账单已变动，请重新核对');
    }
  }

  /// 新增或替换同编号流水。编辑时传入开始时的账本与原记录。
  Future<void> save(Tx tx, {String? bookId, Tx? expected}) {
    return _change((book) {
      _checkRow(book, tx.id, expected);
      return book.copyWith(
        rows: [tx, ...book.rows.where((r) => r.id != tx.id)],
      );
    }, bookId: bookId);
  }

  /// 按流水编号删除。可撤销的回执只允许删除刚才确认过的原流水。
  Future<void> delete(String id, {String? bookId, Tx? expected}) {
    return _change((book) {
      _checkRow(book, id, expected);
      return book.copyWith(rows: book.rows.where((r) => r.id != id).toList());
    }, bookId: bookId);
  }

  /// 撤销时与写入在同一队列检查编号，不能覆盖此后恢复或导入的同编号记录。
  Future<void> restoreDeleted(Tx tx, {required String bookId}) => _change((b) {
    if (b.rows.any((row) => row.id == tx.id)) {
      throw const FormatException('这笔账单已存在，未覆盖现有记录');
    }
    return b.copyWith(rows: [tx, ...b.rows]);
  }, bookId: bookId);
}
