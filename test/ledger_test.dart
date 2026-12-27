import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

import 'legacy_fixture.dart';

void main() {
  final now = DateTime(2026, 10, 11, 21, 32);
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  test('三餐按本地时间在 11 点和 17 点切换，改名或排序保留关联，删除不重建', () {
    final book = Book.empty('时段');
    for (final (h, m, name) in [
      (0, 0, '早餐'),
      (8, 0, '早餐'),
      (10, 59, '早餐'),
      (11, 0, '中餐'),
      (12, 30, '中餐'),
      (16, 59, '中餐'),
      (17, 0, '晚餐'),
      (19, 30, '晚餐'),
      (23, 59, '晚餐'),
    ]) {
      expect(
        book.mealAt(DateTime(2026, 12, 26, h, m))?.name,
        name,
        reason: '$h:$m',
      );
    }
    final noon = DateTime(2026, 12, 26, 12);
    final lunch = book.mealAt(noon)!;
    final others = book.categories.where((c) => c.id != lunch.id).toList();
    final renamed = book.copyWith(
      categories: [
        ...others,
        Category.fromJson({...lunch.toJson(), 'name': '午餐'}),
      ],
    );
    expect(renamed.mealAt(noon)?.name, '午餐');
    expect(book.copyWith(categories: others).mealAt(noon), isNull);
  });
  test('图标库与旧版参考数据的日期分组', () {
    final b = legacyBook(now);
    expect(b.groups(false).length, 16);
    expect(b.groups(true).length, 3);
    expect(b.leaves.where((c) => c.income).length, 17);
    expect(Catalog.icons.length, 144);
    expect(b.rows.length, 6);
    expect(b.rows.total(false), 51990);
    expect(b.rows.total(true), 0);
    expect(
      b.rows.where((r) => DateSpan(now, now).contains(r.date)).total(false),
      5290,
    );
    expect(
      b.rows
          .where((r) => DateSpan(DateTime(2026, 10, 10), now).contains(r.date))
          .length,
      6,
    );
    expect(DateSpan(DateTime(2024, 2, 1), DateTime(2024, 3, 1)).days, 30);
  });
  test('日历时间按原始年月日保存，拒绝无效日，不受时区偏移影响', () {
    final sample = legacyBook(now).rows.first;
    final gap = Tx(
      id: 'tz',
      categoryId: sample.categoryId,
      income: false,
      cents: 100,
      date: DateTime.utc(2026, 3, 8, 2, 30),
    );
    expect(gap.toJson()['date'], '2026-03-08T02:30:00.000');
    expect(Tx.fromJson(gap.toJson()).toJson(), gap.toJson());
    expect(
      () => Tx.fromJson({...gap.toJson(), 'date': '2026-02-30T02:30:00.000'}),
      throwsFormatException,
    );
    expect(
      DateSpan(
        DateTime(2026, 3, 8),
        DateTime(2026, 3, 8),
      ).contains(DateTime.utc(2026, 3, 8, 23)),
      true,
    );
  });
  test('精确分、格式和非法输入', () {
    expect(parseCents('12.30')! + parseCents('0.05')!, 1235);
    expect(money(-1543201), '-¥15,432.01');
    expect(money(50, signed: true), '+¥0.50');
    for (final value in ['1.001', 'NaN', '1e4', '-3', '1,2', '']) {
      expect(parseCents(value), isNull);
    }
  });
  test('新增编辑删除、分类引用、重启与账本隔离', () async {
    final dir = await Directory.systemTemp.createTemp('ledger-test-');
    addTearDown(() => dir.delete(recursive: true));
    final s = await LedgerStore.open(dir, now: now);
    final initialId = s.book.id;
    await s.create('旅行');
    expect(s.book.rows, isEmpty);
    final c = s.book.leaves.firstWhere((c) => c.name == '早餐');
    final tx = Tx(
      id: 'a',
      categoryId: c.id,
      income: false,
      cents: 100,
      date: now,
      note: '咖啡',
    );
    await s.save(tx);
    await s.save(
      Tx(
        id: 'a',
        categoryId: c.id,
        income: false,
        cents: 150,
        date: now,
        note: '修改',
      ),
    );
    expect(s.book.rows.single.cents, 150);
    await expectLater(
      s.setCategories(s.book.categories.where((a) => a != c).toList()),
      throwsFormatException,
    );
    expect(s.book.cat(c.id).name, '早餐');
    await s.setBudget(250000);
    final other = s.book.id;
    await s.select(initialId);
    expect(s.book.rows, isEmpty);
    final after = await LedgerStore.open(dir);
    expect(after.book.id, initialId);
    await after.select(other);
    expect(after.book.budget, 250000);
    expect(after.book.rows.single.note, '修改');
    await after.delete('a');
    expect(after.book.rows, isEmpty);
    await expectLater(after.create(' 旅行 '), throwsFormatException);
  });
  test('拒绝零金额、分类不匹配和同一层重名', () async {
    final s = LedgerStore.memory(now: now);
    final c = s.book.leaves.first;
    for (final tx in [
      Tx(id: 'a', categoryId: c.id, income: true, cents: 1, date: now),
      Tx(id: 'a', categoryId: c.id, income: false, cents: 0, date: now),
    ]) {
      await expectLater(s.save(tx), throwsFormatException);
    }
    await expectLater(
      s.setCategories([
        ...s.book.categories,
        Category(
          id: 'test',
          name: c.name,
          icon: c.icon,
          income: c.income,
          parentId: c.parentId,
        ),
      ]),
      throwsFormatException,
    );
    expect(s.book.rows, isEmpty);
  });
  test('并发写入按顺序处理，失败的保存不改变当前数据', () async {
    final dir = await Directory.systemTemp.createTemp('ledger-test-');
    final s = await LedgerStore.open(dir, now: now);
    for (final tx in legacyBook(now).rows) {
      await s.save(tx);
    }
    final ids = s.book.rows.map((r) => r.id).take(2);
    await Future.wait(ids.map(s.delete));
    expect(s.book.rows.length, 4);
    await dir.delete(recursive: true);
    await expectLater(s.setBudget(450000), throwsA(isA<FileSystemException>()));
    expect(s.book.budget, 0);
  });
  test('拒绝覆盖旧预览和切换前发起的跨账本编辑', () async {
    final s = LedgerStore.memory(now: now);
    final expected = s.book;
    final previous = legacyBook(now).rows.first;
    final saving = s.setBudget(88000);
    await expectLater(
      s.replace(expected, expected: expected),
      throwsFormatException,
    );
    await saving;
    expect(s.book.budget, 88000);
    await s.create('新账本');
    await expectLater(
      s.save(previous, bookId: expected.id),
      throwsFormatException,
    );
    expect(s.book.rows, isEmpty);
  });
  test('主文件不可读时不会静默覆盖', () async {
    final dir = await Directory.systemTemp.createTemp('ledger-test-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/ledger.json');
    await file.writeAsString('{bad');
    await expectLater(LedgerStore.open(dir), throwsFormatException);
    expect(await file.readAsString(), '{bad');
  });
}
