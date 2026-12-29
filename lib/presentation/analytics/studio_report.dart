import 'package:flutter/material.dart';

import '../../domain/filter.dart';
import '../../domain/ledger.dart';
import '../../domain/overview_summary.dart';
import '../shared/studio.dart';
import '../shared/studio_finance.dart';
import '../shared/ui.dart';

/// 与概览使用相同的四组归类及时间边界，完整的多期间分析仍由 AnalyticsPage 提供。
class StudioReport extends StatefulWidget {
  const StudioReport({
    super.key,
    required this.book,
    required this.onBills,
    required this.onBudget,
    required this.onBack,
    required this.onMore,
  });
  final Book book;
  final ValueChanged<BillsQuery> onBills;
  final VoidCallback onBudget, onBack, onMore;

  @override
  State<StudioReport> createState() => _StudioReportState();
}

class _StudioReportState extends State<StudioReport> {
  OverviewSummary? _cached;
  @override
  Widget build(BuildContext context) {
    final today = day(DateTime.now());
    if (_cached?.book != widget.book || _cached?.asOf != today) {
      _cached = OverviewSummary(widget.book, today);
    }
    final summary = _cached!;
    final colors = context.palette;
    final hidden = context.amountsHidden;
    final total = summary.monthExpense;
    void month({bool? income}) => widget.onBills(
      BillsQuery(currentMonth: true, range: summary.month, income: income),
    );

    Widget distribution(int index) {
      final cents = summary.buckets[index];
      final share = cents / total;
      return InkWell(
        onTap: () => widget.onBills(summary.bucketQuery(index)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          OverviewSummary.bucketLabels[index],
                          style: colors.strong,
                        ),
                        Text(
                          hidden ? '—' : '${(share * 100).toStringAsFixed(1)}%',
                          style: colors.small,
                        ),
                      ],
                    ),
                  ),
                  gap(6),
                  Expanded(
                    child: fit(
                      context.displayMoney(cents),
                      colors.figure(15),
                      alignment: Alignment.centerRight,
                    ),
                  ),
                  const StudioIcon('right', size: 14),
                ],
              ),
              gap(8),
              StudioMeter(
                height: 6,
                fraction: share,
                fill: colors.accent,
                track: colors.mist,
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        studioInset(context),
        0,
        studioInset(context),
        18,
      ),
      children: [
        StudioHeader('统计分析', onBack: widget.onBack),
        gap(5),
        Material(
          color: colors.heroColor,
          borderRadius: BorderRadius.circular(colors.cardRadius),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${today.month} 月支出 · ${summary.recordedDays} 个记账日',
                  style: colors.strong,
                ),
                gap(5),
                StudioAmount(total),
                gap(8),
                StudioBudget(summary, onTap: widget.onBudget, inHero: true),
              ],
            ),
          ),
        ),
        gap(12),
        StudioRibbon(
          ('本月收入', summary.monthIncome, () => month(income: true)),
          ('本月结余', summary.monthIncome - total, () => month()),
        ),
        gap(5),
        Row(
          children: [
            Expanded(
              child: Text('支出结构', style: colors.strong.copyWith(fontSize: 16)),
            ),
            TextButton(
              onPressed: () => month(income: false),
              child: Text(
                '查看明细 ›',
                style: colors.small.copyWith(fontSize: 13, color: colors.ink),
              ),
            ),
          ],
        ),
        Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(colors.cardRadius),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: total == 0
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('本月暂无支出'),
                  )
                : Column(
                    children: [
                      for (final i in summary.bucketOrder) distribution(i),
                    ],
                  ),
          ),
        ),
        gap(10),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => widget.onBills(
                  BillsQuery(
                    income: false,
                    range: DateSpan(DateTime(today.year), today),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: fit(
                          '${today.year} 年支出',
                          colors.strong.copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                      gap(6),
                      Expanded(
                        flex: 2,
                        child: fit(
                          context.displayMoney(summary.annualExpense),
                          colors.figure(15),
                          alignment: Alignment.centerRight,
                        ),
                      ),
                      const StudioIcon('right', size: 15),
                    ],
                  ),
                ),
              ),
            ),
            gap(8),
            Container(height: 20, width: 1, color: colors.line),
            TextButton(onPressed: widget.onMore, child: const Text('详细统计')),
          ],
        ),
      ],
    );
  }
}
