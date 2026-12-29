import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../application/ledger_store.dart';
import '../../domain/filter.dart';
import '../../domain/ledger.dart';
import '../../domain/overview_summary.dart';
import '../bills/bills_page.dart';
import '../entry/entry_page.dart';
import '../shared/studio.dart';
import '../shared/studio_finance.dart';
import '../shared/ui.dart';
import 'studio_receipt.dart';
import 'studio_week.dart';

/// 四款主题的首页。日期选择与左滑状态留在此页，账单查询交给外层导航。
class StudioOverview extends StatefulWidget {
  const StudioOverview({
    super.key,
    required this.summary,
    required this.store,
    required this.onBills,
    required this.onStats,
    required this.onSettings,
    required this.onBudget,
  });
  final OverviewSummary summary;
  final LedgerStore store;
  final ValueChanged<BillsQuery> onBills;
  final VoidCallback onStats, onSettings, onBudget;

  @override
  State<StudioOverview> createState() => _StudioOverviewState();
}

class _StudioOverviewState extends State<StudioOverview> {
  OverviewSummary get summary => widget.summary;
  DateTime get today => summary.asOf;
  DateTime? pickedDay;
  String? opened;
  int get selected => pickedDay == null
      ? 6
      : summary.week.indexWhere((entry) => entry.date == pickedDay);

  @override
  void didUpdateWidget(StudioOverview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.summary.asOf != today) {
      if (selected == -1) pickedDay = null;
      opened = null;
    }
  }

  void _selectDay(DateTime date) {
    // 每日金额弹层可能在午夜前打开，不能在更新后的窗口里沿用旧下标。
    if (!summary.week.any((entry) => entry.date == date)) {
      _day(date);
      return;
    }
    setState(() {
      pickedDay = date == today ? null : date;
      opened = null;
    });
  }

  void _month([bool? income]) => widget.onBills(
    BillsQuery(range: summary.month, currentMonth: true, income: income),
  );
  void _day(DateTime date) =>
      widget.onBills(BillsQuery(range: DateSpan(date, date)));

  Widget _heading() {
    final colors = context.palette;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height < 708 ? 54 : 62,
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: InkWell(
              onTap: widget.onSettings,
              child: Row(
                children: [
                  const LedgerIcon(size: 34),
                  gap(7),
                  Flexible(
                    child: Text(
                      summary.book.name,
                      style: colors.strong.copyWith(fontSize: 16),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  gap(3),
                  const StudioIcon('down', size: 15),
                ],
              ),
            ),
          ),
          gap(4),
          Flexible(
            flex: 2,
            child: Align(
              alignment: Alignment.centerRight,
              child: fit(
                '${today.month} 月 ${today.day} 日',
                colors.small.copyWith(fontSize: 13),
              ),
            ),
          ),
          const AmountVisibilityButton(),
        ],
      ),
    );
  }

  Widget _ribbon() {
    final budget = summary.book.budget;
    return StudioRibbon(
      ('本月支出', summary.monthExpense, () => _month(false)),
      (
        '预算剩余',
        budget == 0 ? null : budget - summary.monthExpense,
        widget.onBudget,
      ),
    );
  }

  Future<void> _explain() async {
    final remaining = summary.daysRemaining;
    final left = summary.book.budget - summary.monthExpense;
    final toBudget = await sheet<bool>(
      context,
      '平均每天还可用',
      Builder(
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${today.month} 月 ${today.day} 日至 ${today.day + remaining - 1} 日，含今天共 $remaining 天。',
            ),
            gap(8),
            Text(
              summary.book.budget == 0
                  ? '尚未设置月度预算。'
                  : left < 0
                  ? '已超出预算 ${ctx.displayMoney(-left)}。'
                  : '剩余预算 ${ctx.displayMoney(left)} ÷ $remaining 天，每天约 ${ctx.displayMoney(summary.dailyAvailable!)}。',
            ),
            gap(8),
            Text('按剩余预算平均分配，仅供参考。实际账户余额请以账户记录为准。', style: ctx.palette.small),
            gap(16),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('调整月预算'),
            ),
          ],
        ),
      ),
    );
    if (mounted && toBudget == true) widget.onBudget();
  }

  Widget _coast({bool empty = false}) {
    final colors = context.palette;
    final compact = MediaQuery.sizeOf(context).height < 708;
    final unset = summary.book.budget == 0;
    final over = !unset && summary.monthExpense > summary.book.budget;
    final title = empty
        ? '${today.month} 月累计支出'
        : unset
        ? '本月支出'
        : over
        ? '本月已超出预算'
        : '平均每天还可用';
    final value = empty || unset
        ? summary.monthExpense
        : over
        ? summary.monthExpense - summary.book.budget
        : summary.dailyAvailable!;
    final caption = empty
        ? '0 天 · 0 笔记录'
        : unset
        ? '还未设置预算'
        : over
        ? '预算余量为零'
        : '含今天，距月底还有 ${summary.daysRemaining} 天';
    return Material(
      color: colors.heroColor,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(colors.cardRadius),
      child: Stack(
        children: [
          Positioned.fill(
            child: SvgPicture.asset(
              'assets/studio/sea.svg',
              fit: BoxFit.fill,
              excludeFromSemantics: true,
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: empty ? null : _explain,
              child: Container(
                constraints: BoxConstraints(minHeight: compact ? 193 : 215),
                padding: const EdgeInsets.fromLTRB(18, 14, 0, 0),
                alignment: Alignment.topLeft,
                child: FractionallySizedBox(
                  widthFactor: .65,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Flexible(child: fit(title, colors.strong)),
                          if (!empty) ...[
                            gap(4),
                            const StudioIcon('info', size: 15),
                          ],
                        ],
                      ),
                      gap(2),
                      StudioAmount(
                        value,
                        size: MediaQuery.sizeOf(context).width < 356 ? 29 : 36,
                      ),
                      gap(1),
                      fit(
                        caption,
                        colors.small.copyWith(color: const Color(0xff173c64)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _coastBudget() {
    final colors = context.palette;
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(colors.cardRadius),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          children: [
            InkWell(
              onTap: () => _month(false),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    Text('本月已花', style: colors.strong),
                    gap(10),
                    Expanded(
                      child: fit(
                        context.displayMoney(summary.monthExpense),
                        colors.figure(17),
                        alignment: Alignment.centerRight,
                      ),
                    ),
                    gap(7),
                    const StudioIcon('right', size: 15),
                  ],
                ),
              ),
            ),
            Container(height: 1, color: colors.line),
            StudioBudget(summary, onTap: widget.onBudget),
          ],
        ),
      ),
    );
  }

  Widget _monthly({bool empty = false}) {
    final colors = context.palette;
    final compact = MediaQuery.sizeOf(context).height < 708;
    final narrow = MediaQuery.sizeOf(context).width < 356;
    final wallet = colors == mintSpace;
    return Material(
      color: colors.heroColor,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(colors.cardRadius),
      child: LayoutBuilder(
        builder: (ctx, box) {
          final width = math.min(149.0, box.maxWidth * (narrow ? .34 : .39));
          return Stack(
            children: [
              if (wallet)
                Positioned(
                  top: compact ? 6 : 8,
                  right: 6,
                  child: Transform.rotate(
                    angle: -.052,
                    child: SvgPicture.asset(
                      'assets/studio/wallet.svg',
                      width: width,
                      excludeFromSemantics: true,
                    ),
                  ),
                )
              else
                Positioned(
                  top: 53,
                  right: box.maxWidth * .1,
                  child: StudioIcon(
                    colors == weekendReceipt ? 'bills' : 'stats',
                    size: 52,
                    color: colors.accent,
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  narrow ? 15 : 19,
                  empty
                      ? 30
                      : compact
                      ? 16
                      : 20,
                  narrow ? 15 : 19,
                  empty ? 30 : 5,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(right: width - 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          InkWell(
                            onTap: empty ? null : () => _month(false),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: fit(
                                        '${today.month} 月累计支出',
                                        colors.strong.copyWith(height: 1.6),
                                      ),
                                    ),
                                    if (!empty) ...[
                                      gap(4),
                                      const StudioIcon('right', size: 15),
                                    ],
                                  ],
                                ),
                                gap(5),
                                StudioAmount(
                                  summary.monthExpense,
                                  size: narrow ? 29 : 36,
                                ),
                              ],
                            ),
                          ),
                          InkWell(
                            onTap: empty ? null : _month,
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 36),
                              alignment: Alignment.centerLeft,
                              child: fit(
                                '${summary.recordedDays} 天 · ${summary.monthCount} 笔记录',
                                colors.small.copyWith(
                                  fontSize: 13,
                                  color: wallet
                                      ? const Color(0xff325d4c)
                                      : colors.muted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!empty) ...[
                      gap(compact ? 10 : 16),
                      Container(height: 1, color: const Color(0x280c4824)),
                      StudioBudget(
                        summary,
                        onTap: widget.onBudget,
                        inHero: true,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _empty() {
    final colors = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        colors == blueCoast ? _coast(empty: true) : _monthly(empty: true),
        gap(12),
        Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(colors.cardRadius),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 30),
            child: Column(
              children: [
                Text('这个账本还没有记录', style: colors.strong.copyWith(fontSize: 16)),
                gap(8),
                Text(
                  '记下今天的第一笔收支吧。',
                  style: colors.small.copyWith(fontSize: 13),
                ),
                gap(20),
                FilledButton.icon(
                  onPressed: () => openEntry(context, widget.store),
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.action,
                    foregroundColor: colors.onAction,
                    minimumSize: const Size(154, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        colors == weekendReceipt ? 9 : 28,
                      ),
                    ),
                  ),
                  icon: StudioIcon('add', color: colors.onAction),
                  label: const Text('记录第一笔'),
                ),
              ],
            ),
          ),
        ),
        gap(12),
        StudioBudget(summary, onTap: widget.onBudget),
      ],
    );
  }

  List<Widget> _group(int index) {
    final colors = context.palette;
    final dark = colors == midnightBeat;
    final (:date, :bills) = summary.week[index];
    final label = index == 6
        ? '今天'
        : index == 5
        ? '昨天'
        : '${date.month} 月 ${date.day} 日';
    final rows = bills.rows;
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 5, bottom: 1),
          child: InkWell(
            onTap: () => _day(date),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: MediaQuery.sizeOf(context).height < 708 ? 44 : 48,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: fit(
                            label,
                            colors.strong.copyWith(fontSize: 16),
                          ),
                        ),
                        if (index != 6 || dark) ...[
                          gap(7),
                          Text(
                            '周${'一二三四五六日'[date.weekday - 1]}',
                            style: colors.small.copyWith(fontSize: 13),
                          ),
                        ],
                      ],
                    ),
                  ),
                  gap(8),
                  Expanded(
                    child: fit(
                      '支出 ${context.displayMoney(bills.expense)}',
                      colors.strong.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      alignment: Alignment.centerRight,
                    ),
                  ),
                  gap(4),
                  const StudioIcon('right', size: 15),
                ],
              ),
            ),
          ),
        ),
      ),
      if (rows.isEmpty)
        SliverToBoxAdapter(
          child: Material(
            color: colors.surface,
            borderRadius: BorderRadius.circular(colors.cardRadius),
            child: Padding(
              padding: const EdgeInsets.only(top: 21, bottom: 9),
              child: Column(
                children: [
                  Text('当天还没有账单', style: colors.small.copyWith(fontSize: 13)),
                  TextButton(
                    onPressed: () =>
                        openEntry(context, widget.store, initialDate: date),
                    child: const Text('记一笔 ›'),
                  ),
                ],
              ),
            ),
          ),
        )
      else
        SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (_, i) {
            final tx = rows[i];
            final radius = Radius.circular(dark ? 0 : colors.cardRadius);
            return ClipRRect(
              key: ValueKey(tx.id),
              borderRadius: BorderRadius.vertical(
                top: i == 0 ? radius : Radius.zero,
                bottom: i == rows.length - 1 ? radius : Radius.zero,
              ),
              child: ColoredBox(
                color: dark ? colors.canvas : colors.surface,
                child: Column(
                  children: [
                    if (i != 0)
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: dark ? 3 : 15,
                        ),
                        child: Container(height: 1, color: colors.line),
                      ),
                    StudioBillRow(
                      store: widget.store,
                      tx: tx,
                      isOpen: opened == tx.id,
                      onChange: (open) =>
                          setState(() => opened = open ? tx.id : null),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final inset = studioInset(context);
    Widget block(Widget child) => SliverToBoxAdapter(child: child);
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(inset, 0, inset, 20),
          sliver: SliverMainAxisGroup(
            slivers: [
              block(_heading()),
              if (MediaQuery.sizeOf(context).height >= 708) block(gap(5)),
              if (summary.book.rows.isEmpty)
                block(_empty())
              else if (colors == weekendReceipt) ...[
                StudioReceipt(
                  summary: summary,
                  onDay: () => _day(today),
                  onMonth: _month,
                  onDetail: (tx) => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          DetailPage(store: widget.store, id: tx.id),
                    ),
                  ),
                ),
                block(_ribbon()),
                ..._group(5),
              ] else if (colors == midnightBeat) ...[
                block(
                  StudioWeek(
                    summary: summary,
                    selected: selected,
                    onSelect: _selectDay,
                    onBills: () => widget.onBills(
                      BillsQuery(
                        range: DateSpan(summary.week.first.date, today),
                        income: false,
                      ),
                    ),
                  ),
                ),
                block(gap(12)),
                block(_ribbon()),
                ..._group(selected),
              ] else ...[
                if (colors == blueCoast) ...[
                  block(_coast()),
                  block(gap(12)),
                  block(_coastBudget()),
                ] else ...[
                  block(_monthly()),
                  block(gap(12)),
                  block(
                    StudioRibbon(
                      ('本月收入', summary.monthIncome, () => _month(true)),
                      (
                        '本月结余',
                        summary.monthIncome - summary.monthExpense,
                        widget.onStats,
                      ),
                    ),
                  ),
                ],
                ..._group(6),
                ..._group(5),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
