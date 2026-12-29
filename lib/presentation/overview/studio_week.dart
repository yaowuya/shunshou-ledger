import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/overview_summary.dart';
import '../../domain/ledger.dart';
import '../shared/studio.dart';
import '../shared/ui.dart';

/// 柱图和每日列表共用相同的七个自然日，选择日期只改变下方流水。
class StudioWeek extends StatelessWidget {
  const StudioWeek({
    super.key,
    required this.summary,
    required this.selected,
    required this.onSelect,
    required this.onBills,
  });
  final OverviewSummary summary;
  final int selected;
  final ValueChanged<DateTime> onSelect;
  final VoidCallback onBills;

  String _weekday(DateTime date) => '一二三四五六日'[date.weekday - 1];
  String _date(DateTime date) =>
      '${date.month} 月 ${date.day} 日 · 周${_weekday(date)}';

  Future<void> _daily(BuildContext context) async {
    final colors = context.palette;
    final index = await sheet<int>(
      context,
      '近 7 天的支出',
      Builder(
        builder: (ctx) => Column(
          children: [
            for (final (i, entry) in summary.week.indexed)
              InkWell(
                onTap: () => Navigator.pop(ctx, i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: fit(
                          _date(entry.date),
                          colors.strong.copyWith(
                            color: i == selected ? colors.accent : colors.ink,
                          ),
                        ),
                      ),
                      gap(6),
                      Expanded(
                        flex: 2,
                        child: fit(
                          ctx.displayMoney(entry.bills.expense),
                          colors.figure(15),
                          alignment: Alignment.centerRight,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (context.mounted && index != null) onSelect(summary.week[index].date);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final hidden = context.amountsHidden;
    final compact = MediaQuery.sizeOf(context).height < 708;
    final days = summary.week;
    final expenses = [for (final d in days) d.bills.expense];
    final total = expenses.reduce((a, b) => a + b);
    final peak = expenses.reduce(math.max);
    // 三个等距区间，每格取整到十元。计算和标记定位都用分。
    final tick = math.max(1, (peak + 2999) ~/ 3000) * 1000;
    final height = compact ? 86.0 : 114.0;
    final axisWidth = (tick * 3 ~/ 100).toString().length > 5 ? 55.0 : 29.0;
    Widget bar(int index) {
      final date = days[index].date;
      final value = expenses[index];
      final active = selected == index;
      final highest = value > 0 && value == peak;
      final amount = context.displayMoney(value);
      final label = '${_date(date)}，支出 $amount';
      return Expanded(
        child: Semantics(
          button: true,
          selected: active,
          label: label,
          excludeSemantics: true,
          onTap: () => onSelect(date),
          child: Tooltip(
            message: label,
            child: InkWell(
              key: ValueKey('bar-${isoDay(date)}'),
              onTap: () => onSelect(date),
              child: Column(
                children: [
                  SizedBox(
                    height: height,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        widthFactor: .57,
                        child: Container(
                          height: hidden ? 0 : height * value / (3 * tick),
                          decoration: BoxDecoration(
                            color: highest
                                ? colors.accent
                                : active
                                ? const Color(0xffd0dec2)
                                : const Color(0xff767e6d),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 30,
                    child: Center(
                      child: Text(
                        index == 6 ? '今' : _weekday(date),
                        style: colors.small.copyWith(
                          color: active ? colors.accent : colors.muted,
                          fontWeight: active
                              ? FontWeight.w700
                              : FontWeight.normal,
                          decoration: active ? TextDecoration.underline : null,
                          decorationColor: colors.accent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(colors.cardRadius),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          compact ? 13 : 17,
          compact ? 13 : 17,
          compact ? 13 : 17,
          0,
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: onBills,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text('近 7 天支出', style: colors.strong),
                            ),
                            const StudioIcon('right', size: 16),
                          ],
                        ),
                        gap(5),
                        StudioAmount(
                          total,
                          size: MediaQuery.sizeOf(context).width < 356
                              ? 29
                              : 36,
                        ),
                      ],
                    ),
                  ),
                ),
                gap(8),
                Transform.rotate(
                  angle: .297,
                  child: Row(
                    spacing: 3,
                    children: [
                      for (final h in const <double>[
                        8,
                        16,
                        30,
                        14,
                        23,
                        38,
                        16,
                        8,
                      ])
                        Container(
                          height: h,
                          width: 4,
                          decoration: BoxDecoration(
                            color: colors.accent,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                ),
                gap(3),
              ],
            ),
            gap(compact ? 16 : 23),
            Stack(
              clipBehavior: Clip.none,
              children: [
                for (var i = 0; i <= 3; i++)
                  Positioned(
                    top: i * height / 3 - 9,
                    left: 0,
                    right: 0,
                    height: 18,
                    child: Row(
                      children: [
                        SizedBox(
                          width: hidden ? 29 : axisWidth,
                          child: fit(
                            hidden ? '—' : '${(3 - i) * tick ~/ 100}',
                            colors.small,
                            alignment: Alignment.centerRight,
                          ),
                        ),
                        gap(8),
                        Expanded(
                          child: Container(height: 1, color: colors.line),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.only(left: (hidden ? 29 : axisWidth) + 8),
                  child: Row(children: [for (var i = 0; i < 7; i++) bar(i)]),
                ),
              ],
            ),
            gap(compact ? 0 : 6),
            Row(
              children: [
                Expanded(
                  child: hidden
                      ? Text('金额已隐藏', style: colors.small)
                      : peak == 0
                      ? Text('近一周暂无支出', style: colors.small)
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text.rich(
                            TextSpan(
                              text:
                                  '最高 · 周${_weekday(days[expenses.indexOf(peak)].date)} ',
                              style: colors.small,
                              children: [
                                TextSpan(
                                  text: context.displayMoney(peak),
                                  style: colors.figure(13),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
                gap(8),
                InkWell(
                  onTap: () => _daily(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    child: Row(
                      children: [
                        Text('每日金额', style: colors.small),
                        gap(4),
                        StudioIcon('right', size: 13, color: colors.muted),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
