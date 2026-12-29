import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/backup.dart';
import 'package:shunshou_ledger/data/local/backup_files.dart';
import 'package:shunshou_ledger/domain/ledger.dart';

Book book({
  String id = 'local',
  String name = '我的账本',
  List<Category>? categories,
  List<Tx> rows = const [],
  int budget = 1000000,
}) => Book(
  id: id,
  name: name,
  created: DateTime(2024, 8, 1),
  budget: budget,
  categories: categories ?? Catalog.defaults,
  rows: rows,
);

Tx expense(String id, {String? category, String note = '', int year = 2026}) =>
    Tx(
      id: id,
      categoryId:
          category ??
          Catalog.defaults.firstWhere((c) => !c.primary && !c.income).id,
      income: false,
      cents: 1203,
      date: DateTime(year, 1, 1, 0, 0, 7, 15, 236),
      note: note,
    );

final invalidFile = throwsA(
  isA<FormatException>().having(
    (e) => e.message,
    '中文说明',
    contains(RegExp('[一-龥]')),
  ),
);

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );

  test('合并预览说明流水与分类的不同变动，覆盖 JSON 会明确预算和分类范围', () {
    final local = book(budget: 1500000);
    final source = local.copyWith(
      budget: 600000,
      categories: [
        ...local.categories,
        Category(
          id: 'new',
          name: '通勤',
          icon: Catalog.icons.keys.first,
          income: false,
        ),
      ],
    );
    final plan = Backup.preview(local, Backup.encode(source, csv: false));
    expect(plan.added, 0);
    expect(plan.addedCategories, 1);
    expect(plan.includesSettings, true);
    final csv = Backup.preview(
      local,
      Backup.encode(book(rows: [expense('new')]), csv: true),
    );
    expect(csv.includesSettings, false);
    expect(csv.addedCategories, 0);
  });

  test('空文件、未知版本与损坏的 JSON 会给出中文提示，没有部分导入', () {
    final local = book(rows: [expense('old')]);
    final before = local.toJson();
    Uint8List jsonFile(Json data, {int version = 1}) =>
        utf8.encode(jsonEncode({'version': version, 'book': data}));
    final valid = book(rows: [expense('valid')]).toJson();
    for (final input in [
      Uint8List(0),
      Uint8List.fromList([0xff, 0xfe, 0]),
      utf8.encode('  '),
      utf8.encode('{'),
      utf8.encode('[]'),
      utf8.encode('{}'),
      jsonFile(valid, version: 2),
      jsonFile({...valid, 'rows': null}),
      jsonFile({...valid, 'budget': '10000'}),
      jsonFile({...valid, 'created': '2026-02-30T00:00:00.000'}),
      for (final patch in [
        {'cents': 0},
        {'cents': maxCents + 1},
        {'cents': 1.5},
        {'id': 'valid'},
        {'categoryId': 'missing'},
        {'income': true},
        {'date': '2025-02-29T00:00:00.000'},
        {'date': 'x'},
      ])
        jsonFile({
          ...valid,
          'rows': [
            expense('valid').toJson(),
            {...expense('bad').toJson(), ...patch},
          ],
        }),
    ]) {
      expect(() => Backup.preview(local, input), invalidFile);
    }
    expect(local.toJson(), before);
  });

  test('跨账本恢复、改分类名后再次合并同一文件不能重复入账', () {
    final bytes = Backup.encode(
      book(id: 'source', rows: [expense('a')]),
      csv: false,
    );
    final restored = Backup.preview(book(id: 'new'), bytes).replaced;
    final id = restored.rows.single.categoryId;
    final renamed = restored.copyWith(
      categories: [
        for (final c in restored.categories)
          if (c.id == id)
            Category(
              id: c.id,
              name: '早饭',
              icon: c.icon,
              parentId: c.parentId,
              income: c.income,
            )
          else
            c,
      ],
    );
    final again = Backup.preview(Book.fromJson(renamed.toJson()), bytes);
    expect(again.duplicates, 1);
    expect(again.merged.rows.total(false), 1203);
    expect(again.merged.categories.length, renamed.categories.length);
  });
  test('外部 CSV 带波浪号的流水号不视作内部冲突副本', () {
    Uint8List file(String row) => utf8.encode('交易类型,日期,分类,金额,流水编号\n$row');
    final first = Backup.preview(
      book(),
      file('支出,2026-12-01,早餐,10,a~1'),
    ).merged;
    final second = Backup.preview(first, file('支出,2026-12-01,晚餐,10,a')).merged;
    expect(second.rows.total(false), 2000);
  });
  test('空账本的合法 JSON 可恢复预算和分类', () {
    final source = book(budget: 123456);
    final target = book(rows: [expense('before')]);
    final preview = Backup.preview(target, Backup.encode(source, csv: false));
    expect(preview.replaced.budget, 123456);
    expect(preview.replaced.rows, isEmpty);
    expect(preview.merged.rows.single.id, 'before');
  });
  test('拒绝 JSON 重复字段与空字符，避免改写原金额或生成无效 CSV', () {
    final source = book(rows: [expense('a')]);
    final text = utf8.decode(Backup.encode(source, csv: false));
    for (final broken in [
      text.replaceFirst('"cents":1203', '"cents":1203,"cents":1'),
      text.replaceFirst('"rows":', '"rows":[],"rows":'),
      text.replaceFirst('"note":""', r'"note":"a\u0000b"'),
    ]) {
      expect(() => Backup.preview(source, utf8.encode(broken)), invalidFile);
    }
  });
  for (final csv in [false, true]) {
    test('分类改名后合并旧备份不重复计入或增加旧分类 csv=$csv', () {
      final old = book(rows: [expense('x')]);
      final id = old.rows.first.categoryId;
      final current = old.copyWith(
        categories: [
          for (final c in old.categories)
            if (c.id == id)
              Category(
                id: id,
                name: '新名称',
                parentId: c.parentId,
                income: c.income,
                icon: c.icon,
              )
            else
              c,
        ],
      );
      final result = Backup.preview(current, Backup.encode(old, csv: csv));
      expect(result.duplicates, 1);
      expect(result.merged.toJson(), current.toJson());
    });
    test('冲突版本删除中间编号仍能正确去重 csv=$csv', () {
      final target = book(rows: [expense('x', note: 'x')]);
      final intermediate = Backup.preview(
        target,
        Backup.encode(
          book(rows: [expense('x', note: '中间')]),
          csv: csv,
        ),
      ).merged;
      final source = book(rows: [expense('x', note: '新内容')]);
      final third = Backup.preview(
        intermediate,
        Backup.encode(source, csv: csv),
      ).merged;
      final current = third.copyWith(
        rows: third.rows.where((r) => r.note != '中间').toList(),
      );
      final result = Backup.preview(current, Backup.encode(source, csv: csv));
      expect(result.duplicates, 1);
      expect(result.merged.rows.length, 2);
    });
  }

  test('JSON 覆盖保留当前账本身份，恢复全部自定义分类、图标、顺序、预算和流水', () {
    final target = book(rows: [expense('old')]);
    final group = Category(
      id: 'g',
      name: '露营',
      icon: Catalog.icons.keys.first,
      income: false,
    );
    final leaf = Category(
      id: 's',
      name: '帐篷',
      icon: Catalog.icons.keys.last,
      income: false,
      parentId: 'g',
    );
    final source = Book(
      id: 'source',
      name: '假期',
      created: DateTime(2025, 7, 1),
      budget: 321456,
      categories: [leaf, group, ...Catalog.defaults],
      rows: [expense('new', category: 's', note: '双人帐')],
    );
    final bytes = Backup.encode(source, csv: false);
    final restored = Backup.preview(target, bytes).replaced;
    expect(restored.toJson(), {
      ...source.toJson(),
      'catalogSource': source.id,
      'id': 'local',
      'name': '我的账本',
      'created': '2024-08-01T00:00:00.000',
    });
    expect(target.rows.single.id, 'old');
  });

  test('合并按收支和两级名称归类，分类编号冲突或子类移组时不改变原账本', () {
    final icon = Catalog.icons.keys.first;
    final alt = Catalog.icons.keys.last;
    final local = book(
      budget: 654321,
      categories: [
        Category(id: 'g', name: '交通', icon: icon, income: false),
        Category(id: 's', name: '地铁', icon: icon, parentId: 'g', income: false),
      ],
      rows: [expense('old', category: 's')],
    );
    final source = book(
      id: 'other',
      categories: [
        Category(
          id: 'new',
          name: '地铁',
          icon: alt,
          parentId: 'p',
          income: false,
        ),
        Category(id: 'p', name: '交通', icon: alt, income: false),
        Category(id: 'g', name: '旅行', icon: alt, income: false),
        Category(id: 's', name: '地铁', icon: alt, parentId: 'g', income: false),
        Category(id: 'i', name: '交通', icon: alt, income: true),
      ],
      rows: [
        expense('a', category: 'new'),
        expense('b', category: 's'),
      ],
    );
    final bytes = Backup.encode(source, csv: false);
    final plan = Backup.preview(local, bytes);
    expect((plan.added, plan.duplicates), (2, 0));
    final result = plan.merged;
    expect(
      (result.id, result.name, result.created, result.budget),
      ('local', '我的账本', local.created, 654321),
    );
    expect(result.rows, contains(local.rows.single));
    expect(result.categories, containsAll(local.categories));
    expect(result.categories, hasLength(5));
    expect(result.rows.singleWhere((t) => t.id == 'a').categoryId, 's');
    final moved = result.rows.singleWhere((t) => t.id == 'b');
    expect(result.parent(moved).name, '旅行');
    expect(result.cat(moved.categoryId).icon, alt);
    expect(result.groups(true).single.name, '交通');
    expect(Backup.preview(result, bytes).merged.toJson(), result.toJson());
  });

  test('合并中同编号内容有变则保留两笔，内容相同但编号不同也保留，反复导入幂等', () {
    final local = book(
      rows: [
        expense('1', note: '本地'),
        expense('2'),
      ],
    );
    final source = book(rows: [expense('1'), expense('2'), expense('3')]);
    final bytes = Backup.encode(source, csv: false);
    final first = Backup.preview(local, bytes);
    expect((first.added, first.duplicates), (2, 1));
    expect(first.merged.rows.singleWhere((t) => t.id == '1').note, '本地');
    expect(first.merged.rows.where((t) => t.note.isEmpty), hasLength(3));
    expect(first.merged.rows.map((t) => t.id).toSet(), hasLength(4));
    final again = Backup.preview(first.merged, bytes);
    expect((again.added, again.duplicates), (0, 3));
    expect(again.merged.toJson(), first.merged.toJson());
  });

  test('CSV 覆盖恢复后重导同号冲突不重复入账，异号同内容仍保留', () {
    Uint8List legacy(int yuan, String id) => utf8.encode(
      '交易类型,日期,分类,子分类,金额,备注,流水编号\r\n'
      '支出,2026-01-02 07:30:00.000,一日三餐,早餐,$yuan.00,,$id',
    );
    final local = Backup.preview(book(), legacy(8, "'+001")).replaced;
    final source = legacy(9, "'+001");
    final merged = Backup.preview(local, source).merged;
    final copy = merged.rows.singleWhere((t) => t.cents == 900);
    expect(copy.conflictOf, '+001');
    expect(Backup.preview(merged, source).added, 0);

    final bytes = Backup.encode(merged, csv: true);
    expect(utf8.decode(bytes), isNot(contains(RegExp(r'(^|[,\n])"?\+001'))));
    final restored = Backup.preview(book(id: 'new'), bytes).replaced;
    expect(
      restored.rows.map((t) => (t.id, t.cents)),
      unorderedEquals([('+001', 800), (copy.id, 900)]),
    );
    final other = Backup.preview(restored, legacy(9, '002'));
    expect((other.added, other.duplicates), (1, 0));
    final again = Backup.preview(restored, source);
    final restoredCopy = restored.rows.singleWhere((t) => t.id == copy.id);
    expect(
      (
        restoredCopy.conflictOf,
        again.added,
        again.duplicates,
        again.merged.rows.total(false),
      ),
      ('+001', 0, 1, 1700),
    );
  });

  test('CSV 仅在存在冲突时增加来源列，原流水已删除也能还原来源和特殊字符', () {
    const originalId = "=编号,\"A\"";
    final row = expense('new', note: "'原样备注");
    final copy = Tx.fromJson({...row.toJson(), 'conflictOf': originalId});
    final normal = expense('distinct', note: '+两份');
    final bytes = Backup.encode(book(rows: [copy, normal]), csv: true);
    expect(
      utf8.decode(bytes),
      startsWith('交易类型,日期,分类,子分类,金额,备注,流水编号,冲突来源编号\r\n'),
    );
    final restored = Backup.preview(book(), bytes).replaced;
    expect(restored.rows.map((r) => r.toJson()), [
      copy.toJson(),
      normal.toJson(),
    ]);
    expect(Backup.preview(restored, bytes).added, 0);
  });

  test('CSV 拒绝没有流水编号或指向自己的冲突来源', () {
    for (final (header, ids) in [
      ('冲突来源编号', 'old'),
      ('流水编号,冲突来源编号', 'same,same'),
      ('流水编号,冲突来源编号,冲突来源编号', 'new,old,old'),
    ]) {
      final csv = utf8.encode('交易类型,日期,分类,金额,$header\n支出,2026-01-02,早餐,9,$ids');
      expect(() => Backup.preview(book(), csv), invalidFile);
    }
  });

  test('CSV 用 UTF-8、CRLF 和中文表头，按年导出，保留备注、流水编号和精确时间', () {
    const note = '餐饮, "拿铁"\n第二行\r\n第三行 ';
    final source = book(
      rows: [
        expense('0001', note: note),
        expense('0002', note: note),
        expense('old', year: 2025),
      ],
    );
    final bytes = Backup.encode(source, csv: true, year: 2026);
    final text = utf8.decode(bytes);
    expect(text, startsWith('交易类型,日期,分类,子分类,金额,备注,流水编号\r\n'));
    expect(text, contains(',12.03,"餐饮, ""拿铁""\n第二行\r\n第三行 ",0001'));
    final first = Backup.preview(book(budget: 178900), bytes);
    expect(first.replaced.budget, 178900);
    expect(first.replaced.rows.map((e) => e.toJson()), [
      expense('0001', note: note).toJson(),
      expense('0002', note: note).toJson(),
    ]);
    final again = Backup.preview(first.merged, bytes);
    expect((again.added, again.duplicates), (0, 2));
  });

  test('兼容随手记中文表头、LF、BOM、金额千分位、斜杠时间、单层分类和可选备注', () {
    final local = book();
    final data = utf8.encode(
      '\uFEFF收支,时间,一级分类,二级分类,金额,备注,账户\n'
      '收入,2024/2/29 9:06,自由职业,翻译,"￥1,001.01",0008,储蓄卡\n'
      '支出,2026-1-8 18:01:21,交通,车票,-1.5,,现金\n',
    );
    final plan = Backup.preview(local, data);
    expect(plan.added, 2);
    final merged = plan.merged;
    final income = merged.rows.first;
    expect(
      (income.income, income.cents, income.note, income.date),
      (true, 100101, '0008', DateTime(2024, 2, 29, 9, 6)),
    );
    expect(merged.parent(income).name, '自由职业');
    expect(merged.cat(income.categoryId).name, '翻译');
    expect(merged.rows.last.cents, 150);
    final single = Backup.preview(
      local,
      utf8.encode('交易类型,日期,分类,金额\n支出,2026-01-01,咖啡,0.01'),
    );
    final coffee = single.merged.rows.single;
    expect(single.merged.cat(coffee.categoryId).name, '咖啡');
    expect((coffee.note, coffee.cents), ('', 1));
    final emptySub = Backup.preview(
      local,
      utf8.encode('交易类型,日期,分类,子分类,金额,备注\r\n支出,2026-01-01,咖啡,,12.00,自取'),
    );
    expect(
      emptySub.merged.cat(emptySub.merged.rows.single.categoryId).name,
      '咖啡',
    );
  });

  test('单层分类能匹配当前同方向的唯一子类，与本地记录去重', () {
    final breakfast = Catalog.defaults.singleWhere(
      (c) => !c.primary && !c.income && c.name == '早餐',
    );
    final local = book(rows: [expense('own', category: breakfast.id)]);
    final bytes = utf8.encode(
      '交易类型,日期,分类,金额\n支出,2026-01-01 00:00:07.015236,早餐,12.03',
    );
    final plan = Backup.preview(local, bytes);
    expect((plan.added, plan.duplicates), (0, 1));
    expect(plan.merged.toJson(), local.toJson());
    expect(plan.replaced.rows.single.categoryId, breakfast.id);
  });

  test('同一表格混合空子类和跨大类同名子类时，重复导入不再新增分类或流水', () {
    final data = utf8.encode(
      '交易类型,日期,分类,子分类,金额,备注\n'
      '支出,2026-01-01,早餐,,10,自取\n'
      '支出,2026-01-01,出差,早餐,20,报销',
    );
    final first = Backup.preview(book(), data).merged;
    final again = Backup.preview(first, data);
    expect((again.added, again.duplicates), (0, 2));
    expect(again.merged.toJson(), first.toJson());
  });

  test('无流水编号时按收支、所属分类、时间、金额和备注合并去重', () {
    const row = '支出,2026-01-01 00:00:07.015236,一日三餐,早餐,12.03,早餐';
    final local = book();
    final bytes = utf8.encode(
      '交易类型,日期,分类,子分类,金额,备注\n$row\n$row\n'
      '支出,2026-01-01 00:00:07.015236,一日三餐,早餐,12.03,加餐\n',
    );
    final plan = Backup.preview(local, bytes);
    expect((plan.added, plan.duplicates), (2, 1));
    expect(plan.merged.rows.total(false), 2406);
    expect(plan.replaced.rows, hasLength(3));
    final again = Backup.preview(plan.merged, bytes);
    expect((again.added, again.duplicates), (0, 3));
    expect(again.merged.toJson(), plan.merged.toJson());
  });

  test('CSV 保护分类、备注及编号中的公式前缀，并能还原前置单引号与空白', () {
    final icon = Catalog.icons.keys.first;
    final notes = [
      '=1+1',
      '+1',
      '-1',
      '@sum(1)',
      "'=原文",
      '   =2',
      '\t=3',
      '\r=4',
      '\n=5',
      '＝2',
      '  普通文本  ',
    ];
    final source = book(
      categories: [
        Category(id: 'g', name: '@出行', icon: icon, income: false),
        Category(id: 's', name: '-1', icon: icon, income: false, parentId: 'g'),
      ],
      rows: [
        for (final (i, note) in notes.indexed)
          expense('+id$i', category: 's', note: note),
      ],
    );
    final bytes = Backup.encode(source, csv: true);
    final text = utf8.decode(bytes);
    expect(text, contains(",'@出行,'-1,12.03,'=1+1,'+id0"));
    for (final note in notes.take(notes.length - 1)) {
      expect(text, contains("'$note"));
    }
    final result = Backup.preview(source, bytes);
    expect(result.duplicates, notes.length);
    expect(result.replaced.toJson(), source.toJson());
  });

  test('CSV 不把转账当收支，不猜测缺失字段，错误行和破损引号使整次导入失败', () {
    const header = '收支,时间,分类,金额,备注\n';
    const valid = '支出,2024-02-29,地铁,3.00,返程\n';
    final local = book(rows: [expense('local')]);
    final before = local.toJson();
    for (final file in [
      header,
      '分类,金额\n早餐,5',
      '收支,日期,时间,分类,金额\n支出,2024-01-01,10:01,零食,3',
      for (final bad in [
        '转账,2026-01-01,信用卡,1200,转入',
        '未知,2026-01-01,网购,1,',
        '收入,2026-01-01,工资,-1.00,',
        '收入,2026-01-01,工资,1.001,',
        '支出,2026-01-01,早餐,"1,23.20",',
        '支出,2026-01-01,早餐,0,',
        '支出,2026-01-01,早餐,=1+2,',
        '支出,2026-01-01,,1,',
        '支出,2025-02-29,早餐,1,',
        '收入,2026-10-01 24:00,工资,10,',
        '支出,2026-01-01,早餐,1',
        '支出,2026-01-01,早餐,1,备注,多余',
        '支出,2026-01-01,早餐,1,"缺失引号',
        '支出,2026-01-01,早餐,1,半"截',
        '支出,2026-01-01,早餐,1,"引号"外',
        '支出,2026-01-01,早餐,1,损坏\u0000',
      ])
        '$header$valid$bad',
    ]) {
      expect(
        () => Backup.preview(local, utf8.encode(file)),
        invalidFile,
        reason: file,
      );
    }
    expect(local.toJson(), before);
  });

  test('导出文件名保留可读账本名和范围，过滤路径、控制字符和伪装扩展名', () {
    final bad = book(name: '../\\家庭账本：:<*>?\u0000|"\u202E.json');
    final filename = Backup.filename(bad, csv: true, year: 2026);
    expect(filename, contains('家庭账本'));
    expect(filename, contains('2026'));
    expect(filename, isNot(contains(RegExp(r'[\\/:*?"<>|\x00-\x1F\u202E]'))));
    expect(filename.split('.'), hasLength(2));
    expect(filename, endsWith('.csv'));
    expect(Backup.filename(book(), csv: false), endsWith('.json'));
    expect(Backup.filename(book(), csv: false), contains('全部'));
  });

  test('私有快照同名不覆盖，按生成时间倒序，隔离同名账本并忽略临时文件', () async {
    final root = await Directory.systemTemp.createTemp('ledger-backup-');
    addTearDown(() => root.delete(recursive: true));
    final first = book(id: '../A', rows: [expense('one')]);
    final second = book(id: '../a', rows: [expense('two')]);
    final name = Backup.filename(first, csv: false);
    final bytes = Backup.encode(first, csv: false);
    expect(await BackupFiles.history(root, first), isEmpty);
    final older = await BackupFiles.snapshot(root, first, name, bytes);
    final latest = await BackupFiles.snapshot(
      root,
      first,
      name,
      Backup.encode(second, csv: false),
    );
    expect(older.path, isNot(latest.path));
    expect(older.uri.pathSegments.last, name);
    expect(older.uri.path, startsWith(root.uri.path));
    expect(older.uri.pathSegments, isNot(contains('..')));
    expect(await older.readAsBytes(), bytes);
    expect(
      Backup.preview(first, await latest.readAsBytes()).replaced.rows.single.id,
      'two',
    );
    await File('${older.path}.part').writeAsBytes([1, 2]);
    expect(await BackupFiles.history(root, second), isEmpty);
    final other = await BackupFiles.snapshot(
      root,
      second,
      '流水.csv',
      Backup.encode(second, csv: true),
    );
    expect((await BackupFiles.history(root, first)).map((f) => f.path), [
      latest.path,
      older.path,
    ]);
    expect((await BackupFiles.history(root, second)).single.path, other.path);
  });

  test('快照接口拒绝异常文件名与空数据，不写出可见历史', () async {
    final root = await Directory.systemTemp.createTemp('ledger-safe-');
    addTearDown(() => root.delete(recursive: true));
    final local = book(rows: [expense('one')]);
    final bytes = Backup.encode(local, csv: false);
    for (final name in [
      'a.exe',
      '../a.json',
      '..\\b.csv',
      'CON.json',
      'NUL.csv',
      'a:b.csv',
      'a/../a.csv',
      'a\u202E.csv',
      '.json',
      'a.csv\n',
    ]) {
      await expectLater(
        BackupFiles.snapshot(root, local, name, bytes),
        invalidFile,
      );
    }
    await expectLater(
      BackupFiles.snapshot(root, local, 'a.csv', Uint8List(0)),
      invalidFile,
    );
    expect(await BackupFiles.history(root, local), isEmpty);
  });

  test('JSON 按本地自然年导出，保留未使用分类', () {
    final source = book(
      rows: [
        expense('past', year: 2025),
        expense('now'),
        expense('next', year: 2027),
      ],
    );
    final result = Backup.preview(
      book(),
      Backup.encode(source, csv: false, year: 2026),
    );
    expect(result.replaced.rows.single.id, 'now');
    expect(result.replaced.categories.length, source.categories.length);
    expect(source.rows, hasLength(3));
  });
}
