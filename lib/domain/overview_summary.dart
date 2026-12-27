import 'filter.dart';
import 'ledger.dart';

/// 概览的统计和下钻共用同一套日期与大类定义。只依赖账本快照和设备日历日。
class OverviewSummary {
  OverviewSummary(this.book, this.asOf)
    : month = DateSpan(DateTime(asOf.year, asOf.month), asOf) {
    final today = dayKey(asOf);
    final firstOfMonth = dayKey(month.start);
    final days = <int>{};
    final totals = List.filled(4, 0);
    var annual = 0, incoming = 0, count = 0;
    for (final tx in book.rows) {
      if (tx.date.year != asOf.year) continue;
      final date = dayKey(tx.date);
      if (date > today) continue;
      if (!tx.income) annual += tx.cents;
      if (date < firstOfMonth) continue;
      days.add(date);
      count++;
      if (tx.income) {
        incoming += tx.cents;
      } else {
        totals[_group(book.parent(tx).id)] += tx.cents;
      }
    }
    annualExpense = annual;
    monthIncome = incoming;
    monthCount = count;
    recordedDays = days.length;
    buckets = List.unmodifiable(totals);
    monthExpense = totals.reduce((a, b) => a + b);

    // 第 12 笔所在日期整组展示，保证日合计完整。
    final rows = book.rowsByTime;
    var end = 12;
    if (rows.length > end) {
      final lastDay = dayKey(rows[end - 1].date);
      while (end < rows.length && dayKey(rows[end].date) == lastDay) {
        end++;
      }
    }
    recent = BillResult(
      rows.length <= end ? rows : List.unmodifiable(rows.take(end)),
    );
  }

  final Book book;
  final DateTime asOf;
  final DateSpan month;
  late final int monthIncome,
      monthExpense,
      monthCount,
      recordedDays,
      annualExpense;
  late final List<int> buckets;

  // 只排列显示位置。原组序号仍用于颜色、图例及下钻筛选。
  late final List<int> bucketOrder = List.unmodifiable(
    List.generate(buckets.length, (i) => i)..sort((a, b) {
      final byAmount = buckets[b].compareTo(buckets[a]);
      return byAmount != 0 ? byAmount : a.compareTo(b);
    }),
  );
  late final BillResult recent;

  static int _group(String id) => switch (id) {
    'group1' || 'group3' => 0,
    'group0' => 1,
    'group4' || 'group8' => 2,
    _ => 3,
  };

  Set<String> parentsFor(int bucket) => {
    for (final p in book.groups(false))
      if (_group(p.id) == bucket) p.id,
  };
}
