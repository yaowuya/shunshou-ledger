import 'package:flutter/material.dart';

import '../../domain/filter.dart';
import '../../domain/ledger.dart';
import '../shared/studio.dart';
import '../shared/ui.dart';

String _date(DateTime d, DateTime today) =>
    '${d.year == today.year ? '' : '${d.year} 年 '}${d.month} 月 ${d.day} 日';

/// 为日期筛选生成短标签，跨年范围保留两个年份以免混淆。
String studioDateRange(DateSpan dates, DateTime today) {
  final a = dates.start, b = dates.end;
  if (a == b) return _date(a, today);
  if (a.year != b.year) return '${isoDay(a)} – ${isoDay(b)}';
  final year = a.year == today.year ? '' : '${a.year}年';
  final month = a.month == b.month ? '' : '${b.month}月';
  return '$year${a.month}月${a.day}日 – $month${b.day}日';
}

/// 搜索与高级筛选入口。清空关键词时通知查询方，不重置其他条件。
class StudioBillSearch extends StatelessWidget {
  const StudioBillSearch({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.expanded,
    required this.toggle,
  });
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool expanded;
  final VoidCallback toggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: colors.line),
    );
    return Semantics(
      container: true,
      child: TextField(
        key: const ValueKey('bills-search'),
        controller: controller,
        onChanged: onChanged,
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        textInputAction: TextInputAction.search,
        style: TextStyle(fontSize: 14, color: colors.ink),
        decoration: InputDecoration(
          hintText: '搜索分类、金额或备注',
          hintStyle: colors.small.copyWith(fontSize: 14),
          filled: true,
          fillColor: colors.surface,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          enabledBorder: border,
          focusedBorder: border.copyWith(
            borderSide: BorderSide(color: colors.accent, width: 2),
          ),
          prefixIconConstraints: const BoxConstraints.tightFor(
            width: 38,
            height: 46,
          ),
          prefixIcon: Center(
            child: StudioIcon('search', size: 17, color: colors.muted),
          ),
          suffixIconConstraints: const BoxConstraints(minHeight: 46),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (controller.text.isNotEmpty)
                IconButton(
                  tooltip: '清空搜索',
                  icon: StudioIcon('close', size: 17, color: colors.muted),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
              IconButton(
                tooltip: expanded ? '收起' : '筛选',
                // 把展开状态并入按钮，避免滚出屏幕后留下单独的读屏节点。
                icon: Semantics(
                  expanded: expanded,
                  child: Icon(
                    expanded ? Icons.keyboard_arrow_up : Icons.tune_rounded,
                    size: 19,
                  ),
                ),
                color: expanded ? colors.accent : colors.muted,
                onPressed: toggle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 日期与方向独立切换。方向下标依次为全部、支出、收入。
class StudioBillFilters extends StatelessWidget {
  const StudioBillFilters({
    super.key,
    required this.date,
    required this.range,
    required this.onDate,
    required this.direction,
    required this.onDirection,
  });
  final String date;
  final DateSpan? range;
  final VoidCallback onDate;
  final int direction;
  final ValueChanged<int> onDirection;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final small = MediaQuery.sizeOf(context).width < 360;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        overflowAlignment: OverflowBarAlignment.end,
        spacing: 4,
        children: [
          Tooltip(
            message: '选择范围',
            child: Semantics(
              button: true,
              value: switch (range) {
                null => null,
                final dates =>
                  dates.days == 1 ? isoDay(dates.start) : dates.label,
              },
              child: InkWell(
                onTap: onDate,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          date,
                          style: colors.strong.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: small ? 12 : 13,
                            color: colors.accent,
                          ),
                        ),
                      ),
                      gap(4),
                      StudioIcon('down', size: 15, color: colors.accent),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // 方向换行后也保留 40 高按钮与日期入口之间的 4 像素高度差。
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  for (final (index, title) in ['全部', '支出', '收入'].indexed)
                    Pill(
                      title,
                      active: direction == index,
                      height: 40,
                      size: 13,
                      horizontal: small ? 9 : 11,
                      fg: direction == index ? colors.onAction : colors.ink,
                      bg: direction == index ? colors.action : colors.mist,
                      onTap: () => onDirection(index),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 同步播报当前筛选结果的笔数和合计，只展示选中的收支方向。
class StudioBillSummary extends StatelessWidget {
  const StudioBillSummary({
    super.key,
    required this.result,
    required this.income,
  });
  final BillResult result;
  final bool? income;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final style = colors.small.copyWith(fontSize: 13, color: colors.ink);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.mist,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Wrap(
          spacing: 4,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '共 ${result.rows.length} 笔',
              style: style.copyWith(fontWeight: FontWeight.w700),
            ),
            StudioBillTotals(
              expense: income == true ? null : result.expense,
              income:
                  income == false ||
                      (!colors.isStudio && income == null && result.income == 0)
                  ? null
                  : result.income,
            ),
          ],
        ),
      ),
    );
  }
}

/// 以分接收合计。未传的方向不显示，按日汇总时也省略无流水的方向。
class StudioBillTotals extends StatelessWidget {
  const StudioBillTotals({super.key, this.expense, this.income});

  StudioBillTotals.daily((int, int) totals, {super.key})
    : expense = totals.$1 == 0 ? null : totals.$1,
      income = totals.$2 == 0 ? null : totals.$2;

  final int? expense, income;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final style = colors.small.copyWith(fontSize: 13, color: colors.ink);
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      alignment: WrapAlignment.end,
      children: [
        if (expense != null)
          Text('支出 ${context.displayMoney(expense!)}', style: style),
        if (income != null)
          Text(
            '收入 ${context.displayMoney(income!, signed: !colors.isStudio)}',
            style: style,
          ),
      ],
    );
  }
}

/// 在时间排序的流水组前标注本地日期，跨年时同时标明年份。
class StudioBillDay extends StatelessWidget {
  const StudioBillDay({super.key, required this.date, required this.today});
  final DateTime date, today;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final sub = colors.small.copyWith(fontSize: 13);
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final title = dayKey(date) == dayKey(today)
        ? '今天'
        : dayKey(date) == dayKey(yesterday)
        ? '昨天'
        : '${date.month}月${date.day}日';
    return Container(
      margin: const EdgeInsets.fromLTRB(1, 5, 1, 1),
      constraints: BoxConstraints(
        minHeight: MediaQuery.sizeOf(context).height <= 700 ? 44 : 48,
      ),
      alignment: Alignment.center,
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  Text(title, style: colors.strong.copyWith(fontSize: 16)),
                  gap(8),
                  Text('周${'一二三四五六日'[date.weekday - 1]}', style: sub),
                ],
              ),
            ),
          ),
          gap(8),
          Expanded(
            child: fit(
              _date(date, today),
              sub,
              alignment: Alignment.centerRight,
            ),
          ),
        ],
      ),
    );
  }
}

/// 区分首次记账与筛选无结果，操作由调用方按当前查询选择。
class StudioBillEmpty extends StatelessWidget {
  const StudioBillEmpty({
    super.key,
    required this.emptyBook,
    required this.action,
    required this.onTap,
  });
  final bool emptyBook;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(colors.cardRadius),
      ),
      padding: const EdgeInsets.fromLTRB(18, 26, 18, 22),
      child: Column(
        children: [
          Text(emptyBook ? '这个账本还没有记录' : '没有符合条件的账单', style: colors.strong),
          gap(8),
          TextButton(onPressed: onTap, child: Text(action)),
        ],
      ),
    );
  }
}

/// 日期选择和删除确认共用的滚动弹窗。直接关闭不返回选择结果。
class StudioBillDialog extends StatelessWidget {
  const StudioBillDialog(this.title, {super.key, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: context.palette.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    insetPadding: const EdgeInsets.all(14),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 13, 18, 20),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: context.palette.strong.copyWith(fontSize: 18),
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.pop(context),
                  icon: const StudioIcon('close'),
                ),
              ],
            ),
            gap(12),
            ...children,
          ],
        ),
      ),
    ),
  );
}

/// 仅在用户明确确认时返回 true；实际删除由调用方使用原账本与流水执行。
Future<bool> confirmStudioBillDelete(
  BuildContext context,
  Book book,
  Tx tx,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.palette;
        final style = colors.small.copyWith(fontSize: 14);
        final date = _date(tx.date, DateTime.now());
        final category = book.cat(tx.categoryId);
        return StudioBillDialog(
          '删除这笔账单？',
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '$date ${clock(tx.date)} · ${category.name} ${ctx.displayMoney(tx.cents)}',
                style: style,
              ),
            ),
            if (tx.note.isNotEmpty) ...[
              gap(8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  tx.note,
                  style: style,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            gap(16),
            Row(
              spacing: 10,
              children: [
                for (final remove in [false, true])
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx, remove),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        foregroundColor: remove ? colors.onDanger : colors.ink,
                        backgroundColor: remove ? colors.danger : colors.mist,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(remove ? '确认删除' : '取消'),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    ) ??
    false;

/// 以读屏选中状态标识当前日期范围，选择后由查询页解析实际起止日。
class StudioRangeChoice extends StatelessWidget {
  const StudioRangeChoice({
    super.key,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });
  final String title, subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final style = TextStyle(
      fontSize: 14,
      color: selected ? colors.accent : colors.ink,
    );
    return Semantics(
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colors.line)),
          ),
          child: Row(
            children: [
              Text(title, style: style),
              gap(8),
              Expanded(
                child: Text(subtitle, textAlign: TextAlign.end, style: style),
              ),
              gap(4),
              StudioIcon('right', size: 15, color: style.color),
            ],
          ),
        ),
      ),
    );
  }
}
