import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/presentation/bills/studio_bills.dart';

/// 定位明细页常驻的搜索框，避免与其它输入框混淆。
Finder get billSearch => find.byKey(const ValueKey('bills-search'));

Future<void> _tap(WidgetTester t, Finder control) async {
  expect(control, findsOneWidget);
  if (control.hitTestable().evaluate().isEmpty) {
    await t.ensureVisible(control);
    await t.pumpAndSettle();
  }
  await t.tap(control.hitTestable());
  await t.pumpAndSettle();
}

/// 展开当前明细的筛选条件；已展开时只核对分类入口，不重复切换。
Future<void> showBillFilters(WidgetTester t) async {
  final toggle = find.byTooltip('筛选');
  if (toggle.evaluate().isNotEmpty) await _tap(t, toggle);
  expect(find.byTooltip('收起'), findsOneWidget);
  expect(find.text('全部分类'), findsOneWidget);
}

/// 收起筛选并核对分类入口隐藏；调用者可以继续核对保留的条件。
Future<void> hideBillFilters(WidgetTester t) async {
  final toggle = find.byTooltip('收起');
  if (toggle.evaluate().isNotEmpty) await _tap(t, toggle);
  expect(find.byTooltip('筛选'), findsOneWidget);
  expect(find.text('全部分类'), findsNothing);
}

/// 在范围选择弹窗中选预设日期，避免误点页面上的同名标签。
Future<void> chooseBillPeriod(WidgetTester t, String title) async {
  await _tap(t, find.byTooltip('选择范围'));
  await _tap(
    t,
    find.descendant(
      of: find.byType(StudioRangeChoice),
      matching: find.text(title),
    ),
  );
}

/// 分别核对汇总栏的笔数、收支方向与金额，不把某一天或单笔金额当成总额。
void expectBillSummary(String expected) {
  final summary = find.byType(StudioBillSummary);
  expect(summary, findsOneWidget);
  final parts = find.descendant(of: summary, matching: find.byType(Text));
  expect(
    parts.evaluate().map((e) => (e.widget as Text).data),
    expected.split(' · '),
  );
}

/// 短日期显示在范围按钮，读屏值保留精确起止日，笔数由同一份筛选结果汇总。
void expectBillPeriod(String range, int count) {
  final button = find.byTooltip('选择范围');
  expect(button, findsOneWidget);
  final label = find.descendant(of: button, matching: find.byType(Text));
  expect(label, findsOneWidget);
  if (range == '全部时间' || range == '全部日期') {
    expect((label.evaluate().single.widget as Text).data, '全部日期');
  } else {
    expect(
      find.descendant(
        of: button,
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.value == range,
        ),
      ),
      findsOneWidget,
      reason: range,
    );
  }
  expect(
    find.descendant(
      of: find.byType(StudioBillSummary),
      matching: find.text('共 $count 笔'),
    ),
    findsOneWidget,
  );
}
