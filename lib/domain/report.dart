import 'ledger.dart';

/// 剔除大额日常视角的默认阈值（¥1,000，上界不含）。
const largeExpenseThresholdCents = 100000;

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

/// 单日预算消耗累计点，金额以分计。
class BudgetPacePoint {
  const BudgetPacePoint({
    required this.day,
    required this.dayCents,
    required this.cumCents,
  });
  final int day, dayCents, cumCents;
}

/// 当月预算消耗节奏与线性月底预测，仅在单月 1 日起算且已设预算时生成。
class BudgetPace {
  const BudgetPace({
    required this.budget,
    required this.spent,
    required this.elapsedDays,
    required this.monthDays,
    required this.remainingDays,
    required this.projected,
    required this.dailyAvailable,
    required this.points,
  });
  final int budget, spent, elapsedDays, monthDays, remainingDays, projected;
  final int? dailyAvailable;
  final List<BudgetPacePoint> points;
  int get remaining => budget - spent;
  bool get overBudget => spent > budget;
}

/// 日历热力图中的单个自然日汇总。
class DayExpense {
  const DayExpense({
    required this.date,
    required this.cents,
    required this.count,
    required this.inRange,
    required this.level,
  });
  final DateTime date;
  final int cents, count, level;
  final bool inRange;
}

/// 按设备本地星期（1=周一..7=周日）汇总的支出统计。
class WeekdayStat {
  const WeekdayStat({
    required this.weekday,
    required this.days,
    required this.cents,
    required this.count,
    required this.average,
  });
  final int weekday, days, cents, count, average;
  bool get isWeekend => weekday >= DateTime.saturday;
}

/// 支出单笔金额区间分档（含下界不含上界，单位分）。
class AmountBucket {
  const AmountBucket({
    required this.label,
    required this.minCents,
    required this.maxCents,
    required this.cents,
    required this.count,
  });
  final String label;
  final int minCents, cents, count;
  final int? maxCents;
}

/// 二八集中度排行项（按二级分类累计支出）。
class ParetoItem {
  const ParetoItem({
    required this.group,
    required this.cumulativeCents,
    required this.reachesEighty,
    required this.crossedEighty,
  });
  final ReportGroup group;
  final int cumulativeCents;
  final bool reachesEighty, crossedEighty;
}

int _roundRatio(int value, int numerator, int denominator) {
  if (denominator <= 0 || value == 0) return 0;
  final num = BigInt.from(value) * BigInt.from(numerator);
  final den = BigInt.from(denominator);
  return ((num + den ~/ BigInt.two) ~/ den).toInt();
}

/// 对一个账本快照和含首尾日的范围按需计算并缓存统计结果，金额以分计。
class AnalyticsReport {
  AnalyticsReport(this.book, this.range, {this.maxExpenseCents});
  final Book book;
  final DateSpan range;

  /// 若指定（如 [largeExpenseThresholdCents]），则剔除达到该金额的支出，收入不受影响。
  final int? maxExpenseCents;

  late final allRows = List<Tx>.unmodifiable(
    book.rows.where((r) => range.contains(r.date)),
  );
  late final hasLargeExpense = allRows.any(
    (r) => !r.income && r.cents >= largeExpenseThresholdCents,
  );
  late final rows = maxExpenseCents == null
      ? allRows
      : List<Tx>.unmodifiable(
          allRows.where((r) => r.income || r.cents < maxExpenseCents!),
        );
  late final excludedExpenseCount = allRows.length - rows.length;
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

  /// 当月预算消耗节奏。仅在已设预算且范围是某自然月 1 日起至同月内某日时返回。
  late final BudgetPace? budgetPace = _buildBudgetPace();

  BudgetPace? _buildBudgetPace() {
    if (book.budget <= 0 ||
        range.start.day != 1 ||
        range.start.year != range.end.year ||
        range.start.month != range.end.month) {
      return null;
    }
    final monthDays = DateTime(range.start.year, range.start.month + 1, 0).day;
    final elapsed = range.end.day;
    final remainingDays = monthDays - elapsed + 1;
    final byDay = <int, int>{};
    for (final r in rows) {
      if (!r.income) byDay[r.date.day] = (byDay[r.date.day] ?? 0) + r.cents;
    }
    var cum = 0;
    final points = <BudgetPacePoint>[];
    for (var d = 1; d <= elapsed; d++) {
      final dc = byDay[d] ?? 0;
      cum += dc;
      points.add(BudgetPacePoint(day: d, dayCents: dc, cumCents: cum));
    }
    final remaining = book.budget - expense;
    return BudgetPace(
      budget: book.budget,
      spent: expense,
      elapsedDays: elapsed,
      monthDays: monthDays,
      remainingDays: remainingDays,
      projected: _roundRatio(expense, monthDays, elapsed),
      dailyAvailable: remaining >= 0 && remainingDays > 0
          ? remaining ~/ remainingDays
          : null,
      points: List.unmodifiable(points),
    );
  }

  /// 当前统计范围覆盖的全部自然月（升序），供日历热力图切换月份。
  late final List<(int, int)> heatmapMonths = List.unmodifiable([
    for (
      var cur = DateTime(range.start.year, range.start.month);
      !cur.isAfter(DateTime(range.end.year, range.end.month));
      cur = DateTime(cur.year, cur.month + 1)
    )
      (cur.year, cur.month),
  ]);

  /// 返回指定自然月每天的支出汇总与分位等级（0=无支出，1..6=由浅到深）。
  List<DayExpense> heatmapFor(int year, int month) {
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final sums = <int, int>{};
    final counts = <int, int>{};
    for (final r in rows) {
      if (r.income || r.date.year != year || r.date.month != month) continue;
      sums[r.date.day] = (sums[r.date.day] ?? 0) + r.cents;
      counts[r.date.day] = (counts[r.date.day] ?? 0) + 1;
    }
    final positives = <int>[
      for (var d = 1; d <= daysInMonth; d++)
        if (range.contains(DateTime(year, month, d)) && (sums[d] ?? 0) > 0)
          sums[d]!,
    ]..sort();
    int quantile(double p) =>
        positives[(p * (positives.length - 1)).floor().clamp(
          0,
          positives.length - 1,
        )];
    final cuts = positives.isEmpty
        ? const <int>[]
        : [
            quantile(0.18),
            quantile(0.38),
            quantile(0.58),
            quantile(0.78),
            quantile(0.92),
          ];
    int levelOf(int cents) {
      if (cents <= 0 || positives.isEmpty) return 0;
      if (positives.length == 1) return 4;
      var lv = 1;
      for (final c in cuts) {
        if (cents > c) lv++;
      }
      return lv.clamp(1, 6);
    }

    return List.unmodifiable([
      for (var d = 1; d <= daysInMonth; d++)
        () {
          final date = DateTime(year, month, d);
          final inRange = range.contains(date);
          final c = inRange ? (sums[d] ?? 0) : 0;
          return DayExpense(
            date: date,
            cents: c,
            count: inRange ? (counts[d] ?? 0) : 0,
            inRange: inRange,
            level: inRange ? levelOf(c) : 0,
          );
        }(),
    ]);
  }

  /// 按周一到周日统计实际出现天数、支出总额、笔数与真实日均。
  late final List<WeekdayStat> weekdays = _buildWeekdays();

  List<WeekdayStat> _buildWeekdays() {
    final dayCounts = List.filled(7, 0);
    final totalDays = range.days;
    final firstWeekday = DateTime.utc(
      range.start.year,
      range.start.month,
      range.start.day,
    ).weekday; // 1..7
    final fullWeeks = totalDays ~/ 7;
    final rem = totalDays % 7;
    for (var i = 0; i < 7; i++) {
      dayCounts[i] = fullWeeks;
    }
    for (var i = 0; i < rem; i++) {
      dayCounts[(firstWeekday - 1 + i) % 7]++;
    }
    final sums = List.filled(7, 0);
    final counts = List.filled(7, 0);
    for (final r in rows) {
      if (r.income) continue;
      final idx = r.date.weekday - 1;
      sums[idx] += r.cents;
      counts[idx]++;
    }
    return List.unmodifiable([
      for (var i = 0; i < 7; i++)
        WeekdayStat(
          weekday: i + 1,
          days: dayCounts[i],
          cents: sums[i],
          count: counts[i],
          average: dayCounts[i] == 0
              ? 0
              : _roundRatio(sums[i], 1, dayCounts[i]),
        ),
    ]);
  }

  int get weekdayAverage {
    var sum = 0, days = 0;
    for (final s in weekdays.take(5)) {
      sum += s.cents;
      days += s.days;
    }
    return days == 0 ? 0 : _roundRatio(sum, 1, days);
  }

  int get weekendAverage {
    var sum = 0, days = 0;
    for (final s in weekdays.skip(5)) {
      sum += s.cents;
      days += s.days;
    }
    return days == 0 ? 0 : _roundRatio(sum, 1, days);
  }

  /// 单笔支出金额分档（含下界不含上界）。
  static const _bucketSpecs = <(String, int, int?)>[
    ('<¥20', 0, 2000),
    ('¥20–50', 2000, 5000),
    ('¥50–200', 5000, 20000),
    ('¥200–1k', 20000, 100000),
    ('≥¥1k', 100000, null),
  ];

  late final List<AmountBucket> amountBuckets = () {
    final sums = List.filled(_bucketSpecs.length, 0);
    final counts = List.filled(_bucketSpecs.length, 0);
    for (final r in rows) {
      if (r.income) continue;
      for (var i = 0; i < _bucketSpecs.length; i++) {
        final (_, min, max) = _bucketSpecs[i];
        if (r.cents >= min && (max == null || r.cents < max)) {
          sums[i] += r.cents;
          counts[i]++;
          break;
        }
      }
    }
    return List<AmountBucket>.unmodifiable([
      for (var i = 0; i < _bucketSpecs.length; i++)
        AmountBucket(
          label: _bucketSpecs[i].$1,
          minCents: _bucketSpecs[i].$2,
          maxCents: _bucketSpecs[i].$3,
          cents: sums[i],
          count: counts[i],
        ),
    ]);
  }();

  /// 二八集中度：按二级分类总额降序累计，使用精确整数判断达到 80% 的位置。
  late final List<ParetoItem> pareto = () {
    if (expense == 0) return const <ParetoItem>[];
    final threshold = BigInt.from(expense) * BigInt.from(8);
    var cum = 0;
    var crossed = false;
    final items = <ParetoItem>[];
    for (final g in children) {
      cum += g.cents;
      final reaches = BigInt.from(cum) * BigInt.from(10) >= threshold;
      final justCrossed = !crossed && reaches;
      if (reaches) crossed = true;
      items.add(
        ParetoItem(
          group: g,
          cumulativeCents: cum,
          reachesEighty: reaches,
          crossedEighty: justCrossed,
        ),
      );
    }
    return List<ParetoItem>.unmodifiable(items);
  }();

  int get paretoCount {
    final idx = pareto.indexWhere((p) => p.crossedEighty);
    return idx == -1 ? 0 : idx + 1;
  }
}
