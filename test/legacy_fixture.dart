import 'package:shunshou_ledger/domain/ledger.dart';

/// 1.0.0 首次安装写入的测试样本。不要在应用入口调用。
Book legacyBook(DateTime now) {
  final rows = <Tx>[];
  void add(
    int ago,
    int hour,
    int minute,
    String name,
    int cents, [
    String note = '',
  ]) {
    rows.add(
      Tx(
        id: 'sample-${rows.length}',
        categoryId: Catalog.defaults
            .firstWhere((c) => !c.primary && c.name == name)
            .id,
        income: false,
        cents: cents,
        date: DateTime(now.year, now.month, now.day - ago, hour, minute),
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
    budget: 1000000,
    rows: rows,
  );
}
