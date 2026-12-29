import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/application/appearance.dart';
import 'package:shunshou_ledger/application/ledger_store.dart';
import 'package:shunshou_ledger/domain/ledger.dart';
import 'package:shunshou_ledger/main.dart';

// 只延迟提交，仍然用真实的内存账本校验和发布变更。
class _SlowStore extends ChangeNotifier implements LedgerStore {
  _SlowStore() {
    inner.addListener(notifyListeners);
  }
  final inner = LedgerStore.memory();
  final gate = Completer<void>();
  bool started = false;
  @override
  Directory? get directory => null;
  @override
  AppearancePreference get appearance => inner.appearance;
  @override
  Book get book => inner.book;
  @override
  List<Book> get books => inner.books;
  @override
  void dispose() {
    inner.dispose();
    super.dispose();
  }

  Future<void> _hold() {
    started = true;
    return gate.future;
  }

  @override
  Future<void> save(Tx tx, {String? bookId, Tx? expected}) async {
    await _hold();
    await inner.save(tx, bookId: bookId, expected: expected);
  }

  @override
  Future<void> setBudget(int cents) async {
    await _hold();
    await inner.setBudget(cents);
  }

  @override
  Future<void> delete(String id, {String? bookId, Tx? expected}) async {
    await _hold();
    await inner.delete(id, bookId: bookId, expected: expected);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(
    () => Catalog.load(File('assets/categories.json').readAsStringSync()),
  );
  late _SlowStore store;
  Future<void> open(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 826);
    addTearDown(t.view.reset);
    store = _SlowStore();
    addTearDown(store.dispose);
    await store.appearance.select(Appearance.mint);
    await store.inner.save(
      Tx(
        id: 'prev',
        categoryId: 'group0.0',
        income: false,
        cents: 813,
        date: DateTime.now(),
      ),
    );
    await t.pumpWidget(LedgerApp(store: store));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String name) async {
    await t.tap(find.text(name).hitTestable().first);
    await t.pumpAndSettle();
  }

  testWidgets('提交记账时阻止返回和操作说明，写入失败保留输入', (t) async {
    await open(t);
    await tap(t, '记一笔');
    await tap(t, '8');
    await tap(t, '保存');
    expect(store.started, isTrue);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    final field = find.byKey(const ValueKey('entry-amount'));
    expect(field, findsOneWidget);
    await t.tapAt(t.getCenter(find.byTooltip('操作说明')));
    await t.pumpAndSettle();
    expect(find.text('操作说明'), findsNothing);
    store.gate.completeError(const FormatException('合成写入失败'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(field).controller!.text, '8');
    expect(find.textContaining('合成写入失败'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(store.book.rows.length, 1);
  });
  testWidgets('删除写入中不会新开再记一笔，删除后只关闭原详情', (t) async {
    await open(t);
    await tap(t, '早餐');
    await tap(t, '删除账单');
    await tap(t, '确认删除');
    expect(store.started, isTrue);
    await t.tapAt(t.getCenter(find.text('再记一笔')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('entry-amount')), findsNothing);
    store.gate.complete();
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 2));
    expect(store.book.rows, isEmpty);
    expect(find.text('记录第一笔'), findsOneWidget);
  });
  testWidgets('保存预算过程中关闭、取消、遮罩和系统返回不能提前退出', (t) async {
    await open(t);
    await tap(t, '设置月度预算');
    await tap(t, '¥3,000');
    await tap(t, '保存预算');
    expect(store.started, isTrue);
    for (final button in [find.text('取消'), find.byTooltip('关闭')]) {
      await t.tapAt(t.getCenter(button));
      await t.pumpAndSettle();
      expect(find.text('保存预算'), findsOneWidget);
    }
    await t.tapAt(const Offset(5, 40));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('保存预算'), findsOneWidget);
    store.gate.complete();
    await t.pumpAndSettle();
    expect(find.text('保存预算'), findsNothing);
    expect(store.book.budget, 300000);
  });
}
