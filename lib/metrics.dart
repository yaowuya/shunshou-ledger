part of 'analytics.dart';

// Use the original category IDs so renaming or sorting a group keeps its nature.
// A custom group has no assigned obligation and starts as discretionary spending.
enum _Nature {
  fixed('刚性必要', 0),
  special('阶段专项', 1),
  flexible('弹性可调', 3);

  const _Nature(this.label, this._chartIndex);
  final String label;
  final int _chartIndex;

  Color color(LedgerPalette colors) => colors.chart[_chartIndex];

  static _Nature of(String parentId) => switch (parentId) {
    // 三餐、日用、交通、家庭、育儿、金融保险、通讯
    'group0' ||
    'group1' ||
    'group2' ||
    'group4' ||
    'group5' ||
    'group8' ||
    'group13' => fixed,
    // 孕期、医疗教育、装修、人情、出差旅游
    'group6' || 'group7' || 'group9' || 'group10' || 'group12' => special,
    _ => flexible,
  };
}

String _share(int amount, int total) {
  if (total == 0) return '—';
  final percent = amount * 100 / total;
  if (percent > 0 && percent < .1) return '<0.1%';
  if (amount < total && percent > 99.9) return '>99.9%';
  if (percent < 0 && percent > -.1) return '>-0.1%';
  return '${percent.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}%';
}

class _Group {
  _Group(this.category);
  final Category category;
  int cents = 0, count = 0;
  int get average => (cents / count).round();

  static int byAmount(_Group a, _Group b) {
    final result = b.cents.compareTo(a.cents);
    return result != 0 ? result : a.category.id.compareTo(b.category.id);
  }
}

DateSpan _rangeFor(Book book, int period, DateTime today, DateSpan? custom) {
  switch (period) {
    case 0:
      return monthToDate(today);
    case 1:
      final month = (today.month - 1) ~/ 3 * 3 + 1;
      return DateSpan(DateTime(today.year, month), today);
    case 3:
      var start = today, end = today;
      for (final row in book.rows) {
        if (compareWall(row.date, start) < 0) start = row.date;
        if (compareWall(row.date, end) > 0) end = row.date;
      }
      return DateSpan(start, end);
    case 4:
      return custom ?? monthToDate(today);
    default:
      return DateSpan(DateTime(today.year), today);
  }
}

enum _Scale {
  day('每日'),
  month('月度'),
  year('年度');

  const _Scale(this.label);
  final String label;

  DateTime start(DateTime date, [int offset = 0]) => switch (this) {
    day => DateTime(date.year, date.month, date.day + offset),
    month => DateTime(date.year, date.month + offset),
    year => DateTime(date.year + offset),
  };

  String tick(DateTime date) => switch (this) {
    day => '${date.day}日',
    month => '${date.month}月',
    year => '${date.year}年',
  };

  String title(DateTime date) => switch (this) {
    day => '${date.month}月${date.day}日',
    month => '${date.year}年${date.month}月',
    year => '${date.year}年',
  };
}

class _Flow {
  _Flow(this.range);
  final DateSpan range;
  int income = 0, expense = 0, incomeCount = 0;
  int get largest => income > expense ? income : expense;
}

class _Report {
  _Report(this.book, this.range);
  final Book book;
  final DateSpan range;
  late final rows = book.rows.where((r) => range.contains(r.date)).toList();
  late final expense = rows.total(false);
  late final income = rows.total(true);
  int get daily => (expense / range.days).round();
  int get net => income - expense;
  late final meals = rows
      .where((r) => !r.income && book.parent(r).id == 'group0')
      .total(false);

  _Scale get scale {
    final months =
        (range.end.year - range.start.year) * 12 +
        range.end.month -
        range.start.month +
        1;
    if (months == 1) return _Scale.day;
    return months > 12 ? _Scale.year : _Scale.month;
  }

  late final bars = _flows(scale, includeEmpty: true);
  late final sources = _groups(income: true);
  late final peak = _flows(_Scale.month)
      .reduce((a, b) => a.expense > b.expense ? a : b);
  late final frequent =
      (children.toList()..sort(
            (a, b) => a.count == b.count
                ? _Group.byAmount(a, b)
                : b.count.compareTo(a.count),
          ))
          .take(3);
  late final largest =
      (rows.where((r) => !r.income).toList()..sort(
            (a, b) => a.cents == b.cents
                ? compareWall(b.date, a.date)
                : b.cents.compareTo(a.cents),
          ))
          .take(3);
  late final incomeHistory = _flows(_Scale.year).reversed
      .where((b) => b.income > 0)
      .toList();

  // Clip the first and last buckets so a drill-down cannot leak adjacent dates.
  List<_Flow> _flows(_Scale unit, {bool includeEmpty = false}) {
    final buckets = <DateTime, _Flow>{};
    _Flow bucket(DateTime start) => buckets.putIfAbsent(start, () {
      final next = unit.start(start, 1);
      final last = DateTime(next.year, next.month, next.day - 1);
      return _Flow(
        DateSpan(
          start.isBefore(range.start) ? range.start : start,
          last.isAfter(range.end) ? range.end : last,
        ),
      );
    });
    if (includeEmpty) {
      for (
        var date = unit.start(range.start);
        !date.isAfter(range.end);
        date = unit.start(date, 1)
      ) {
        bucket(date);
      }
    }
    for (final row in rows) {
      final b = bucket(unit.start(row.date));
      if (row.income) {
        b.income += row.cents;
        b.incomeCount++;
      } else {
        b.expense += row.cents;
      }
    }
    return buckets.values.toList()
      ..sort((a, b) => a.range.start.compareTo(b.range.start));
  }

  List<_Group> _groups({required bool income, bool parents = false}) {
    final groups = <String, _Group>{};
    for (final tx in rows) {
      if (tx.income != income) continue;
      final category = parents ? book.parent(tx) : book.cat(tx.categoryId);
      final group = groups.putIfAbsent(category.id, () => _Group(category));
      group.cents += tx.cents;
      group.count++;
    }
    return groups.values.toList()..sort(_Group.byAmount);
  }

  late final parents = _groups(income: false, parents: true);
  late final children = _groups(income: false);
  late final byNature = {
    for (final nature in _Nature.values)
      nature: parents
          .where((g) => _Nature.of(g.category.id) == nature)
          .fold<int>(0, (sum, g) => sum + g.cents),
  };
}
