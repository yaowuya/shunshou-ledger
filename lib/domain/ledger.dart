import 'dart:convert';
import 'dart:math';

import 'package:characters/characters.dart';

typedef Json = Map<String, dynamic>;
const maxCents = 99999999999;
const maxNoteLength = 2000;
final _random = Random.secure();
String uid() =>
    '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';
String two(int n) => n.toString().padLeft(2, '0');
String isoDay(DateTime date) =>
    '${date.year}-${two(date.month)}-${two(date.day)}';
String clock(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);

/// 按流水原本的日历读数分组，不转时区，也不为每笔流水构造本地午夜。
int dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;
String dayTitle(DateTime d) =>
    '${d.month}月${d.day}日 · 周${'一二三四五六日'[d.weekday - 1]}';

int? parseCents(String text) {
  final m = RegExp(r'^(\d{1,9})(?:\.(\d{0,2}))?$').firstMatch(text.trim());
  if (m == null) return null;
  return int.parse(m[1]!) * 100 + int.parse((m[2] ?? '').padRight(2, '0'));
}

String decimal(int cents) =>
    '${cents < 0 ? '-' : ''}${cents.abs() ~/ 100}.${two(cents.abs() % 100)}';
String money(int cents, {bool signed = false, bool whole = false}) {
  final digits = (cents.abs() ~/ 100).toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  final prefix = cents < 0
      ? '-'
      : signed
      ? '+'
      : '';
  return '$prefix¥$digits${whole && cents % 100 == 0 ? '' : '.${two(cents.abs() % 100)}'}';
}

// Ledger entries describe local calendar readings, not instants to be
// translated when travelling. A DST gap can make a valid wall time impossible
// in the current zone. In that case keep its components in a UTC container.
String wallStamp(DateTime d) =>
    d.toIso8601String().replaceFirst(RegExp(r'Z$'), '');
// 夏令时缺口的 UTC 容器和正常本地时间混排时，按原始日历读数而非瞬时先后。
int compareWall(DateTime a, DateTime b) {
  if (a.isUtc == b.isUtc) return a.compareTo(b);
  return wallStamp(a).compareTo(wallStamp(b));
}

DateTime parseWall(String text) {
  final local = DateTime.parse(text);
  if (!local.isUtc && wallStamp(local) == text) return local;
  final neutral = DateTime.tryParse('${text}Z');
  if (neutral == null || wallStamp(neutral) != text) {
    throw const FormatException('记录日期无效');
  }
  return neutral;
}

class DateSpan {
  DateSpan(DateTime start, DateTime end, {this.byMonth = false})
    : start = day(start),
      end = day(end) {
    if (this.end.isBefore(this.start)) {
      throw const FormatException('结束日期早于开始日期');
    }
  }
  final DateTime start, end;
  final bool byMonth;
  late final _first = dayKey(start), _last = dayKey(end);
  bool contains(DateTime d) {
    final key = dayKey(d);
    return key >= _first && key <= _last;
  }

  int get days =>
      DateTime.utc(
        end.year,
        end.month,
        end.day,
      ).difference(DateTime.utc(start.year, start.month, start.day)).inDays +
      1;
  String get label => '${isoDay(start)} 至 ${isoDay(end)}';
}

/// 从给定日期所在月的第一天到当天，含首尾两个自然日。
DateSpan monthToDate(DateTime d) => DateSpan(DateTime(d.year, d.month), d);

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.icon,
    required this.income,
    this.parentId,
  });
  final String id, name, icon;
  final bool income;
  final String? parentId;
  bool get primary => parentId == null;
  Json toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    'income': income,
    'parentId': parentId,
  };
  factory Category.fromJson(Json j) => Category(
    id: j['id'],
    name: j['name'],
    icon: j['icon'],
    income: j['income'],
    parentId: j['parentId'],
  );
}

class Catalog {
  static final icons = <String, ({String name, String svg, String tone})>{};
  static late final List<Category> defaults;
  static bool _ready = false;
  static void load(String data) {
    if (_ready) return;
    final categories = <Category>[];
    final groups = (jsonDecode(data) as List).cast<Json>();
    for (final (i, g) in groups.indexed) {
      final id = 'group$i';
      final items = (g['items'] as List).cast<Json>();
      categories.add(
        Category(id: id, name: g['name'], income: g['income'], icon: '$id.0'),
      );
      for (final (j, item) in items.indexed) {
        final code = '$id.$j';
        icons[code] = (
          name: item['name'] as String,
          svg: item['svg'] as String,
          tone: item['tone'] as String,
        );
        categories.add(
          Category(
            id: code,
            name: item['name'],
            income: g['income'],
            parentId: id,
            icon: code,
          ),
        );
      }
    }
    defaults = List.unmodifiable(categories);
    _ready = true;
  }
}

class Tx {
  const Tx({
    required this.id,
    required this.categoryId,
    required this.income,
    required this.cents,
    required this.date,
    this.note = '',
    this.conflictOf,
  });
  final String id, categoryId, note;

  /// Explicit provenance avoids interpreting IDs from other bookkeeping software.
  final String? conflictOf;
  final int cents;
  final bool income;
  final DateTime date;
  Json toJson() => {
    'id': id,
    'categoryId': categoryId,
    'income': income,
    'cents': cents,
    'date': wallStamp(date),
    'note': note,
    if (conflictOf != null) 'conflictOf': conflictOf,
  };
  factory Tx.fromJson(Json j) {
    final date = parseWall(j['date']);
    return Tx(
      id: j['id'],
      categoryId: j['categoryId'],
      income: j['income'],
      cents: j['cents'],
      date: date,
      note: j['note'],
      conflictOf: j['conflictOf'],
    );
  }
}

extension Totals on Iterable<Tx> {
  int total(bool income) =>
      fold(0, (n, r) => n + (r.income == income ? r.cents : 0));
}

class Book {
  Book({
    required this.id,
    required this.name,
    required this.created,
    required List<Category> categories,
    required List<Tx> rows,
    this.budget = 0,
    this.catalogSource,
  }) : categories = List.unmodifiable(categories),
       rows = List.unmodifiable(rows) {
    _validate();
  }
  final String id, name;
  final DateTime created;
  final String? catalogSource;
  String get catalogId => catalogSource ?? id;
  final int budget;
  final List<Category> categories;
  final List<Tx> rows;
  late final _categoryById = {for (final c in categories) c.id: c};
  Category cat(String id) => _categoryById[id]!;
  Category parent(Tx tx) => cat(cat(tx.categoryId).parentId!);

  /// 每个 Book 都是独立的只读快照。派生索引按需生成，不改变持久化顺序。
  late final List<Tx> rowsByTime = List.unmodifiable(
    rows.toList()..sort((a, b) => compareWall(b.date, a.date)),
  );
  late final _groups = {
    for (final income in [false, true])
      income: List<Category>.unmodifiable(
        categories.where((c) => c.primary && c.income == income),
      ),
  };
  late final _children = _indexChildren();
  Map<String, List<Category>> _indexChildren() {
    final byParent = <String, List<Category>>{};
    for (final c in leaves) {
      (byParent[c.parentId!] ??= []).add(c);
    }
    byParent.updateAll((_, children) => List.unmodifiable(children));
    return byParent;
  }

  List<Category> groups(bool income) => _groups[income]!;
  List<Category> children(String id) => _children[id] ?? const [];
  Iterable<Category> get leaves => categories.where((c) => !c.primary);

  late final _usage = _countUsage();
  ({Map<String, int> counts, Map<String, DateTime> latestExpense})
  _countUsage() {
    final counts = <String, int>{};
    final latest = <String, DateTime>{};
    for (final tx in rows) {
      final id = tx.categoryId;
      final group = cat(id).parentId!;
      counts[id] = (counts[id] ?? 0) + 1;
      counts[group] = (counts[group] ?? 0) + 1;
      if (!tx.income &&
          (latest[id] == null || compareWall(tx.date, latest[id]!) > 0)) {
        latest[id] = tx.date;
      }
    }
    return (counts: counts, latestExpense: latest);
  }

  int usageCount(String categoryId) => _usage.counts[categoryId] ?? 0;

  /// 按本地时间预选原有三餐分类。改名或调序后仍按编号识别，已删除则跳过。
  Category? mealAt(DateTime localTime) {
    final id = switch (localTime.hour) {
      < 11 => 'group0.0',
      < 17 => 'group0.1',
      _ => 'group0.2',
    };
    final meal = _categoryById[id];
    return meal == null || meal.income || meal.primary ? null : meal;
  }

  /// 只统计当前账本的支出。笔数相同优先最近用过的分类，余位按常见场景补齐。
  List<Category> get commonExpenses {
    final counts = _usage.counts;
    final latest = _usage.latestExpense;
    final ranked = latest.keys.toList()
      ..sort((a, b) {
        final frequency = counts[b]!.compareTo(counts[a]!);
        if (frequency != 0) return frequency;
        final recent = compareWall(latest[b]!, latest[a]!);
        return recent != 0 ? recent : a.compareTo(b);
      });
    const recommended = [
      'group0.0', 'group0.1', 'group0.2', 'group1.0', // 三餐、日常用品
      'group1.1', 'group2.0', 'group1.3', 'group14.1', // 买菜、打车、零食、医疗
      'group2.1', 'group1.5', 'group3.0', 'group13.0', // 地铁、水果、超市购物、手机话费
    ];
    final available = {
      for (final c in leaves)
        if (!c.income) c.id: c,
    };
    return {...ranked, ...recommended, ...available.keys}
        .map((id) => available[id])
        .whereType<Category>()
        .take(12)
        .toList(growable: false);
  }

  Book copyWith({
    int? budget,
    List<Category>? categories,
    List<Tx>? rows,
    String? catalogSource,
  }) => Book(
    id: id,
    name: name,
    created: created,
    budget: budget ?? this.budget,
    catalogSource: catalogSource ?? this.catalogSource,
    categories: categories ?? this.categories,
    rows: rows ?? this.rows,
  );

  /// 新账本没有流水。预算为零表示尚未设置，不参与进度计算。
  factory Book.empty(String name, {DateTime? now}) => Book(
    id: uid(),
    name: name.trim(),
    created: now ?? DateTime.now(),
    categories: Catalog.defaults,
    rows: const [],
  );

  void _validate() {
    if (id.isEmpty ||
        name.trim().isEmpty ||
        name.length > 48 ||
        (budget != 0 && budget < 10000) ||
        budget > maxCents) {
      throw const FormatException('请检查账本名称和月预算');
    }
    final names = <(bool, String?, String)>{};
    if (_categoryById.length != categories.length) {
      throw const FormatException('分类编号重复');
    }
    for (final c in categories) {
      final p = _categoryById[c.parentId];
      if (c.name.trim().isEmpty ||
          c.name.length > 40 ||
          c.id.isEmpty ||
          !Catalog.icons.containsKey(c.icon)) {
        throw const FormatException('请检查分类名称和图标');
      }
      if (!c.primary && (p == null || !p.primary || p.income != c.income)) {
        throw const FormatException('分类归属无效');
      }
      if (!names.add((c.income, c.parentId, c.name.trim().toLowerCase()))) {
        throw const FormatException('该分类名称已存在');
      }
    }
    final ids = <String>{};
    for (final tx in rows) {
      final c = _categoryById[tx.categoryId];
      if (c == null || c.primary || c.income != tx.income) {
        throw const FormatException('账单与分类不匹配，请保留已使用的分类');
      }
      if (tx.cents <= 0 ||
          tx.cents > maxCents ||
          (tx.note.length > maxNoteLength &&
              tx.note.characters.length > maxNoteLength) ||
          tx.date.year < 1900 ||
          tx.date.year > 2100 ||
          tx.id.isEmpty ||
          !ids.add(tx.id)) {
        throw const FormatException('账单金额、日期、备注或编号无效');
      }
    }
  }

  Json toJson() => {
    'id': id,
    'name': name,
    'created': wallStamp(created),
    if (catalogId != id) 'catalogSource': catalogId,
    'budget': budget,
    'categories': categories.map((c) => c.toJson()).toList(),
    'rows': rows.map((tx) => tx.toJson()).toList(),
  };
  factory Book.fromJson(Json j) => Book(
    id: j['id'],
    name: j['name'],
    created: parseWall(j['created']),
    catalogSource: j['catalogSource'],
    budget: j['budget'],
    categories: (j['categories'] as List)
        .cast<Json>()
        .map(Category.fromJson)
        .toList(),
    rows: (j['rows'] as List).cast<Json>().map(Tx.fromJson).toList(),
  );
}
