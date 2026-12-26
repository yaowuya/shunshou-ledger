import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/dates.dart';
import 'package:shunshou_ledger/ledger.dart';

void main() {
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
    await t.tap(find.text('选择'));
    await t.pumpAndSettle();
    await t.tap(find.text('确认范围'));
    await t.pumpAndSettle();
    expect(result!.label, original.label);
  });
}
