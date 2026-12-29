import 'package:flutter/material.dart';

import '../../domain/ledger.dart';
import '../shared/studio.dart';
import '../shared/ui.dart';

/// 展示同一账本快照中的流水和分类，由详情路由处理编辑、复用和删除。
class StudioBillDetail extends StatelessWidget {
  const StudioBillDetail({
    super.key,
    required this.book,
    required this.tx,
    required this.onEdit,
    required this.onRepeat,
    required this.onDelete,
  });
  final Book book;
  final Tx tx;
  final VoidCallback onEdit, onRepeat, onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final category = book.cat(tx.categoryId);
    final date = tx.date;
    final inset = studioInset(context);
    final fields = [
      ('收支', tx.income ? '收入' : '支出'),
      ('分类', '${book.parent(tx).name} / ${category.name}'),
      ('时间', '${date.year} 年 ${date.month} 月 ${date.day} 日 ${clock(date)}'),
      ('账本', book.name),
      ('备注', tx.note.isEmpty ? '—' : tx.note),
    ];
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(inset, 0, inset, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const StudioHeader('账单详情'),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 23, 20, 14),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(colors.cardRadius),
            ),
            child: Column(
              children: [
                StudioCategoryIcon(category.icon, size: 34),
                gap(8),
                Text(
                  category.name,
                  style: colors.strong.copyWith(fontSize: 18),
                  textAlign: TextAlign.center,
                ),
                gap(12),
                StudioAmount(tx.income ? tx.cents : -tx.cents, size: 32),
                gap(24),
                for (final (label, value) in fields) ...[
                  Divider(height: 1, color: colors.line),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: colors.small.copyWith(fontSize: 14)),
                        gap(12),
                        Expanded(
                          child: SelectionArea(
                            child: Text(
                              value,
                              textAlign: TextAlign.right,
                              style: colors.strong.copyWith(
                                fontWeight: FontWeight.w500,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          gap(18),
          FilledButton.icon(
            onPressed: onEdit,
            icon: StudioIcon('edit', color: colors.onAction),
            label: const Text('编辑这笔'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              textStyle: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          _ActionRow('再记一笔', onTap: onRepeat, icon: const StudioIcon('add')),
          Divider(height: 1, color: colors.line),
          _ActionRow('删除账单', onTap: onDelete, color: colors.expense),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow(this.label, {required this.onTap, this.icon, this.color});
  final String label;
  final VoidCallback onTap;
  final Widget? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 59),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                color: color ?? context.palette.ink,
              ),
            ),
          ),
          ?icon,
        ],
      ),
    ),
  );
}
