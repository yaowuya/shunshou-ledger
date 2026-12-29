import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/backup.dart';
import 'package:shunshou_ledger/data/local/backup_files.dart';
import 'package:shunshou_ledger/data/local/daily_backup.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

import 'legacy_fixture.dart';

void main() {
  final today = DateTime(2027, 1, 1);
  late Directory dir;
  late DailyBackup daily;
  late Book book;

  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  setUp(() async {
    dir = await Directory('build').absolute.createTemp('daily-backup-');
    addTearDown(() => dir.delete(recursive: true));
    daily = DailyBackup(dir);
    book = legacyBook(today);
  });

  test('当天首次保存跨年完整账本，再次打开和重启都复用第一份', () async {
    expect(await daily.history(book), isEmpty);
    final first = await daily.ensure(book, today);
    expect(first.uri.pathSegments.last, '自动备份_2027-01-01.json');
    expect(first.parent.parent.path, dir.path);
    expect(first.parent.path, endsWith('backups-64656d6f-daily'));
    final original = Backup.encode(book, csv: false);
    expect(await first.readAsBytes(), original);
    final edited = book.copyWith(budget: 50000, rows: []);
    final evening = DateTime(2027, 1, 1, 23, 59, 59);
    for (final service in [daily, DailyBackup(dir)]) {
      final reused = await service.ensure(edited, evening);
      expect(reused.path, first.path);
      expect(await reused.readAsBytes(), original);
      expect((await service.history(edited)).single.path, first.path);
    }
    expect(await BackupFiles.history(dir, book), isEmpty);
  });

  test('并发检查按触发顺序保留首次快照，多个实例不相互覆盖', () async {
    final edited = book.copyWith(rows: []);
    final dirForBook = await BackupFiles.directoryFor(dir, book, daily: true);
    await dirForBook.create();
    final files = await Future.wait([
      daily.ensure(book, today),
      for (var i = 0; i < 8; i++)
        (i.isEven ? daily : DailyBackup(dir)).ensure(edited, today),
    ]);
    expect(files.map((f) => f.path).toSet(), {files.first.path});
    expect(await files.first.readAsBytes(), Backup.encode(book, csv: false));
    expect(await files.first.parent.list().length, 1);
  });

  test('当天文件丢失、截断、格式错误、账本不符或内容无效时用当前账本重建', () async {
    final file = await daily.ensure(book, today);
    final edited = book.copyWith(budget: 50000);
    final expected = Backup.encode(edited, csv: false);
    final json = utf8.decode(expected);
    await file.delete();
    expect(await (await daily.ensure(edited, today)).readAsBytes(), expected);
    for (final bytes in <List<int>>[
      [],
      [0xff],
      expected.sublist(0, expected.length - 1),
      Backup.encode(Book.empty('另一本'), csv: false),
      Backup.encode(book, csv: true),
      utf8.encode(json.replaceFirst('"version":1', '"version":1.0')),
      utf8.encode(json.replaceFirst('"version":1', '"version":2,"version":1')),
      utf8.encode(json.replaceFirst('"rows":[', '"rows":[null,')),
      utf8.encode(json.replaceFirst('"icon":"group0.0"', '"icon":"并不存在"')),
      utf8.encode(json.replaceFirst('"cents":2940', '"cents":0000')),
      utf8.encode(json.replaceFirst('"cents":2940', '"cents":-100')),
    ]) {
      await file.writeAsBytes(bytes);
      await file.setLastModified(DateTime(2020));
      await daily.ensure(edited, today);
      expect(
        await file.readAsString() == json,
        isTrue,
        reason: '未修复 ${bytes.length} 字节文件',
      );
    }
  });

  test('无法恢复的内容不替换原文件，下一次可重新生成', () async {
    final file = await daily.ensure(book, today);
    await file.writeAsString('incomplete');
    final invalid = book.copyWith(
      rows: [
        Tx.fromJson({...book.rows.first.toJson(), 'note': '损坏\u0000'}),
      ],
    );
    await expectLater(daily.ensure(invalid, today), throwsFormatException);
    expect(await file.readAsString(), 'incomplete');
    expect(await file.parent.list().length, 1);
    await daily.ensure(book, today);
    expect(await file.readAsBytes(), Backup.encode(book, csv: false));
  });

  Future<List<String>> names(Book book) async => [
    for (final file in await daily.history(book)) file.uri.pathSegments.last,
  ];

  test('跨年、闰日和时钟回拨，保留当天及最近的另外六天，按日期降序', () async {
    final last = await daily.ensure(book, DateTime(2026, 12, 31, 23, 59, 59));
    expect(last.uri.pathSegments.last, '自动备份_2026-12-31.json');
    await Future.wait([
      for (var i = 1; i <= 8; i++) daily.ensure(book, DateTime(2027, 1, i)),
    ]);
    final sixLatest = [for (var i = 8; i >= 3; i--) '自动备份_2027-01-0$i.json'];
    expect(await names(book), [...sixLatest, '自动备份_2027-01-02.json']);
    final leapDay = await daily.ensure(book, DateTime(2024, 2, 29));
    expect(await leapDay.exists(), isTrue);
    expect(await names(book), [...sixLatest, '自动备份_2024-02-29.json']);
    expect(await last.exists(), isFalse);
  });

  test('相似账本编号中含路径分隔符或大小写，仍各自保留七份', () async {
    final books = [
      for (final id in ['../A\\甲', '../a\\甲'])
        Book.fromJson({...book.toJson(), 'id': id}),
    ];
    for (var i = 1; i <= 8; i++) {
      for (final b in books) {
        final file = await daily.ensure(b, DateTime(2027, 1, i));
        expect(file.parent.parent.path, dir.path);
      }
    }
    for (final b in books) {
      final history = await daily.history(b);
      expect(history, hasLength(7));
      expect(await history.first.readAsBytes(), Backup.encode(b, csv: false));
    }
  });

  test('升级前、覆盖前、手动 JSON 和 CSV 均独立保留', () async {
    await File('${dir.path}/ledger.json').writeAsString(
      jsonEncode({
        'version': 1,
        'active': book.id,
        'books': [book.toJson()],
      }),
    );
    final store = await LedgerStore.open(dir);
    addTearDown(store.dispose);
    expect(store.book.rows, isEmpty);
    final before = (await BackupFiles.history(dir, book)).single;
    expect(await before.readAsBytes(), Backup.encode(book, csv: false));
    final manual = <File>[before];
    for (final name in ['覆盖前_快照.json', '自动备份_2027-01-01.json', '手动.csv']) {
      manual.add(
        await BackupFiles.snapshot(
          dir,
          book,
          name,
          Backup.encode(book, csv: name.endsWith('.csv')),
        ),
      );
    }
    for (var i = 1; i <= 9; i++) {
      await daily.ensure(store.book, DateTime(2027, 1, i));
    }
    expect(
      (await BackupFiles.history(dir, book)).map((f) => f.path),
      unorderedEquals(manual.map((f) => f.path)),
    );
    expect(await before.readAsBytes(), Backup.encode(book, csv: false));
    expect(await daily.history(book), hasLength(7));
  });

  test('写入新一天失败时旧七份不丢失，排除障碍后可重试', () async {
    final previous = [
      for (var i = 1; i <= 7; i++)
        await daily.ensure(book, DateTime(2027, 1, i)),
    ];
    final blocker = await Directory(
      '${previous.first.parent.path}/自动备份_2027-01-08.json',
    ).create();
    final next = DateTime(2027, 1, 8);
    await expectLater(
      daily.ensure(book, next),
      throwsA(isA<FileSystemException>()),
    );
    for (final file in previous) {
      expect(await file.readAsBytes(), Backup.encode(book, csv: false));
    }
    await blocker.delete();
    await daily.ensure(book, next);
    expect(await daily.history(book), hasLength(7));
    expect(await previous.first.exists(), isFalse);
  });

  test('忽略临时文件、非法日期、其他扩展名和子目录', () async {
    final root = (await daily.ensure(book, today)).parent;
    final others = [
      for (final name in [
        '自动备份_2023-02-29.json',
        '自动备份_2020-13-01.json',
        '自动备份_2020-1-1.json',
        '自动备份_2020-01-01.json.part',
        '自动备份_2020-01-01.csv',
        '手动_2020-01-01.json',
        '子目录/自动备份_2020-01-01.json',
      ])
        await File('${root.path}/$name').create(recursive: true),
    ];
    expect(await names(book), ['自动备份_2027-01-01.json']);
    for (var i = 2; i <= 8; i++) {
      await daily.ensure(book, DateTime(2027, 1, i));
    }
    for (final file in others) {
      expect(await file.exists(), isTrue);
    }
    expect(await daily.history(book), hasLength(7));
  });

  test('拒绝链接目录和当天链接，列举和轮换跳过其他链接', () async {
    final root = await BackupFiles.directoryFor(dir, book, daily: true);
    final outside = await dir.createTemp('other-');
    final sentinel = await File('${outside.path}/自动备份_2027-01-01.json')
        .writeAsString('outside');
    Future<Link> linkToOutside(String path, String target) async {
      if (!Platform.isWindows) return Link(path).create(target);
      // Windows 普通用户无需开启开发者模式即可在测试目录中创建 NTFS 联接。
      final result = await Process.run('cmd.exe', [
        '/d',
        '/c',
        'mklink',
        '/J',
        path,
        outside.path,
      ]);
      expect(result.exitCode, 0, reason: result.stderr.toString());
      return Link(path);
    }

    final rootLink = await linkToOutside(root.path, outside.path);
    await expectLater(
      daily.ensure(book, today),
      throwsA(isA<FileSystemException>()),
    );
    await expectLater(daily.history(book), throwsA(isA<FileSystemException>()));
    await rootLink.delete();
    await root.create();
    final child = await linkToOutside(
      '${root.path}${Platform.pathSeparator}自动备份_2027-01-01.json',
      sentinel.path,
    );
    await expectLater(
      daily.ensure(book, today),
      throwsA(isA<FileSystemException>()),
    );
    for (var i = 2; i <= 9; i++) {
      await daily.ensure(book, DateTime(2027, 1, i));
    }
    expect(await names(book), hasLength(7));
    expect(await child.exists(), isTrue);
    expect(await sentinel.readAsString(), 'outside');
  });

  test('大账本在重启时能完整校验分类和流水，文件未变化时继续复用', () async {
    final large = book.copyWith(
      rows: [
        for (var i = 0; i < 5000; i++)
          Tx(
            id: 'tx-$i',
            categoryId: 'group0.0',
            income: false,
            cents: i + 1,
            date: today,
            note: '大账本合成记录',
          ),
      ],
    );
    final file = await daily.ensure(large, today);
    final original = await file.readAsBytes();
    expect(Backup.preview(book, original).replaced.rows, hasLength(5000));
    final restarted = DailyBackup(dir);
    await restarted.ensure(book, today);
    await restarted.ensure(book, today);
    expect(await file.readAsBytes(), original);
  });
}
