import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/presentation/overview/overview_page.dart';
import 'package:shunshou_ledger/presentation/shared/palette.dart'
    show porcelain;
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/domain/filter.dart';

class _Arcs implements Canvas {
  final colors = <Color>[];
  @override
  void drawArc(
    Rect rect,
    double startAngle,
    double sweepAngle,
    bool useCenter,
    Paint paint,
  ) {
    colors.add(paint.color);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  testWidgets('未收到恢复通知时也按前台当前日期重新核对月度汇总', (t) async {
    final s = LedgerStore.memory();
    final now = DateTime.now();
    await s.save(
      Tx(
        id: 'today',
        categoryId: 'group0.0',
        income: false,
        cents: 800,
        date: now,
      ),
    );
    final previous = DateTime(now.year, now.month, 0);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Overview(
            store: s,
            lastRefresh: previous,
            onBills: (_) {},
            onAnalytics: (_, _) {},
            onSettings: () {},
            onBudget: () {},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('1 笔 ›'), findsOneWidget);
    expect(find.text('${now.month}月累计支出 · 已认真记录 1 天'), findsOneWidget);
  });

  testWidgets('图例和扇区按实际金额降序，同额稳定且颜色、点击跟随原分组', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 760);
    addTearDown(t.view.reset);
    final store = LedgerStore.memory();
    for (final (group, cents) in [(1, 1200), (0, 1200), (4, 3501), (2, 3500)]) {
      await store.save(
        Tx(
          id: 'item-$group',
          categoryId: 'group$group.0',
          income: false,
          cents: cents,
          date: DateTime.now(),
        ),
      );
    }
    BillsQuery? filter;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Overview(
            store: store,
            onBills: (value) => filter = value,
            onAnalytics: (_, _) {},
            onSettings: () {},
            onBudget: () {},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    const names = ['金融家庭', '医疗其他', '生活开支', '一日三餐'];
    final points = [
      for (final name in names) t.getCenter(find.text(name).first),
    ];
    expect(points[0].dy, lessThan(points[2].dy));
    expect(points[0].dx, lessThan(points[1].dx));
    expect(points[2].dx, lessThan(points[3].dx));
    final expectedColors = [
      for (final i in [2, 3, 0, 1]) porcelain.chart[i],
    ];
    final ring = find
        .ancestor(
          of: find.text('${DateTime.now().month}月'),
          matching: find.byType(CustomPaint),
        )
        .first;
    final painter = t.widget<CustomPaint>(ring).painter!;
    final canvas = _Arcs();
    painter.paint(canvas, const Size.square(56));
    expect(
      canvas.colors.map((c) => c.toARGB32()),
      expectedColors.map((c) => c.toARGB32()),
    );
    for (final (index, name) in names.indexed) {
      final target = find.text(name).first;
      final row = find.ancestor(of: target, matching: find.byType(Row)).first;
      final dot = find.descendant(of: row, matching: find.byType(CircleAvatar));
      expect(
        t.widget<CircleAvatar>(dot).backgroundColor,
        expectedColors[index],
      );
      filter = null;
      await t.tap(target);
      final rows = filter!.apply(store.book);
      expect(rows.single.id, 'item-${[4, 2, 1, 0][index]}');
      expect(rows.total(false), [3501, 3500, 1200, 1200][index]);
    }
  });

  testWidgets('超过 12 条时仍然显示完整日合计，图例与支出明细一致', (t) async {
    final s = LedgerStore.memory();
    await s.create('测试');
    final now = DateTime.now();
    final c = s.book.leaves.firstWhere((e) => e.name == '零食');
    for (int i = 0; i < 14; i++) {
      await s.save(
        Tx(
          id: 'test-$i',
          categoryId: c.id,
          income: false,
          cents: 1000,
          date: DateTime(now.year, now.month, now.day, 0, i),
        ),
      );
    }
    BillsQuery? filter;
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 800);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Overview(
            store: s,
            onBills: (value) => filter = value,
            onAnalytics: (_, _) {},
            onSettings: () {},
            onBudget: () {},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('¥140.00'), findsNWidgets(3));
    await t.tap(find.text('生活开支'));
    await t.pumpAndSettle();
    expect(filter!.apply(s.book).total(false), 14000);
    expect(t.takeException(), isNull);
  });
}
