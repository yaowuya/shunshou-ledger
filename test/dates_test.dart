import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/presentation/shared/dates.dart';
import 'package:shunshou_ledger/domain/ledger.dart';

void main() {
  testWidgets('按日选满整月后重开仍保留按日期模式，切换模式可返回原选择', (t) async {
    DateSpan? selected;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () async {
                selected = await chooseSpan(
                  ctx,
                  initial: selected,
                  months: true,
                );
              },
              child: const Text('选择'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String text) async {
      await t.tap(find.text(text).first);
      await t.pumpAndSettle();
    }

    await tap('选择');
    await tap('按日期范围');
    await tap('1');
    final now = DateTime.now();
    await tap('${DateTime(now.year, now.month + 1, 0).day}');
    await tap('确认范围');
    final initial = selected!.label;
    await tap('选择');
    expect(find.text('开始日期'), findsOneWidget);
    await tap('按月份范围');
    await tap('按日期范围');
    await tap('确认范围');
    expect(selected!.label, initial);
    expect(find.text('确认范围'), findsNothing);
  });
  testWidgets('选完月份细化到日期时，包含结束月份的最后一天', (t) async {
    DateSpan? result;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () async =>
                  result = await chooseSpan(ctx, months: true),
              child: const Text('选择'),
            ),
          ),
        ),
      ),
    );
    for (final label in ['选择', '1月', '3月', '按日期范围']) {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }
    final year = DateTime.now().year;
    expect(find.text('$year年 1月'), findsOneWidget);
    await t.tap(find.text('确认范围'));
    await t.pumpAndSettle();
    expect(result!.start, DateTime(year));
    expect(result!.end, DateTime(year, 3, 31));
    expect(result!.byMonth, isFalse);
    for (final label in ['选择', '2月', '按日期范围', '确认范围']) {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }
    expect(result!.start, DateTime(year, 2));
    expect(result!.end, DateTime(year, 3, 0));
  });
  testWidgets('再次确认自定义日范围不自动扩大为整月', (t) async {
    final original = DateSpan(DateTime(2026, 12, 10), DateTime(2026, 12, 12));
    DateSpan? result;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () async {
                result = await chooseSpan(ctx, initial: original, months: true);
              },
              child: const Text('选择'),
            ),
          ),
        ),
      ),
    );
    for (final label in ['选择', '按月份范围', '按日期范围', '确认范围']) {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }
    expect(result!.label, original.label);
  });
}
