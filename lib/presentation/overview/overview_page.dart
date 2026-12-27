import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../bills/bills_page.dart';
import '../entry/entry_page.dart';
import '../../domain/filter.dart';
import '../../domain/ledger.dart';
import '../../domain/overview_summary.dart';
import '../../application/ledger_store.dart';
import '../shared/ui.dart';

const _labels = ['生活开支', '一日三餐', '金融家庭', '医疗其他'];

class Overview extends StatefulWidget {
  const Overview({
    super.key,
    this.lastRefresh,
    required this.store,
    required this.onBills,
    required this.onAnalytics,
    required this.onSettings,
    required this.onBudget,
  });
  final DateTime? lastRefresh;
  final LedgerStore store;
  final ValueChanged<BillsQuery> onBills;
  final void Function(int lens, int period) onAnalytics;
  final VoidCallback onSettings, onBudget;

  @override
  State<Overview> createState() => _OverviewState();
}

class _OverviewState extends State<Overview> {
  OverviewSummary? _summary;

  @override
  void didUpdateWidget(Overview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lastRefresh != widget.lastRefresh) _summary = null;
  }

  Widget _emptyBook(BuildContext context) {
    final colors = context.palette;
    final title = Text('这个账本还没有记录', style: colors.strong);
    final start = Pill(
      '记录第一笔',
      fg: colors.accent,
      bg: colors.mist,
      onTap: () => openEntry(context, widget.store),
    );
    if (MediaQuery.sizeOf(context).height < 710) {
      return Panel(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(child: title),
            gap(8),
            start,
          ],
        ),
      );
    }
    return Panel(
      child: Column(
        children: [
          gap(8),
          const BadgeIcon(Icons.receipt_long_outlined),
          gap(12),
          title,
          gap(6),
          Text('点下方「记一笔」，从今天开始吧', style: colors.small),
          gap(10),
          start,
          gap(8),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final store = widget.store;
    final book = store.book;
    final now = day(DateTime.now());
    if (_summary?.book != book || _summary?.asOf != now) {
      _summary = OverviewSummary(book, now);
    }
    final summary = _summary!;
    final month = summary.month;
    final spent = summary.monthExpense;
    final remain = book.budget - spent;
    final buckets = summary.buckets;
    final compact = MediaQuery.sizeOf(context).width < 380;
    final onAnalytics = widget.onAnalytics;
    final onBills = widget.onBills;
    Widget stat(bool income) => Expanded(
      child: Panel(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 12,
          vertical: 13,
        ),
        radius: 16,
        onTap: () => onAnalytics(income ? 2 : 0, income ? 0 : 2),
        child: Row(
          children: [
            BadgeIcon(
              income
                  ? Icons.arrow_downward_rounded
                  : Icons.arrow_upward_rounded,
              size: compact ? 28 : 36,
              bg: income ? colors.mint : colors.peach,
              color: income ? colors.income : colors.expense,
            ),
            gap(compact ? 6 : 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  fit(income ? '本月收入 ›' : '${now.year}年支出 ›', colors.small),
                  gap(3),
                  fit(
                    money(income ? summary.monthIncome : summary.annualExpense),
                    colors.figure(15, income ? colors.income : colors.expense),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    Widget legend(int position) {
      final i = summary.bucketOrder[position];
      final parents = summary.parentsFor(i);
      return InkWell(
        onTap: () => onBills(
          BillsQuery(
            income: false,
            range: month,
            currentMonth: true,
            parents: parents,
            label: i == 0 && parents.length > 1 ? '生活＋购物' : _labels[i],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              CircleAvatar(radius: 4, backgroundColor: colors.chart[i]),
              gap(4),
              Expanded(
                child: fit(
                  _labels[i],
                  colors.small.copyWith(color: colors.ink),
                ),
              ),
              gap(2),
              Text(
                '${spent == 0 ? 0 : (100 * buckets[i] / spent).round()}%',
                style: colors.mono(colors.muted, compact ? 10 : 12),
              ),
            ],
          ),
        ),
      );
    }

    final ring = Semantics(
      label: '查看支出结构统计',
      button: true,
      child: InkWell(
        onTap: () => onAnalytics(0, 0),
        customBorder: const CircleBorder(),
        child: CustomPaint(
          painter: _Donut(summary, colors),
          child: SizedBox.square(
            dimension: compact ? 56 : 68,
            child: Center(
              child: Text('${now.month}月', style: colors.mono(colors.ink)),
            ),
          ),
        ),
      ),
    );
    return BillList(
      store: store,
      result: summary.recent,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: widget.onSettings,
            borderRadius: BorderRadius.circular(12),
            child: Row(
              children: [
                BadgeIcon(
                  Icons.account_balance_wallet_outlined,
                  color: colors.onAction,
                  bg: colors.action,
                  size: 34,
                ),
                gap(10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.name,
                        style: colors.strong.copyWith(
                          fontSize: 17,
                          letterSpacing: -.25,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text('今天也要好好生活呀 ✨', style: colors.small),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: colors.muted,
                ),
              ],
            ),
          ),
          gap(20),
          Panel(
            hero: true,
            radius: 26,
            padding: EdgeInsets.all(compact ? 13 : 19),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          fit(
                            '${now.month}月累计支出 · 已认真记录 ${summary.recordedDays} 天',
                            colors.small,
                          ),
                          gap(4),
                          fit(money(spent), colors.figure(32)),
                        ],
                      ),
                    ),
                    gap(6),
                    Pill(
                      '${summary.monthCount} 笔 ›',
                      height: 28,
                      horizontal: 10,
                      fg: colors.accent,
                      onTap: () =>
                          onBills(BillsQuery(range: month, currentMonth: true)),
                    ),
                  ],
                ),
                Panel(
                  radius: 16,
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 8 : 13,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      ring,
                      gap(compact ? 8 : 14),
                      Expanded(
                        child: Column(
                          children: [
                            for (int i = 0; i < 4; i += 2)
                              Row(
                                children: [
                                  Expanded(child: legend(i)),
                                  gap(compact ? 6 : 12),
                                  Expanded(child: legend(i + 1)),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Row(spacing: 10, children: [stat(true), stat(false)]),
                Panel(
                  onTap: widget.onBudget,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 11,
                  ),
                  radius: 16,
                  child: book.budget == 0
                      ? Row(
                          children: [
                            Icon(
                              Icons.pie_chart_outline_rounded,
                              size: 18,
                              color: colors.accent,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '设置月度预算',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: colors.accent,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: colors.muted,
                            ),
                          ],
                        )
                      : Column(
                          spacing: 7,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: fit(
                                    '本月预算 ${money(book.budget, whole: true)}',
                                    colors.small,
                                  ),
                                ),
                                gap(5),
                                Expanded(
                                  child: fit(
                                    '${remain < 0 ? '超出' : '剩余'} ${money(remain.abs())}',
                                    colors.small.copyWith(
                                      color: remain < 0
                                          ? colors.expense
                                          : colors.income,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    alignment: Alignment.centerRight,
                                  ),
                                ),
                              ],
                            ),
                            LinearProgressIndicator(
                              borderRadius: BorderRadius.circular(8),
                              minHeight: 8,
                              backgroundColor: colors.pale,
                              color: remain < 0
                                  ? colors.expense
                                  : colors.progress,
                              value: (spent / book.budget).clamp(0, 1),
                              semanticsLabel: '预算已用',
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
          gap(20),
          if (book.rows.isEmpty) _emptyBook(context),
        ],
      ),
      footer: book.rows.length == summary.recent.rows.length
          ? null
          : TextButton(
              onPressed: () => onBills(const BillsQuery()),
              child: const Text('查看全部明细 ›'),
            ),
    );
  }
}

class _Donut extends CustomPainter {
  const _Donut(this.summary, this.colors);
  final LedgerPalette colors;
  final OverviewSummary summary;
  @override
  void paint(Canvas canvas, Size size) {
    final total = summary.monthExpense;
    final rect = (Offset.zero & size).deflate(7);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..color = colors.pale;
    if (total == 0) {
      canvas.drawArc(rect, 0, math.pi * 2, false, paint);
      return;
    }
    double start = -math.pi / 2;
    for (final i in summary.bucketOrder) {
      final v = summary.buckets[i];
      if (v == 0) continue;
      final angle = v / total * math.pi * 2;
      final gap = total == v ? 0.0 : math.min(.065, angle * .22);
      canvas.drawArc(
        rect,
        start + gap / 2,
        angle - gap,
        false,
        paint..color = colors.chart[i],
      );
      start += angle;
    }
  }

  @override
  bool shouldRepaint(_Donut old) =>
      old.summary != summary || old.colors != colors;
}
