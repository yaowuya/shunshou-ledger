import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/filter.dart';
import 'package:shunshou_ledger/domain/ledger.dart';

import 'legacy_fixture.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  test('跨年近七天包含首尾两天，精确忽略下一天零点', () {
    final d = DateTime(2027, 1, 1);
    final r = DateSpan(DateTime(2026, 12, 26, 4), d);
    expect(r.days, 7);
    expect(r.contains(DateTime(2026, 12, 26)), true);
    expect(r.contains(DateTime(2027, 1, 1, 23, 59, 59, 999)), true);
    expect(r.contains(DateTime(2027, 1, 2)), false);
    expect(() => DateSpan(d, DateTime(2026)), throwsFormatException);
  });
  test('大类、子类、范围、收支类型和搜索条件取交集，金额全局降序', () {
    final now = DateTime(2026, 11, 1);
    final b = legacyBook(now);
    final c = b.leaves.firstWhere((e) => e.name == '日常用品');
    final today = DateSpan(now, now);
    final q = BillsQuery(income: false, range: today, parents: {c.parentId!});
    expect(q.apply(b).total(false), 4590);
    expect(q.apply(b, search: '家庭').single.cents, 2940);
    expect(q.apply(b, search: '29.4').single.categoryId, c.id);
    expect(q.apply(b, search: '早餐'), isEmpty);
    expect(const BillsQuery(income: true).apply(b), isEmpty);
    expect(BillsQuery(childId: c.id).apply(b).single.note, '家庭日常补货');
    expect(const BillsQuery().apply(b, amount: true).map((e) => e.cents), [
      18700,
      18500,
      9500,
      2940,
      1650,
      700,
    ]);
  });

  test('支出金额区间只约束支出且含下界不含上界，星期筛选支持缓存深度比对', () {
    final mon = DateTime(2026, 12, 7); // 周一
    final sat = DateTime(2026, 12, 12); // 周六
    final empty = Book.empty('筛选');
    final b = empty.copyWith(
      rows: [
        Tx(
          id: 'small',
          categoryId: 'group0.0',
          income: false,
          cents: 1999,
          date: mon,
        ),
        Tx(
          id: 'mid',
          categoryId: 'group0.1',
          income: false,
          cents: 2000,
          date: mon,
        ),
        Tx(
          id: 'big',
          categoryId: 'group4.1',
          income: false,
          cents: 100000,
          date: sat,
        ),
        Tx(
          id: 'pay',
          categoryId: 'group16.0',
          income: true,
          cents: 500000,
          date: mon,
        ),
      ],
    );
    expect(
      const BillsQuery(maxExpenseCents: 100000).apply(b).map((r) => r.id),
      unorderedEquals(['small', 'mid', 'pay']),
    );
    expect(
      const BillsQuery(
        income: false,
        minExpenseCents: 2000,
        maxExpenseCents: 100000,
      ).apply(b).map((r) => r.id),
      ['mid'],
    );
    expect(
      const BillsQuery(weekdays: {DateTime.saturday}).apply(b).map((r) => r.id),
      ['big'],
    );
    final cache = BillQueryCache();
    final setA = {DateTime.monday};
    final first = cache.resolve(
      b,
      BillsQuery(weekdays: setA),
      search: '',
      amount: false,
    );
    expect(
      first.rows.map((r) => r.id),
      unorderedEquals(['small', 'mid', 'pay']),
    );
    setA
      ..clear()
      ..add(DateTime.saturday);
    final second = cache.resolve(
      b,
      BillsQuery(weekdays: {DateTime.saturday}),
      search: '',
      amount: false,
    );
    expect(second.rows.map((r) => r.id), ['big']);
  });
}
