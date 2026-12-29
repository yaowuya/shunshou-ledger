import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/main.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/presentation/bills/studio_bills.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  late LedgerStore store;
  Future<void> open(WidgetTester t, {bool empty = false}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 760);
    addTearDown(t.view.reset);
    store = LedgerStore.memory();
    if (!empty) {
      for (final (name, cents) in [
        ('早餐', 800),
        ('买菜', 2200),
        ('工资收入', 50000),
      ]) {
        final c = store.book.leaves.firstWhere((x) => x.name == name);
        await store.save(
          Tx(
            id: name,
            categoryId: c.id,
            income: c.income,
            cents: cents,
            date: DateTime.now(),
            note: name == '早餐' ? 'NightSnack' : '',
          ),
        );
      }
    }
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final f = find.text(label).hitTestable();
    expect(f, findsWidgets, reason: label);
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  Future<void> tool(WidgetTester t, String title) async {
    await t.tap(find.byTooltip(title).hitTestable());
    await t.pumpAndSettle();
  }

  Future<void> checkPeriod(WidgetTester t, String title) async {
    await tool(t, '选择范围');
    final choices = t.widgetList<StudioRangeChoice>(
      find.byType(StudioRangeChoice),
    );
    expect(choices.where((c) => c.selected).map((c) => c.title), [title]);
    await tool(t, '关闭');
  }

  testWidgets('明细搜索常驻，筛选收起后仍可逐项移除条件', (t) async {
    await open(t);
    t.view.physicalSize = const Size(320, 640);
    await t.pumpAndSettle();
    await tap(t, '明细');
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    expect(find.text('全部日期').hitTestable(), findsOneWidget);
    expect(find.text('自定义日期'), findsNothing);
    final category = find.text('全部分类');
    final filter = find.byTooltip('筛选');
    expect(category, findsNothing);
    expect(
      t.getCenter(find.byType(TextField)).dy,
      closeTo(t.getCenter(filter).dy, 1),
    );
    expect(
      t.getCenter(find.text('全部日期')).dy,
      closeTo(t.getCenter(find.text('支出')).dy, 1),
    );
    final top = t.getTopLeft(find.byType(StudioBillSummary)).dy;
    await tool(t, '筛选');
    expect(category, findsOneWidget);
    expect(
      t.getTopLeft(find.byType(StudioBillSummary)).dy - top,
      greaterThan(50),
    );
    await tap(t, '一日三餐');
    await tool(t, '选择范围');
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.text('全部日期')),
      findsOneWidget,
    );
    expect(find.text('自定义日期'), findsOneWidget);
    await tap(t, '今天');
    await t.enterText(find.byType(TextField), 'NightSnack');
    await t.pumpAndSettle();
    await tool(t, '收起');
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    expect(find.text('今天'), findsNothing);
    expect(find.byTooltip('移除日期筛选'), findsOneWidget);
    expect(find.byTooltip('移除分类筛选'), findsOneWidget);
    expect(find.text('早餐'), findsOneWidget);
    expect(find.text('买菜'), findsNothing);
    expect(find.text('重置筛选'), findsOneWidget);
    await tool(t, '筛选');
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      'NightSnack',
    );
    await checkPeriod(t, '今天');
    await tool(t, '收起');
    await tap(t, '重置筛选');
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    expect(find.text('买菜'), findsOneWidget);
    await tool(t, '筛选');
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    await tap(t, '概览');
    await tap(t, '明细');
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    expect(find.text('全部日期').hitTestable(), findsOneWidget);
    expect(find.byTooltip('筛选').hitTestable(), findsOneWidget);
    expect(find.text('按时间 ↓'), findsNothing);
    expect(find.text('全部分类'), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('首次输入即无结果，搜索框保留光标并能继续输入或退格', (t) async {
    await open(t);
    await tap(t, '明细');
    await tool(t, '筛选');
    final editor = find.byType(EditableText);
    await t.showKeyboard(find.byType(TextField));
    final focus = t.widget<EditableText>(editor).focusNode;
    for (final text in ['9', '99', '9', '', 'NightSnack', 'NightSnackX']) {
      t.testTextInput.enterText(text);
      await t.pumpAndSettle();
      expect(
        t.widget<EditableText>(editor).focusNode,
        same(focus),
        reason: text,
      );
      expect(focus.hasFocus, isTrue, reason: text);
      expect(t.widget<EditableText>(editor).controller.text, text);
      expect(t.testTextInput.isVisible, isTrue);
    }
    expect(find.text('没有符合条件的账单'), findsOneWidget);
    await tool(t, '收起');
    expect(t.testTextInput.isVisible, isFalse);
  });

  testWidgets('搜索键盘弹出时底栏让位，关闭后恢复明细和关键词', (t) async {
    await open(t);
    await tap(t, '明细');
    await tool(t, '筛选');
    await t.enterText(find.byType(TextField), 'NightSnack');
    t.view.viewInsets = const FakeViewPadding(bottom: 260);
    await t.pumpAndSettle();
    expect(find.text('记一笔'), findsNothing);
    expect(find.byTooltip('筛选'), findsNothing);
    expect(find.byTooltip('收起').hitTestable(), findsOneWidget);
    expect(find.text('早餐').hitTestable(), findsOneWidget);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.text('记一笔').hitTestable(), findsOneWidget);
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      'NightSnack',
    );
    expect(find.text('早餐'), findsOneWidget);
    expect(find.text('买菜'), findsNothing);
  });

  testWidgets('概览本月笔数进入明细，范围选择本月；按收支切换只清除冲突的分类', (t) async {
    await open(t);
    await tap(t, '3 笔 ›');
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    expect(find.text('本月'), findsNothing);
    expect(find.byTooltip('移除日期筛选'), findsOneWidget);
    await tool(t, '筛选');
    await checkPeriod(t, '本月');
    await tap(t, '一日三餐');
    await tap(t, '支出');
    expect(find.text('买菜'), findsNothing);
    expect(find.text('早餐'), findsOneWidget);
    await tap(t, '支出');
    await tap(t, '全部');
    expect(find.text('买菜'), findsNothing);
    await tap(t, '收入');
    expect(find.text('工资收入'), findsOneWidget);
    expect(
      t.getSemantics(find.text('重置筛选')),
      isSemantics(label: '重置筛选', isButton: true, hasTapAction: true),
    );
    await tap(t, '重置筛选');
    expect(find.text('账单明细'), findsOneWidget);
    await checkPeriod(t, '全部日期');
    expect(find.byTooltip('收起'), findsOneWidget);
    expect(find.text('买菜'), findsOneWidget);
    expect(find.text('早餐'), findsOneWidget);
  });
  testWidgets('按金额排序搜索时，日期不会挤掉命中的短备注', (t) async {
    await open(t);
    await tap(t, '明细');
    await tool(t, '筛选');
    await tap(t, '按时间 ↓');
    await t.enterText(find.byType(TextField), 'NightSnack');
    await t.pumpAndSettle();
    final result = find.byWidgetPredicate(
      (w) => w is Text && (w.data?.contains('NightSnack') ?? false),
    );
    expect(result, findsOneWidget);
    expect(t.renderObject<RenderParagraph>(result).didExceedMaxLines, isFalse);
    expect(find.text('买菜'), findsNothing);
  });
  testWidgets('底栏进入和重新进入统计都选本月，年度支出入口仍选本年', (t) async {
    await open(t);
    bool selected(String name) => t
        .widget<Semantics>(
          find
              .ancestor(
                of: find.text(name),
                matching: find.byWidgetPredicate(
                  (w) => w is Semantics && w.properties.selected != null,
                ),
              )
              .first,
        )
        .properties
        .selected!;
    final now = DateTime.now();
    await tap(t, '统计');
    expect(selected('本月'), isTrue);
    expect(
      find.textContaining(isoDay(DateTime(now.year, now.month))),
      findsWidgets,
    );
    await tap(t, '概览');
    await tap(t, '${now.year}年支出 ›');
    expect(selected('本年'), isTrue);
    await tap(t, '期间总支出');
    await tap(t, '统计');
    expect(selected('本年'), isTrue);
    await tap(t, '概览');
    await tap(t, '统计');
    expect(selected('本月'), isTrue);
  });

  testWidgets('从首页本月收入进入明细，点底栏统计也保留收入来源和月份', (t) async {
    await open(t);
    await tap(t, '本月收入 ›');
    await tap(t, '期间总收入');
    expect(find.text('账单明细'), findsOneWidget);
    await tap(t, '统计');
    expect(find.text('期间总收入'), findsOneWidget);
    final now = DateTime.now();
    expect(
      find.textContaining(isoDay(DateTime(now.year, now.month))),
      findsWidgets,
    );
  });
  testWidgets('从统计进入明细后系统返回到相同的统计视角与期间', (t) async {
    await open(t);
    await tap(t, '统计');
    await tap(t, '季度');
    await tap(t, '收支结余');
    await tap(t, '期间总支出');
    expect(find.text('账单明细'), findsOneWidget);
    expect(find.text('工资收入'), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('统计分析'), findsOneWidget);
    expect(find.text('期间总收入'), findsOneWidget);
    final d = DateTime.now();
    expect(
      find.textContaining(isoDay(DateTime(d.year, (d.month - 1) ~/ 3 * 3 + 1))),
      findsWidgets,
    );
  });
  testWidgets('没有流水时明细明确引导新增并允许直接进入记账', (t) async {
    await open(t, empty: true);
    await tap(t, '明细');
    expect(find.text('重置筛选'), findsNothing);
    await tap(t, '记录第一笔');
    expect(find.text('常用 · 12'), findsOneWidget);
  });
  testWidgets('设置预览是支出大类数，空账本可备份 JSON，不能导出不可恢复的空 CSV', (t) async {
    await open(t, empty: true);
    await tap(t, '设置');
    expect(find.text('子分类数'), findsOneWidget);
    await t.ensureVisible(find.text('分类与图标管理'));
    await t.pumpAndSettle();
    expect(find.text('+13'), findsOneWidget);
    await t.ensureVisible(find.text('生成本地备份'));
    await t.pumpAndSettle();
    await tap(t, '生成本地备份');
    await tap(t, 'CSV 账单明细');
    expect(find.textContaining('没有流水'), findsOneWidget);
    expect(find.textContaining('.json'), findsOneWidget);
    expect(find.textContaining('.csv'), findsNothing);
  });
}
