import 'package:flutter/material.dart';

import '../../application/ledger_store.dart';
import '../../domain/ledger.dart';
import '../shared/ui.dart';

/// 概览与设置共用同一个预算编辑弹窗。
Future<void> showBudget(BuildContext context, LedgerStore store) =>
    ledgerDialog<void>(
      context,
      title: '设置月度支出预算',
      icon: const BadgeIcon(Icons.pie_chart_outline_rounded, size: 34),
      body: (_) => _Budget(store),
    );

class _Budget extends StatefulWidget {
  const _Budget(this.store);
  final LedgerStore store;
  @override
  State<_Budget> createState() => _BudgetState();
}

class _BudgetState extends State<_Budget> {
  late final field = TextEditingController(
    text: widget.store.book.budget == 0
        ? ''
        : decimal(widget.store.book.budget),
  );
  String? error;
  bool saving = false;
  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    final dialog = ModalRoute.of(context)!;
    if (!dialog.isCurrent) return;
    final n = parseCents(field.text);
    if (n == null || n < 10000) {
      setState(() => error = '预算至少 100 元，请输入有效金额');
      return;
    }
    setState(() => saving = true);
    try {
      await widget.store.setBudget(n);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        saving = false;
        error = errorText(e);
      });
      return;
    }
    if (!mounted || !dialog.isCurrent) return;
    // Flutter 退场动画开始时已放开遮罩；阻止连点落到下层的导入按钮。
    final guard = OverlayEntry(
      builder: (_) => const ModalBarrier(dismissible: false),
    );
    Overlay.of(context).insert(guard);
    try {
      Navigator.pop(context);
      await dialog.completed;
    } finally {
      guard.remove();
      guard.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: field,
        enabled: !saving,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onSubmitted: (_) => save(),
        decoration: InputDecoration(
          labelText: '每月预算金额（元）',
          prefixText: '¥ ',
          errorText: error,
        ),
      ),
      gap(14),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final v in [600000, 1000000, 1500000])
            Pill(
              money(v, whole: true),
              bg: context.palette.mist,
              fg: context.palette.accent,
              horizontal: 10,
              onTap: saving
                  ? null
                  : () => setState(() {
                      field.text = '${v ~/ 100}';
                      error = null;
                    }),
            ),
        ],
      ),
      gap(24),
      DialogActions('保存预算', saving ? null : save),
    ],
  );
}

/// 在当前设备上新建账本或切换到已有账本。
class BookPicker extends StatefulWidget {
  const BookPicker(this.store, {super.key});
  final LedgerStore store;
  @override
  State<BookPicker> createState() => _BookPickerState();
}

class _BookPickerState extends State<BookPicker> {
  final name = TextEditingController();
  String? error;
  bool busy = false;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> pick([Book? book]) async {
    if (busy) return;
    busy = true;
    try {
      if (book == null) {
        await widget.store.create(name.text);
      } else {
        await widget.store.select(book.id);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final b in widget.store.books) ...[
        Panel(
          border: b.id == widget.store.book.id
              ? context.palette.accent
              : context.palette.line,
          radius: 16,
          onTap: () => pick(b),
          child: Row(
            children: [
              const BadgeIcon(Icons.book_outlined),
              gap(10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.name, style: context.palette.strong),
                    Text('${b.rows.length} 笔', style: context.palette.small),
                  ],
                ),
              ),
              if (b.id == widget.store.book.id)
                Icon(
                  Icons.check_circle,
                  color: context.palette.accent,
                  size: 20,
                ),
            ],
          ),
        ),
        gap(10),
      ],
      gap(8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: name,
              maxLength: 24,
              onSubmitted: (_) => pick(),
              decoration: InputDecoration(
                hintText: '输入新账本名称',
                isDense: true,
                errorText: error,
                counterText: '',
              ),
            ),
          ),
          gap(8),
          Pill('新建', active: true, height: 44, horizontal: 20, onTap: pick),
        ],
      ),
      gap(10),
      Text('新账本从零开始，分类、预算和流水独立保存。', style: context.palette.small),
    ],
  );
}
