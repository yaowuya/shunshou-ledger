import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:csv/csv.dart';

import 'ledger.dart';

class ImportPlan {
  ImportPlan({
    required this.merged,
    required this.replaced,
    required this.added,
    required this.duplicates,
    required this.addedCategories,
    required this.includesSettings,
  });

  final Book merged, replaced;
  final int added, duplicates, addedCategories;

  /// 预览以实际解析格式为准。只有完整 JSON 结构会替换预算和分类配置。
  final bool includesSettings;
}

class Backup {
  static String filename(Book book, {required bool csv, int? year}) {
    final name = book.name.trim().replaceAll(
      RegExp(r'[^\p{L}\p{N}_-]+', unicode: true),
      '_',
    );
    final now = DateTime.now();
    final stamp =
        '${isoDay(now)}_${two(now.hour)}${two(now.minute)}${two(now.second)}';
    return '顺手记_${name}_${year ?? '全部'}_$stamp.${csv ? 'csv' : 'json'}';
  }

  static Future<Directory> _directory(Directory directory, Book book) async {
    // Encoding, rather than stripping characters, keeps IDs distinct even on
    // case-insensitive filesystems and prevents path separators in IDs.
    final key = utf8
        .encode(book.id)
        .map((v) => v.toRadixString(16).padLeft(2, '0'))
        .join();
    final path = '${directory.path}${Platform.pathSeparator}backups-$key';
    if (await FileSystemEntity.type(path, followLinks: false) ==
        FileSystemEntityType.link) {
      throw const FileSystemException('备份目录不能是链接');
    }
    return Directory(path);
  }

  static final _safeName = RegExp(
    r'^(?!(?:con|prn|aux|nul|com\p{N}|lpt\p{N})\.)[\p{L}\p{N}_-]+(?: [\p{L}\p{N}_-]+)*\.(?:json|csv)$',
    unicode: true,
    caseSensitive: false,
  );

  static Future<File> snapshot(
    Directory directory,
    Book book,
    String filename,
    Uint8List bytes,
  ) async {
    if (!_safeName.hasMatch(filename) || utf8.encode(filename).length > 255) {
      throw const FormatException('备份文件名无效，请使用安全的 JSON 或 CSV 文件名');
    }
    if (bytes.isEmpty) throw const FormatException('无法保存空文件');
    final root = await _directory(directory, book);
    await root.create(recursive: true);
    // Unique subdirectories allow even concurrent exports to retain their name.
    final slot = await root.createTemp(
      '${DateTime.now().microsecondsSinceEpoch}-',
    );
    final prefix = '${slot.path}${Platform.pathSeparator}';
    try {
      final tmp = await File('$prefix.part').writeAsBytes(bytes, flush: true);
      return await tmp.rename('$prefix$filename');
    } on FileSystemException {
      await slot.delete(recursive: true);
      rethrow;
    }
  }

  static Future<List<File>> history(Directory directory, Book book) async {
    final root = await _directory(directory, book);
    if (!await root.exists()) return [];
    final files = <File>[];
    await for (final item in root.list(recursive: true, followLinks: false)) {
      if (item is File && _safeName.hasMatch(item.uri.pathSegments.last)) {
        files.add(item);
      }
    }
    // The slot's creation timestamp comes before the file name in each path.
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  static Uint8List encode(Book book, {required bool csv, int? year}) {
    if (year != null) {
      book = book.copyWith(
        rows: book.rows.where((t) => t.date.year == year).toList(),
      );
    }
    if (csv) return _Csv.encode(book);
    return utf8.encode(jsonEncode({'version': 1, 'book': book.toJson()}));
  }

  static Book _readJson(String text) {
    final Object? data;
    try {
      // Each parsed member triggers a reviver call, even if a later key
      // shadows it. Count before/after materializing each object.
      var fields = 0;
      data = jsonDecode(
        text,
        reviver: (key, value) {
          if (key is String) fields++;
          if (value is Map) fields -= value.length;
          if (value is String && value.contains('\u0000')) {
            throw const FormatException();
          }
          return value;
        },
      );
      if (fields != 0) throw const FormatException();
    } on FormatException {
      throw const FormatException('JSON 文件已损坏，请选择完整的备份');
    }
    if (data is! Json || data['version'] is! int || data['version'] != 1) {
      throw const FormatException('不支持的 JSON 备份格式或版本');
    }
    try {
      final json = data['book'] as Json;
      return Book.fromJson(json);
    } on TypeError {
      throw const FormatException('JSON 备份缺少必要字段或字段类型错误');
    } on FormatException catch (e) {
      if (e.source == null) rethrow;
      throw const FormatException('JSON 备份中的日期无效');
    }
  }

  static ImportPlan preview(Book current, Uint8List bytes) {
    final String text;
    try {
      text = utf8.decode(bytes).trimLeft();
    } on FormatException {
      throw const FormatException('无法读取文件，请选择 UTF-8 编码的 JSON 或 CSV');
    }
    if (text.isEmpty) throw const FormatException('备份文件为空');
    final json = text.startsWith('{') || text.startsWith('[');
    final (source, hasIds) = json
        ? (_readJson(text), true)
        : _Csv.read(current, text);
    if (!json && source.rows.isEmpty) {
      throw const FormatException('文件中没有可导入的流水');
    }
    final replaced = current.copyWith(
      budget: source.budget,
      catalogSource: source.catalogId,
      categories: source.categories,
      rows: source.rows,
    );
    final catalog = _Categories(current.categories);
    final ids = <String, String>{};
    final existing = {for (final c in current.categories) c.id: c};
    // A rename or a move within a book keeps the same category ID.
    for (final primary in [true, false]) {
      for (final c in source.categories.where((c) => c.primary == primary)) {
        final local = existing[c.id];
        if ((source.catalogId == current.catalogId || !json) &&
            local != null &&
            local.income == c.income &&
            local.primary == c.primary) {
          ids[c.id] = local.id;
          continue;
        }
        ids[c.id] = catalog.resolve(
          c.income,
          c.name,
          c.icon,
          id: c.id,
          parent: ids[c.parentId],
        );
      }
    }
    final rows = [...current.rows];
    // An exported CSV has transaction IDs but no stable category IDs.
    // Keep local category edits for an otherwise unchanged, identified row.
    (String, bool, int, DateTime, String) key(Tx t, String category) =>
        (hasIds && !json ? '' : category, t.income, t.cents, t.date, t.note);
    final known = {for (final t in current.rows) t.id: key(t, t.categoryId)};
    final seen = hasIds ? null : known.values.toSet();
    final incoming = {for (final t in source.rows) t.id};
    // External IDs are opaque, including any '~1' suffix. Only copies
    // explicitly produced during a previous merge carry conflict provenance.
    final copies = {
      for (final t in current.rows)
        if (t.conflictOf != null) (t.conflictOf!, key(t, t.categoryId)),
    };
    for (final tx in source.rows) {
      final category = ids[tx.categoryId]!;
      final content = key(tx, category);
      if (seen != null && !seen.add(content)) continue;
      if (hasIds && copies.contains((tx.id, content))) continue;
      if (known[tx.id] == content) continue;
      final conflict = known.containsKey(tx.id);
      var id = tx.id;
      if (conflict) {
        do {
          id = uid();
        } while (incoming.contains(id) || known.containsKey(id));
      }
      rows.add(
        Tx(
          id: id,
          conflictOf: conflict ? tx.id : tx.conflictOf,
          categoryId: category,
          income: tx.income,
          cents: tx.cents,
          date: tx.date,
          note: tx.note,
        ),
      );
    }
    final added = rows.length - current.rows.length;
    if (!json) {
      final used = rows.map((r) => r.categoryId).toSet();
      final parents = {
        for (final c in catalog.all)
          if (used.contains(c.id)) c.parentId,
      };
      catalog.all.removeWhere(
        (c) =>
            !existing.containsKey(c.id) &&
            !used.contains(c.id) &&
            !parents.contains(c.id),
      );
    }
    return ImportPlan(
      merged: current.copyWith(categories: catalog.all, rows: rows),
      replaced: replaced,
      added: added,
      duplicates: source.rows.length - added,
      addedCategories: catalog.all.length - current.categories.length,
      includesSettings: json,
    );
  }
}

class _Csv {
  static const header = ['交易类型', '日期', '分类', '子分类', '金额', '备注', '流水编号'];
  static const originColumn = '冲突来源编号';
  static const conflictHeader = [...header, originColumn];

  // CSV quoting alone doesn't prevent spreadsheet formula evaluation. Escape
  // literal leading apostrophes too so our own exports are reversible.
  static final _prefix = RegExp(r"^(?:'|\s*[=+@＝＋－＠\t\r\n-])");
  static String _protect(String text) =>
      _prefix.hasMatch(text) ? "'$text" : text;

  static Uint8List encode(Book book) {
    // 普通账本仍导出七列；冲突副本需保留来源，才能在恢复后识别原文件。
    final withOrigins = book.rows.any((t) => t.conflictOf != null);
    final text = const ListToCsvConverter().convert([
      withOrigins ? conflictHeader : header,
      for (final t in book.rows)
        [
          t.income ? '收入' : '支出',
          wallStamp(t.date).replaceFirst('T', ' '),
          _protect(book.parent(t).name),
          _protect(book.cat(t.categoryId).name),
          decimal(t.cents),
          _protect(t.note),
          _protect(t.id),
          if (withOrigins) _protect(t.conflictOf ?? ''),
        ],
    ]);
    return utf8.encode('\uFEFF$text');
  }

  // csv 6's allowInvalid=false only catches an unterminated final field.
  // Require the whole field, including the separator, to match at this offset.
  // CR/LF in quoted fields must never be normalized along with line endings.
  static Iterable<List<String>> _records(String text) sync* {
    final field = RegExp(
      r'(?:"([^"\x00]*(?:""[^"\x00]*)*)"|([^",\r\n\x00]*))(,|\r?\n|$)',
    );
    var offset = 0;
    var row = <String>[];
    var number = 1;
    while (true) {
      final match = field.matchAsPrefix(text, offset);
      if (match == null) throw FormatException('CSV 第 $number 行引号或字符无效');
      row.add(match[1]?.replaceAll('""', '"') ?? match[2]!);
      offset = match.end;
      if (match[3] == ',') continue;
      yield row;
      if (offset == text.length) return;
      number++;
      row = <String>[];
    }
  }

  static (Book, bool) read(Book current, String text) {
    final table = _records(text);
    final labels = table.first;
    const aliases = {
      '收支': '交易类型',
      '类型': '交易类型',
      '时间': '日期',
      '交易日期': '日期',
      '一级分类': '分类',
      '二级分类': '子分类',
      '金额(元)': '金额',
      '金额（元）': '金额',
      '流水ID': '流水编号',
      'ID': '流水编号',
    };
    final columns = <String, int>{};
    for (final (index, value) in labels.indexed) {
      final name = aliases[value.trim()] ?? value.trim();
      if (!conflictHeader.contains(name)) continue;
      if (columns.containsKey(name)) throw FormatException('CSV 表头中「$name」重复');
      columns[name] = index;
    }
    for (final name in ['交易类型', '日期', '分类', '金额']) {
      if (!columns.containsKey(name)) throw FormatException('CSV 表头缺少「$name」');
    }
    final layout = columns.containsKey(originColumn) ? conflictHeader : header;
    final ownFormat = labels.join(',') == layout.join(',');
    final catalog = _Categories(current.categories);
    // Only flat files omit the parent/child distinction. With two columns,
    // the first column always names the parent, even when a child is blank.
    final uniqueLeaves = <(bool, String), String?>{};
    if (!columns.containsKey('子分类')) {
      for (final c in current.leaves) {
        final key = (c.income, c.name.trim().toLowerCase());
        uniqueLeaves.update(key, (_) => null, ifAbsent: () => c.id);
      }
    }
    final rows = <Tx>[];
    for (final (index, line) in table.indexed.skip(1)) {
      Never invalid(String message) =>
          throw FormatException('CSV 第 ${index + 1} 行$message');
      if (line.length != labels.length) invalid('列数与表头不符');
      String value(String name) {
        final column = columns[name];
        if (column == null) return '';
        final raw = line[column];
        if (ownFormat &&
            raw.startsWith("'") &&
            _prefix.hasMatch(raw.substring(1))) {
          return raw.substring(1);
        }
        return raw;
      }

      final income = switch (value('交易类型').trim()) {
        '收入' => true,
        '支出' => false,
        _ => invalid('交易类型应为收入或支出'),
      };
      final date = _date(value('日期').trim());
      if (date == null) invalid('日期或时间无效');
      final amount = value('金额').trim();
      final match = RegExp(
        r'^([+-]?)[¥￥]?(\d+|\d{1,3}(?:,\d{3})+)(\.\d{1,2})?$',
      ).firstMatch(amount);
      if (match == null || income && match[1] == '-') invalid('金额格式无效');
      final cents = parseCents(
        match[2]!.replaceAll(',', '') + (match[3] ?? ''),
      );
      if (cents == null || cents == 0) invalid('金额超出范围');
      final group = value('分类').trim();
      final sub = value('子分类').trim();
      if (group.isEmpty) invalid('分类为空');
      var category = uniqueLeaves[(income, group.toLowerCase())];
      if (category == null) {
        final icon = Catalog.icons.keys.first;
        final parent = catalog.resolve(income, group, icon);
        category = catalog.resolve(
          income,
          sub.isEmpty ? group : sub,
          icon,
          parent: parent,
        );
      }
      final id = value('流水编号');
      final origin = value(originColumn);
      if (origin.isNotEmpty && (id.isEmpty || origin == id)) {
        invalid('冲突来源编号需要不同的流水编号');
      }
      rows.add(
        Tx(
          id: columns.containsKey('流水编号') ? id : uid(),
          conflictOf: origin.isEmpty ? null : origin,
          income: income,
          date: date,
          categoryId: category,
          cents: cents,
          note: value('备注'),
        ),
      );
    }
    return (
      current.copyWith(categories: catalog.all, rows: rows),
      columns.containsKey('流水编号'),
    );
  }

  static DateTime? _date(String value) {
    final m = RegExp(
      r'^(\d{4})([-/])(\d{1,2})\2(\d{1,2})(?:[ T](\d{1,2}):(\d{2})(?::(\d{2})(?:\.(\d{1,6}))?)?)?$',
    ).firstMatch(value);
    if (m == null) return null;
    int part(int i) => int.parse(m[i] ?? '0');
    final fraction = int.parse((m[8] ?? '').padRight(6, '0'));
    final date = DateTime.utc(
      part(1),
      part(3),
      part(4),
      part(5),
      part(6),
      part(7),
      fraction ~/ 1000,
      fraction % 1000,
    );
    if (date.year != part(1) ||
        date.month != part(3) ||
        date.day != part(4) ||
        date.hour != part(5) ||
        date.minute != part(6) ||
        date.second != part(7)) {
      return null;
    }
    return parseWall(wallStamp(date));
  }
}

class _Categories {
  _Categories(List<Category> initial) : all = [...initial] {
    for (final c in initial) {
      _ids.add(c.id);
      _names[(c.income, c.parentId, c.name.trim().toLowerCase())] = c.id;
    }
  }

  final List<Category> all;
  final _ids = <String>{};
  final _names = <(bool, String?, String), String>{};

  String resolve(
    bool income,
    String name,
    String icon, {
    String? id,
    String? parent,
  }) {
    final key = (income, parent, name.trim().toLowerCase());
    return _names.putIfAbsent(key, () {
      final code = id != null && !_ids.contains(id) ? id : uid();
      _ids.add(code);
      all.add(
        Category(
          id: code,
          name: name,
          icon: icon,
          income: income,
          parentId: parent,
        ),
      );
      return code;
    });
  }
}
