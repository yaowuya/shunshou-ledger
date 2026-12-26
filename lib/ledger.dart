import 'dart:convert';
import 'dart:math';

typedef Json = Map<String, dynamic>;
const maxCents = 99999999999;
final _random = Random.secure();
String uid() =>
    '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';
String two(int n) => n.toString().padLeft(2, '0');
String isoDay(DateTime date) =>
    '${date.year}-${two(date.month)}-${two(date.day)}';
String clock(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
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
  DateSpan(DateTime start, DateTime end) : start = day(start), end = day(end) {
    if (this.end.isBefore(this.start)) {
      throw const FormatException('结束日期早于开始日期');
    }
  }
  final DateTime start, end;
  bool contains(DateTime d) {
    final localDay = day(d);
    return !localDay.isBefore(start) && !localDay.isAfter(end);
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
    this.budget = 1000000,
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
  List<Category> groups(bool income) =>
      categories.where((c) => c.primary && c.income == income).toList();
  List<Category> children(String id) =>
      categories.where((c) => c.parentId == id).toList();
  Iterable<Category> get leaves => categories.where((c) => !c.primary);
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
  factory Book.empty(String name) => Book(
    id: uid(),
    name: name.trim(),
    created: DateTime.now(),
    categories: Catalog.defaults,
    rows: const [],
  );
  factory Book.demo(DateTime now) {
    final rows = <Tx>[];
    void add(
      int ago,
      int hour,
      int minute,
      String sub,
      int cents, [
      String note = '',
    ]) {
      final date = DateTime(now.year, now.month, now.day - ago, hour, minute);
      rows.add(
        Tx(
          id: 'sample-${rows.length}',
          categoryId: Catalog.defaults
              .firstWhere((c) => c.name == sub && !c.primary)
              .id,
          income: false,
          cents: cents,
          date: date,
          note: note,
        ),
      );
    }

    add(0, 20, 57, '日常用品', 2940, '家庭日常补货');
    add(0, 18, 52, '早餐', 700);
    add(0, 18, 51, '零食', 1650);
    add(1, 22, 31, '医疗', 18500);
    add(1, 11, 7, '柴米油盐', 18700);
    add(1, 9, 14, '手机话费', 9500);
    return Book(
      id: 'demo',
      name: '家庭账本',
      created: day(rows.last.date),
      categories: Catalog.defaults,
      rows: rows,
    );
  }
  void _validate() {
    if (id.isEmpty ||
        name.trim().isEmpty ||
        name.length > 48 ||
        budget < 10000 ||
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
          tx.note.length > 2000 ||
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
