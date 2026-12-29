import 'package:flutter/material.dart';

import '../../domain/overview_summary.dart';
import 'studio.dart';
import 'ui.dart';

/// 隐藏金额时仅绘制轨道，不向读屏报告一个虚假的 0%。
class StudioMeter extends StatelessWidget {
  const StudioMeter({
    super.key,
    required this.fraction,
    required this.track,
    required this.fill,
    this.height = 7,
  });
  final double fraction, height;
  final Color track, fill;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(height);
    if (context.amountsHidden) {
      return Container(
        height: height,
        width: double.infinity,
        decoration: BoxDecoration(color: track, borderRadius: radius),
      );
    }
    return LinearProgressIndicator(
      minHeight: height,
      borderRadius: radius,
      value: fraction.clamp(0, 1),
      backgroundColor: track,
      color: fill,
    );
  }
}

/// 交互原型中的预算尺。金额与轨道都从同一次汇总读取，隐藏时不保留用量。
class StudioBudget extends StatelessWidget {
  const StudioBudget(
    this.summary, {
    super.key,
    required this.onTap,
    this.inHero = false,
  });
  final OverviewSummary summary;
  final VoidCallback onTap;
  final bool inHero;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final budget = summary.book.budget;
    final left = budget - summary.monthExpense;
    final mint = inHero && colors == mintSpace;
    final size = MediaQuery.sizeOf(context).width < 360 ? 12.0 : 13.0;
    final muted = mint
        ? const Color(0xff325d4c)
        : inHero && colors == blueCoast
        ? const Color(0xff37516e)
        : colors.muted;
    final status = left < 0 ? colors.expense : colors.accent;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: budget == 0
            ? Row(
                children: [
                  StudioIcon('wallet', size: 18, color: colors.accent),
                  gap(8),
                  Expanded(
                    child: Text(
                      '设置月度预算',
                      style: colors.strong.copyWith(color: colors.accent),
                    ),
                  ),
                  StudioIcon('right', size: 16, color: colors.accent),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 3,
                    children: [
                      Text.rich(
                        TextSpan(
                          text: '本月预算 ',
                          children: [
                            TextSpan(
                              text: context.displayMoney(budget),
                              style: colors.figure(size, muted),
                            ),
                          ],
                        ),
                        style: TextStyle(fontSize: size, color: muted),
                      ),
                      Text.rich(
                        TextSpan(
                          text: '${left < 0 ? '超出' : '剩余'} ',
                          children: [
                            TextSpan(
                              text: context.displayMoney(left.abs()),
                              style: colors.figure(size, status),
                            ),
                          ],
                        ),
                        style: TextStyle(
                          fontSize: size,
                          color: status,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  gap(10),
                  StudioMeter(
                    fraction: summary.monthExpense / budget,
                    track: mint
                        ? const Color(0xffa3dfc3)
                        : inHero
                        ? colors.line
                        : colors.mist,
                    fill: mint && left >= 0 ? const Color(0xff13734d) : status,
                  ),
                ],
              ),
      ),
    );
  }
}

/// 并排的两项分别可点，窄屏时只缩小金额，不截掉小数。
class StudioRibbon extends StatelessWidget {
  const StudioRibbon(this.first, this.second, {super.key});
  final (String, int?, VoidCallback) first, second;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final framed = colors == midnightBeat || colors == weekendReceipt;
    final line = colors == weekendReceipt
        ? const Color(0xffcac7bb)
        : colors.line;
    final small = MediaQuery.sizeOf(context).width < 360;
    final compact = MediaQuery.sizeOf(context).height < 708;
    Widget cell((String, int?, VoidCallback) data) {
      final (label, amount, open) = data;
      final fg = label == '本月收入' && colors != midnightBeat
          ? colors.income
          : colors.ink;
      return Expanded(
        child: InkWell(
          onTap: open,
          child: Container(
            constraints: BoxConstraints(minHeight: compact ? 68 : 83),
            padding: EdgeInsets.symmetric(
              vertical: compact ? 10 : 14,
              horizontal: small ? 11 : 16,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        style: colors.small.copyWith(fontSize: 13),
                      ),
                    ),
                    gap(3),
                    StudioIcon('right', size: 14, color: colors.muted),
                  ],
                ),
                gap(compact ? 3 : 6),
                if (amount == null)
                  Text('未设置', style: colors.strong)
                else
                  fit(
                    context.displayMoney(amount),
                    colors.figure(small ? 15 : 18, fg),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: framed ? colors.canvas : colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(colors.cardRadius),
        side: framed ? BorderSide(color: line) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          cell(first),
          Container(width: 1, height: compact ? 40 : 50, color: line),
          cell(second),
        ],
      ),
    );
  }
}
