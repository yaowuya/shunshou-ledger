import 'ledger.dart';

/// 支出性质由预置大类编号决定，改名和调序不影响归类。
enum SpendingNature {
  fixed,
  special,
  flexible;

  /// 未指定性质的大类（含自建大类）按弹性支出统计。
  static SpendingNature of(String parentId) => switch (parentId) {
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

/// 各统计视角共用的期间，按设备上的自然日计算。
enum ReportPeriod {
  month,
  quarter,
  year,
  all,
  custom;

  /// 本月、季度和本年截至 [today]。尚未选择自定义范围时回退到本月。
  DateSpan rangeFor(Book book, DateTime today, {DateSpan? custom}) {
    switch (this) {
      case month:
        return monthToDate(today);
      case quarter:
        final firstMonth = (today.month - 1) ~/ 3 * 3 + 1;
        return DateSpan(DateTime(today.year, firstMonth), today);
      case year:
        return DateSpan(DateTime(today.year), today);
      case all:
        // 历年始终包含今天，也覆盖账本中晚于今天的流水。
        var start = today, end = today;
        for (final row in book.rows) {
          if (compareWall(row.date, start) < 0) start = row.date;
          if (compareWall(row.date, end) > 0) end = row.date;
        }
        return DateSpan(start, end);
      case ReportPeriod.custom:
        return custom ?? monthToDate(today);
    }
  }
}

/// 收支按日、自然月或自然年汇总。
enum ReportScale {
  day,
  month,
  year;

  /// 取所在周期的首日，按日历偏移 [offset] 个周期，避免跨夏令时按小时累加。
  DateTime start(DateTime date, [int offset = 0]) => switch (this) {
    day => DateTime(date.year, date.month, date.day + offset),
    month => DateTime(date.year, date.month + offset),
    year => DateTime(date.year + offset),
  };
}

/// 有流水的一级或二级分类汇总，总额以分计，笔均金额四舍五入到分。
class ReportGroup {
  ReportGroup._(this.category);
  final Category category;
  int _cents = 0, _count = 0;
  int get cents => _cents;
  int get count => _count;
  int get average => (cents / count).round();

  static int _byAmount(ReportGroup a, ReportGroup b) {
    final result = b.cents.compareTo(a.cents);
    return result != 0 ? result : a.category.id.compareTo(b.category.id);
  }
}

/// 单个周期在所选日期范围内的收支汇总，金额以分计。
class ReportFlow {
  ReportFlow._(this.range);
  final DateSpan range;
  int _income = 0, _expense = 0, _incomeCount = 0;
  int get income => _income;
  int get expense => _expense;
  int get incomeCount => _incomeCount;
  int get largest => income > expense ? income : expense;
}

/// 对一个账本快照和含首尾日的范围按需计算并缓存统计结果，金额以分计。
class AnalyticsReport {
  AnalyticsReport(this.book, this.range);
  final Book book;
  final DateSpan range;
  late final rows = List<Tx>.unmodifiable(
    book.rows.where((r) => range.contains(r.date)),
  );
  late final expense = rows.total(false);
  late final income = rows.total(true);
  late final incomeCount = sources.fold<int>(0, (sum, g) => sum + g.count);

  /// 日均支出的分母包含没有流水的自然日。
  int get daily => (expense / range.days).round();
  int get net => income - expense;

  /// 每收入一百元对应的结余（分），无收入时无法计算。
  int? get savingsPerHundred =>
      income == 0 ? null : (net / income * 10000).round();

  /// 只把预置的一日三餐大类计入餐饮支出。
  late final meals = rows
      .where((r) => !r.income && book.parent(r).id == 'group0')
      .total(false);

  /// 同一个月内按日，跨月按月，覆盖超过十二个自然月时按年。
  ReportScale get scale {
    final months =
        (range.end.year - range.start.year) * 12 +
        range.end.month -
        range.start.month +
        1;
    if (months == 1) return ReportScale.day;
    return months > 12 ? ReportScale.year : ReportScale.month;
  }

  /// 按时间升序补齐空周期，保证整个范围连续。
  late final bars = _flows(scale, includeEmpty: true);
  late final sources = _groups(income: true);

  /// 有流水时取支出最多的月份，同额取较晚月份。空范围调用会抛出 [StateError]。
  late final peak = _flows(ReportScale.month)
      .reduce((a, b) => a.expense > b.expense ? a : b);

  /// 支出笔数前三的子类，同频优先总额高的子类，同额按编号升序。
  late final frequent =
      (children.toList()..sort(
            (a, b) => a.count == b.count
                ? ReportGroup._byAmount(a, b)
                : b.count.compareTo(a.count),
          ))
          .take(3);

  /// 金额最大的三笔支出，同额时按流水原始日历时间倒序。
  late final largest =
      (rows.where((r) => !r.income).toList()..sort(
            (a, b) => a.cents == b.cents
                ? compareWall(b.date, a.date)
                : b.cents.compareTo(a.cents),
          ))
          .take(3);

  /// 只保留有收入的年份，最近一年在前。
  late final incomeHistory = List<ReportFlow>.unmodifiable(
    _flows(ReportScale.year).reversed.where((b) => b.income > 0),
  );

  List<ReportFlow> _flows(ReportScale unit, {bool includeEmpty = false}) {
    final buckets = <DateTime, ReportFlow>{};
    ReportFlow bucket(DateTime start) => buckets.putIfAbsent(start, () {
      final next = unit.start(start, 1);
      final last = DateTime(next.year, next.month, next.day - 1);
      // 首尾周期只保留与统计范围的交集，下钻明细时不能带出相邻日期。
      return ReportFlow._(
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
        b._income += row.cents;
        b._incomeCount++;
      } else {
        b._expense += row.cents;
      }
    }
    return List.unmodifiable(
      buckets.values.toList()
        ..sort((a, b) => a.range.start.compareTo(b.range.start)),
    );
  }

  List<ReportGroup> _groups({required bool income, bool parents = false}) {
    final groups = <String, ReportGroup>{};
    for (final tx in rows) {
      if (tx.income != income) continue;
      final category = parents ? book.parent(tx) : book.cat(tx.categoryId);
      final group = groups.putIfAbsent(
        category.id,
        () => ReportGroup._(category),
      );
      group._cents += tx.cents;
      group._count++;
    }
    return List.unmodifiable(
      groups.values.toList()..sort(ReportGroup._byAmount),
    );
  }

  /// 一级、二级支出分类分别按总额降序排列，同额按分类编号升序。
  late final parents = _groups(income: false, parents: true);
  late final children = _groups(income: false);
  late final byNature = Map<SpendingNature, int>.unmodifiable({
    for (final nature in SpendingNature.values)
      nature: parents
          .where((g) => SpendingNature.of(g.category.id) == nature)
          .fold<int>(0, (sum, g) => sum + g.cents),
  });
}
