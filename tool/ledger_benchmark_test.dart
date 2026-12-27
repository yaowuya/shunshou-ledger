// Run explicitly with flutter test --no-pub -r expanded tool/ledger_benchmark_test.dart.
// Host-side comparisons only. Wall time in a widget test is not device frame time.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/presentation/bills/bills_page.dart';
import 'package:shunshou_ledger/domain/filter.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

const _size = 20000;

Book _sample(Book initial) {
  final salary = initial.leaves.firstWhere((c) => c.income);
  final meals = initial.children('group0');
  return initial.copyWith(
    rows: List.generate(_size, (i) {
      final category = i % 10 == 0 ? salary : meals[i % meals.length];
      final minute = i * 7919 % 1440000;
      return Tx(
        id: 'test-$i',
        categoryId: category.id,
        income: category.income,
        cents: 100 + i * 379 % 1000000,
        date: DateTime(2026, 12, 26, 0, -minute),
        note: i % 100 == 0 ? 'Lunch' : '样本',
      );
    }),
  );
}

Future<void> _measure(String operation, Future<void> Function() run) async {
  final times = <int>[];
  for (var i = -3; i < 11; i++) {
    final timer = Stopwatch()..start();
    await run();
    timer.stop();
    if (i >= 0) times.add(timer.elapsedMicroseconds);
  }
  times.sort();
  // ignore: avoid_print
  print(
    '$operation median_us=${times[5]} p90_us=${times[9]} samples_us=$times',
  );
}

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  testWidgets('$_size 笔合成流水，预热 3 次后取 11 次耗时', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 640);
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    final store = LedgerStore.memory();
    final book = _sample(store.book);
    await store.replace(book, expected: store.book);
    const query = BillsQuery();
    await _measure('all-by-time', () async {
      expect(query.apply(book), hasLength(_size));
    });
    await _measure('text-search', () async {
      expect(query.apply(book, search: 'lunch'), hasLength(_size ~/ 100));
    });
    await _measure('category-counts', () async {
      var total = 0;
      for (final group in book.groups(false)) {
        total += book.children(group.id).length;
      }
      expect(total, 127);
    });
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
    Future<void> toggle() async {
      final d = t.platformDispatcher;
      d.platformBrightnessTestValue = d.platformBrightness == Brightness.dark
          ? Brightness.light
          : Brightness.dark;
      await t.pump();
    }

    await _measure('overview-theme', toggle);
    expect(
      t.widget<BillList>(find.byType(BillList)).rows.length,
      greaterThanOrEqualTo(12),
    );
    await t.tap(find.text('明细'));
    await t.pumpAndSettle();
    await _measure('bills-theme', toggle);
    expect(t.widget<BillList>(find.byType(BillList)).rows, hasLength(_size));
    await t.tap(find.text('记一笔'));
    await t.pumpAndSettle();
    final input = find.byKey(const ValueKey('entry-amount'));
    var changes = 0;
    var digit = 0;
    await _measure('amount-input', () async {
      final grid = t.widget<GridView>(find.byType(GridView));
      await t.enterText(input, '${++digit}');
      await t.pump();
      if (grid != t.widget<GridView>(find.byType(GridView))) changes++;
    });
    // ignore: avoid_print
    print('category-grid replacements=$changes/$digit');
    expect(t.widget<TextField>(input).controller!.text, '$digit');
    expect(store.book, same(book));
    await t.pumpWidget(const SizedBox());
    store.dispose();
  });
}
