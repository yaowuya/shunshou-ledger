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

  /// 按本地日历取含今天的最近七天。跨月、跨年仍使用同一段连续日期。
  late final List<({DateTime date, BillResult bills})> week = _week();

  List<({DateTime date, BillResult bills})> _week() {
    final days = List.generate(
      7,
      (i) => DateTime(asOf.year, asOf.month, asOf.day - 6 + i),
    );
    final byDay = {for (final d in days) dayKey(d): <Tx>[]};
    final start = dayKey(days.first);
    for (final tx in book.rowsByTime) {
      final key = dayKey(tx.date);
      if (key < start) break;
      byDay[key]?.add(tx);
    }
    return List.unmodifiable([
      for (final date in days)
        (
          date: date,
          bills: BillResult(List.unmodifiable(byDay[dayKey(date)]!)),
        ),
    ]);
  }

  /// 本地日历中从汇总日到当月最后一天的天数，首尾都算。
  int get daysRemaining =>
      DateTime(asOf.year, asOf.month + 1, 0).day - asOf.day + 1;

  /// 未设预算和超支时不推算日额度。用整数分向下取整，避免累计超过剩余预算。
  int? get dailyAvailable => book.budget == 0 || book.budget < monthExpense
      ? null
      : (book.budget - monthExpense) ~/ daysRemaining;

  static int _group(String id) => switch (id) {
    'group1' || 'group3' => 0,
    'group0' => 1,
    'group4' || 'group8' => 2,
    _ => 3,
  };

  static const bucketLabels = ['生活开支', '一日三餐', '金融家庭', '医疗其他'];

  /// 原版环图和交互主题的支出条共用同一个下钻范围。
  BillsQuery bucketQuery(int index) {
    final parents = parentsFor(index);
    return BillsQuery(
      income: false,
      range: month,
      currentMonth: true,
      parents: parents,
      label: index == 0 && parents.length > 1 ? '生活＋购物' : bucketLabels[index],
    );
  }

  Set<String> parentsFor(int bucket) => {
    for (final p in book.groups(false))
      if (_group(p.id) == bucket) p.id,
  };
}
