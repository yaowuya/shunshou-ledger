import 'ledger.dart';

class BillsQuery {
  const BillsQuery({
    this.income,
    this.range,
    this.parents,
    this.childId,
    this.label,
  });
  final bool? income;
  final DateSpan? range;
  final Set<String>? parents;
  final String? childId, label;

  List<Tx> apply(Book book, {String search = '', bool amount = false}) {
    final q = search.toLowerCase().trim();
    final rows = book.rows.where((r) {
      if (income != null && r.income != income) return false;
      if (range != null && !range!.contains(r.date)) return false;
      if (parents != null && !parents!.contains(book.parent(r).id)) {
        return false;
      }
      if (childId != null && r.categoryId != childId) return false;
      if (q.isEmpty) return true;
      return [
        book.cat(r.categoryId).name,
        book.parent(r).name,
        r.note,
        decimal(r.cents),
        money(r.cents),
      ].any((s) => s.toLowerCase().contains(q));
    }).toList();
    rows.sort(
      (a, b) => amount && a.cents != b.cents
          ? b.cents.compareTo(a.cents)
          : b.date.compareTo(a.date),
    );
    return rows;
  }
}
