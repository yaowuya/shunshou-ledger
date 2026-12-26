import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'bills.dart';
import 'dates.dart';
import 'entry.dart';
import 'filter.dart';
import 'ledger.dart';
import 'store.dart';
import 'ui.dart';

const _colors = [blue, orange, Color(0xff783da3), green];
const _labels = ['生活开支', '一日三餐', '金融家庭', '医疗其他'];
int _group(Category c) => switch (c.id) {
  'group1' || 'group3' => 0,
  'group0' => 1,
  'group4' || 'group8' => 2,
  _ => 3,
};

class Overview extends StatelessWidget {
  const Overview({
    super.key,
    required this.store,
    required this.onBills,
    required this.onAnalytics,
    required this.onSettings,
    required this.onBudget,
  });
  final LedgerStore store;
  final ValueChanged<BillsQuery> onBills;
  final void Function(int lens, int period) onAnalytics;
  final VoidCallback onSettings, onBudget;
  @override
  Widget build(BuildContext context) {
    final book = store.book;
    final now = DateTime.now();
    final month = monthToDate(now);
    final rows = const BillsQuery().apply(book);
    // Preserve complete daily totals even if the twelfth entry is mid-day.
    final recent = rows.length <= 12
        ? rows
        : rows.takeWhile((r) => !r.date.isBefore(day(rows[11].date))).toList();
    final current = rows.where((r) => month.contains(r.date)).toList();
    final year = DateSpan(DateTime(now.year), now);
    final annual = rows.where((r) => year.contains(r.date)).total(false);
    final spent = current.total(false);
    final remain = book.budget - spent;
    final buckets = List.filled(4, 0);
    for (final t in current.where((r) => !r.income)) {
      buckets[_group(book.parent(t))] += t.cents;
    }
    final compact = MediaQuery.sizeOf(context).width < 380;
    final days = current.map((r) => day(r.date)).toSet().length;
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
              bg: income ? mint : peach,
              color: income ? green : orange,
            ),
            gap(compact ? 6 : 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  fit(income ? '本月收入 ›' : '${now.year}年支出 ›', small),
                  gap(3),
                  fit(
                    money(income ? current.total(true) : annual),
                    figure(15, income ? green : orange),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    Widget legend(int i) {
      final parents = book
          .groups(false)
          .where((p) => _group(p) == i)
          .map((p) => p.id)
          .toSet();
      return InkWell(
        onTap: () => onBills(
          BillsQuery(
            income: false,
            range: month,
            parents: parents,
            label: _labels[i],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              CircleAvatar(radius: 4, backgroundColor: _colors[i]),
              gap(4),
              Expanded(child: fit(_labels[i], small.copyWith(color: ink))),
              gap(2),
              Text(
                '${spent == 0 ? 0 : (100 * buckets[i] / spent).round()}%',
                style: mono(muted, compact ? 10 : 12),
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
          painter: _Donut(buckets, spent),
          child: SizedBox.square(
            dimension: compact ? 56 : 68,
            child: Center(child: Text('${now.month}月', style: mono(ink))),
          ),
        ),
      ),
    );
    return BillList(
      store: store,
      rows: recent,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onSettings,
            borderRadius: BorderRadius.circular(12),
            child: Row(
              children: [
                const BadgeIcon(
                  Icons.account_balance_wallet_outlined,
                  color: white,
                  bg: ink,
                  size: 34,
                ),
                gap(10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.name,
                        style: strong.copyWith(
                          fontSize: 17,
                          letterSpacing: -.25,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const Text('今天也要好好生活呀 ✨', style: small),
                    ],
                  ),
                ),
                if (book.id == 'demo')
                  const Pill(
                    '示例账本',
                    height: 26,
                    horizontal: 9,
                    bg: mist,
                    fg: blue,
                  ),
                const Icon(Icons.chevron_right_rounded, size: 18, color: muted),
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
                          fit('${now.month}月累计支出 · 已认真记录 $days 天', small),
                          gap(4),
                          fit(money(spent), figure(32)),
                        ],
                      ),
                    ),
                    gap(6),
                    Pill(
                      '${current.length} 笔 ›',
                      height: 28,
                      horizontal: 10,
                      fg: blue,
                      onTap: () => onBills(BillsQuery(range: month)),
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
                  onTap: onBudget,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 11,
                  ),
                  radius: 16,
                  child: Column(
                    spacing: 7,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: fit(
                              '本月预算 ${money(book.budget, whole: true)}',
                              small,
                            ),
                          ),
                          gap(5),
                          Expanded(
                            child: fit(
                              '${remain < 0 ? '超出' : '剩余'} ${money(remain.abs())}',
                              small.copyWith(
                                color: remain < 0 ? orange : green,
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
                        backgroundColor: pale,
                        color: remain < 0 ? orange : blue,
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
          if (rows.isEmpty)
            Panel(
              child: Column(
                children: [
                  gap(8),
                  const BadgeIcon(Icons.receipt_long_outlined),
                  gap(12),
                  const Text('这个账本还没有记录', style: strong),
                  gap(6),
                  const Text('点下方「记一笔」，从今天开始吧', style: small),
                  gap(10),
                  Pill(
                    '记录第一笔',
                    fg: blue,
                    bg: mist,
                    onTap: () => openEntry(context, store),
                  ),
                  gap(8),
                ],
              ),
            ),
        ],
      ),
      footer: rows.length == recent.length
          ? null
          : TextButton(
              onPressed: () => onBills(const BillsQuery()),
              child: const Text('查看全部明细 ›'),
            ),
    );
  }
}

class _Donut extends CustomPainter {
  const _Donut(this.values, this.total);
  final List<int> values;
  final int total;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(7);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..color = pale;
    if (total == 0) {
      canvas.drawArc(rect, 0, math.pi * 2, false, paint);
      return;
    }
    double start = -math.pi / 2;
    for (final (i, v) in values.indexed) {
      if (v == 0) continue;
      final angle = v / total * math.pi * 2;
      final gap = total == v ? 0.0 : math.min(.065, angle * .22);
      canvas.drawArc(
        rect,
        start + gap / 2,
        angle - gap,
        false,
        paint..color = _colors[i],
      );
      start += angle;
    }
  }

  @override
  bool shouldRepaint(_Donut old) => old.values != values;
}
