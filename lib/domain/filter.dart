import 'ledger.dart';

class BillsQuery {
  const BillsQuery({
    this.income,
    this.range,
    this.parents,
    this.childId,
    this.label,
    this.currentMonth = false,
  });

  /// 从概览进入的本月视图要随今天更新，不能退化成一次性的自选日期。
  final bool currentMonth;
  final bool? income;
  final DateSpan? range;
  final Set<String>? parents;
  final String? childId, label;

  static final _amountText = RegExp(r'^[¥0-9,.]+$');

  /// 结果只读。按时间筛选可直接保留账本的顺序，按金额只排序命中的记录。
  List<Tx> apply(Book book, {String search = '', bool amount = false}) {
    final q = search.toLowerCase().trim();
    if (!amount &&
        q.isEmpty &&
        income == null &&
        range == null &&
        parents == null &&
        childId == null) {
      return book.rowsByTime;
    }
    final names = q.isEmpty
        ? const <String>{}
        : {
            for (final c in book.categories)
              if (c.name.toLowerCase().contains(q)) c.id,
          };
    final matchMoney = _amountText.hasMatch(q);
    final rows = (amount ? book.rows : book.rowsByTime).where((r) {
      if (income != null && r.income != income) return false;
      if (range != null && !range!.contains(r.date)) return false;
      if (childId != null && r.categoryId != childId) return false;
      if (parents != null && !parents!.contains(book.parent(r).id)) {
        return false;
      }
      return q.isEmpty ||
          (names.isNotEmpty &&
              (names.contains(r.categoryId) ||
                  names.contains(book.parent(r).id))) ||
          r.note.toLowerCase().contains(q) ||
          (matchMoney &&
              (decimal(r.cents).contains(q) || money(r.cents).contains(q)));
    });
    if (!amount) return List.unmodifiable(rows);
    final sorted = rows.toList()
      ..sort(
        (a, b) => a.cents == b.cents
            ? compareWall(b.date, a.date)
            : b.cents.compareTo(a.cents),
      );
    return List.unmodifiable(sorted);
  }
}

/// 每个明细页仅保留最近一份结果。首尾日期变化（例如跨日）或账本被替换都会重算。
class BillQueryCache {
  BillResult? _result;
  Record? _lastKey;
  Set<String>? _parents;

  BillResult resolve(
    Book book,
    BillsQuery query, {
    required String search,
    required bool amount,
  }) {
    final key = (
      book,
      query.income,
      query.range?.start,
      query.range?.end,
      query.childId,
      search,
      amount,
    );
    final parents = query.parents;
    final sameParents = parents == null
        ? _parents == null
        : parents.length == _parents?.length && parents.containsAll(_parents!);
    if (_lastKey != key || !sameParents) {
      _result = BillResult(
        query.apply(book, search: search, amount: amount),
        amount: amount,
      );
      _lastKey = key;
      _parents = parents?.toSet();
    }
    return _result!;
  }
}

/// 一次汇总同一份只读流水，供列表标题和日期分组共用。左滑只改变行的展开状态。
class BillResult {
  BillResult(this.rows, {this.amount = false}) {
    var incoming = 0, outgoing = 0;
    for (final tx in rows) {
      if (tx.income) {
        incoming += tx.cents;
      } else {
        outgoing += tx.cents;
      }
      if (amount) continue;
      final key = dayKey(tx.date);
      final (out, inc) = _daily[key] ?? (0, 0);
      _daily[key] = tx.income ? (out, inc + tx.cents) : (out + tx.cents, inc);
    }
    income = incoming;
    expense = outgoing;
  }

  final List<Tx> rows;
  final bool amount;
  late final int income, expense;
  final _daily = <int, (int, int)>{};
  (int, int) totalsOn(DateTime date) => _daily[dayKey(date)] ?? (0, 0);
}
