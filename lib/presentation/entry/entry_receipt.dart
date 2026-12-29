import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/ledger.dart';
import '../shared/dates.dart';
import '../shared/studio.dart';
import '../shared/ui.dart';

/// 在短屏保留一行，笔数入口展开完整列表，避免挤掉常用分类或键盘。
class EntryReceipt extends StatelessWidget {
  const EntryReceipt({
    super.key,
    required this.book,
    required this.rows,
    required this.editingId,
    required this.height,
    required this.onEdit,
    required this.onCancelEdit,
    required this.onMore,
  });
  final Book book;
  final List<Tx> rows;
  final String? editingId;
  final double height;
  final ValueChanged<Tx> onEdit, onMore;
  final VoidCallback onCancelEdit;

  Future<void> _showAll(BuildContext context) async {
    final snapshot = List<Tx>.unmodifiable(rows);
    final result = await sheet<({Tx tx, bool more})>(
      context,
      '本次已记',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Totals(snapshot),
          gap(8),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .55,
            ),
            child: ListView.separated(
              key: const ValueKey('all-receipts'),
              shrinkWrap: true,
              itemCount: snapshot.length,
              separatorBuilder: (_, _) => gap(6),
              itemBuilder: (ctx, index) {
                final tx = snapshot[index];
                return _ReceiptLine(
                  book: book,
                  tx: tx,
                  active: editingId == tx.id,
                  onEdit: () => Navigator.pop(ctx, (tx: tx, more: false)),
                  onMore: () => Navigator.pop(ctx, (tx: tx, more: true)),
                );
              },
            ),
          ),
        ],
      ),
    );
    if (context.mounted && result != null && rows.contains(result.tx)) {
      (result.more ? onMore : onEdit)(result.tx);
    }
  }

  Widget _studioRow(BuildContext context) {
    final colors = context.palette;
    final text = colors.strong.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w600,
    );
    final action = text.copyWith(color: colors.accent);
    final actionHeight = height < 550 ? 36.0 : 44.0;
    Widget button(Widget child, VoidCallback onTap) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: actionHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Center(child: child),
        ),
      ),
    );
    final count = Tooltip(
      message: '查看本次全部记录',
      child: button(
        fit('本次已记 ${rows.length} 笔', text),
        () => _showAll(context),
      ),
    );
    if (editingId != null) {
      return Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: fit('编辑这笔', text),
            ),
          ),
          if (rows.isNotEmpty) Expanded(flex: 2, child: count),
          Expanded(child: button(fit('取消修改', action), onCancelEdit)),
        ],
      );
    }
    final tx = rows.first;
    final name = book.cat(tx.categoryId).name;
    final price = context.displayMoney(tx.cents, signed: tx.income);
    return Row(
      children: [
        Flexible(flex: 2, child: count),
        Expanded(
          flex: 3,
          child: button(
            Row(
              spacing: 5,
              children: [
                Expanded(
                  child: Row(
                    spacing: 4,
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          style: action,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Flexible(flex: 2, child: fit(price, action)),
                    ],
                  ),
                ),
                StudioIcon('edit', size: 15, color: colors.accent),
                fit('修改', action),
              ],
            ),
            () => onEdit(tx),
          ),
        ),
        SizedBox.square(
          dimension: actionHeight,
          child: IconButton(
            tooltip: '更多操作，$name',
            onPressed: () => onMore(tx),
            icon: Icon(Icons.more_horiz, size: 20, color: colors.muted),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    if (colors.isStudio) return _studioRow(context);
    final largeText = MediaQuery.textScalerOf(context).scale(12) > 16;
    final compact = height < 810 && !largeText;
    final limit = compact || largeText
        ? 1
        : height >= 870
        ? 3
        : 2;
    final preview = rows.take(limit).toList();
    // 修改旧记录时，即使不在最近几笔中，也在预览中标明正在修改的那笔。
    if (editingId != null && !preview.any((e) => e.id == editingId)) {
      preview.last = rows.firstWhere((e) => e.id == editingId);
    }
    final count = Tooltip(
      message: '查看本次全部记录',
      child: Pill(
        '已记 ${rows.length} 笔',
        icon: Icons.expand_more_rounded,
        height: compact ? 44 : 36,
        horizontal: 7,
        bg: colors.mint,
        fg: colors.income,
        onTap: () => _showAll(context),
      ),
    );
    final lines = Column(
      spacing: 4,
      children: [
        for (final row in preview)
          _ReceiptLine(
            book: book,
            tx: row,
            compact: compact,
            active: editingId == row.id,
            onEdit: () => onEdit(row),
            onMore: () => onMore(row),
          ),
      ],
    );
    return compact
        ? Row(
            children: [
              count,
              gap(5),
              Expanded(child: lines),
            ],
          )
        : Column(
            children: [
              Row(
                children: [
                  count,
                  if (!largeText) ...[gap(8), Expanded(child: _Totals(rows))],
                ],
              ),
              gap(4),
              lines,
            ],
          );
  }
}

class _Totals extends StatelessWidget {
  const _Totals(this.rows);
  final List<Tx> rows;

  @override
  Widget build(BuildContext context) {
    final expense = rows.total(false);
    final income = rows.total(true);
    final colors = context.palette;
    return Wrap(
      spacing: 10,
      alignment: WrapAlignment.end,
      children: [
        if (expense > 0)
          Text(
            '支出 ${context.displayMoney(expense)}',
            style: colors.small.copyWith(color: colors.ink),
          ),
        if (income > 0)
          Text(
            '收入 ${context.displayMoney(income, signed: true)}',
            style: colors.small.copyWith(color: colors.income),
          ),
      ],
    );
  }
}

class _ReceiptLine extends StatelessWidget {
  const _ReceiptLine({
    required this.book,
    required this.tx,
    required this.active,
    required this.onEdit,
    required this.onMore,
    this.compact = false,
  });
  final Book book;
  final Tx tx;
  final bool active, compact;
  final VoidCallback onEdit, onMore;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final c = book.cat(tx.categoryId);
    final date = day(tx.date) == daysAgo(0)
        ? ''
        : '${tx.date.month}/${tx.date.day}·';
    final price = context.displayMoney(tx.cents, signed: tx.income);
    final title = '$date${c.name}';
    return Panel(
      radius: 14,
      color: active ? colors.mist : colors.surface,
      border: active ? colors.accent : colors.line,
      padding: EdgeInsets.only(left: compact ? 8 : 10),
      child: Row(
        children: [
          if (!compact) ...[
            if (colors.isStudio)
              StudioCategoryIcon(c.icon)
            else
              CatIcon(c.icon, size: 30),
            gap(7),
          ],
          Expanded(
            child: InkWell(
              onTap: active ? null : onEdit,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: compact ? 44 : 50),
                child: LayoutBuilder(
                  builder: (_, box) {
                    final narrow = box.maxWidth < 132;
                    final name = Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: colors.small.copyWith(
                        color: colors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                    final amount = fit(
                      price,
                      colors.mono(
                        tx.income ? colors.income : colors.expense,
                        compact ? 12 : 13,
                      ),
                      alignment: narrow
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                    );
                    if (narrow) {
                      return Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [name, amount],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              name,
                              if (!compact)
                                Text(
                                  tx.note.isEmpty ? clock(tx.date) : tx.note,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: colors.small,
                                ),
                            ],
                          ),
                        ),
                        gap(4),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: math.max(50, box.maxWidth * .55),
                          ),
                          child: amount,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              minimumSize: const Size(44, 44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: colors.accent,
            ),
            onPressed: onEdit,
            child: Text(
              active ? '取消修改' : '修改',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          IconButton(
            tooltip: '更多操作，${c.name}',
            onPressed: onMore,
            style: IconButton.styleFrom(
              minimumSize: const Size.square(44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: Icon(Icons.more_horiz, color: colors.muted, size: 20),
          ),
        ],
      ),
    );
  }
}

enum ReceiptAction { edit, repeat, delete }

/// 仅返回选中的回执操作；关闭时返回 null，删除仍需由调用方二次确认。
Future<ReceiptAction?> receiptActions(BuildContext context, Book book, Tx tx) {
  final c = book.cat(tx.categoryId);
  final colors = context.palette;
  return sheet<ReceiptAction>(
    context,
    '账单操作',
    Builder(
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            color: colors.canvas,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${book.parent(tx).name} / ${c.name}  ${ctx.displayMoney(tx.cents, signed: tx.income)}',
                  style: colors.strong,
                ),
                Text(
                  '${isoDay(tx.date)}  ${clock(tx.date)}',
                  style: colors.small,
                ),
                if (tx.note.isNotEmpty)
                  Text(
                    tx.note,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: colors.small,
                  ),
              ],
            ),
          ),
          for (final (action, icon, label) in const [
            (ReceiptAction.edit, Icons.edit_outlined, '修改这笔'),
            (ReceiptAction.repeat, Icons.add_rounded, '再记一笔'),
            (ReceiptAction.delete, Icons.delete_outline, '删除这笔账单'),
          ])
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(icon),
              iconColor: action == ReceiptAction.delete
                  ? colors.expense
                  : colors.accent,
              textColor: action == ReceiptAction.delete
                  ? colors.expense
                  : colors.ink,
              title: Text(label),
              onTap: () => Navigator.pop(ctx, action),
            ),
        ],
      ),
    ),
  );
}
