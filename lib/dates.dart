import 'package:flutter/material.dart';

import 'ledger.dart';
import 'ui.dart';

DateTime daysAgo(int ago) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day - ago);
}

DateSpan monthToDate(DateTime d) => DateSpan(DateTime(d.year, d.month), d);

Future<DateTime?> chooseDay(BuildContext context, DateTime current) async {
  final result = await sheet<DateSpan>(
    context,
    '选择日期',
    _Calendar(single: true, initial: DateSpan(current, current)),
  );
  return result?.start;
}

Future<DateSpan?> chooseSpan(
  BuildContext context, {
  DateSpan? initial,
  bool months = false,
}) => sheet<DateSpan>(
  context,
  months ? '自定义统计范围' : '选择日期范围',
  _Calendar(initial: initial, months: months),
);

class _Calendar extends StatefulWidget {
  const _Calendar({this.single = false, this.months = false, this.initial});
  final bool single, months;
  final DateSpan? initial;
  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  late bool months =
      widget.months &&
      (widget.initial == null ||
          (widget.initial!.start.day == 1 &&
              DateTime(
                    widget.initial!.end.year,
                    widget.initial!.end.month + 1,
                    0,
                  ) ==
                  widget.initial!.end));
  late DateTime cursor = widget.initial?.start ?? DateTime.now();
  late DateTime? start = widget.initial?.start, end = widget.initial?.end;
  void select(DateTime d) {
    if (widget.single) {
      Navigator.pop(context, DateSpan(d, d));
      return;
    }
    setState(() {
      if (start == null || end != null) {
        start = d;
        end = null;
      } else if (d.isBefore(start!)) {
        end = start;
        start = d;
      } else {
        end = d;
      }
    });
  }

  void shift(int n) {
    final next = months
        ? DateTime(cursor.year + n, cursor.month)
        : DateTime(cursor.year, cursor.month + n);
    if (next.year >= 1900 && next.year <= 2100) setState(() => cursor = next);
  }

  String format(DateTime? date) => date == null
      ? '请选择'
      : months
      ? '${date.year}年${date.month}月'
      : isoDay(date);
  @override
  Widget build(BuildContext context) {
    final today = daysAgo(0);
    final first = DateTime(cursor.year, cursor.month).weekday % 7;
    final count = DateTime(cursor.year, cursor.month + 1, 0).day;
    final unit = months ? '月份' : '日期';
    Widget cell(DateTime date, String label) {
      bool matches(DateTime? target) =>
          target != null &&
          date.year == target.year &&
          date.month == target.month &&
          (months || target.day == date.day);
      final chosen = matches(start) || matches(end);
      final between =
          start != null &&
          end != null &&
          date.isAfter(start!) &&
          date.isBefore(end!);
      return Semantics(
        selected: chosen,
        label: format(date),
        child: InkWell(
          onTap: () => select(date),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: chosen
                  ? ink
                  : between
                  ? mist
                  : matches(today)
                  ? pale
                  : null,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              label,
              style: strong.copyWith(
                color: chosen
                    ? white
                    : between || matches(today)
                    ? blue
                    : ink,
                fontSize: 13,
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.months) ...[
          Segments(const ['按月份范围', '按日期范围'], months ? 0 : 1, (index) {
            if (months != (index == 0)) {
              setState(() {
                months = index == 0;
                start = null;
                end = null;
              });
            }
          }),
          gap(14),
        ],
        if (widget.single)
          Strip([
            for (final (n, label) in ['今天', '昨天', '前天', '上周日'].indexed)
              Pill(
                label,
                active: start == daysAgo(n == 3 ? today.weekday : n),
                onTap: () => select(daysAgo(n == 3 ? today.weekday : n)),
              ),
          ])
        else
          Panel(
            color: canvas,
            radius: 16,
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final first in [true, false]) ...[
                  if (!first)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Icon(Icons.arrow_forward, size: 18, color: muted),
                    ),
                  Expanded(
                    child: Column(
                      children: [
                        Text('${first ? '开始' : '结束'}$unit', style: small),
                        gap(3),
                        fit(
                          format(first ? start : end),
                          strong,
                          alignment: Alignment.center,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: months ? '上一年' : '上个月',
              onPressed: () => shift(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Text(
              '${cursor.year}年${months ? '' : ' ${cursor.month}月'}',
              style: strong,
            ),
            IconButton(
              tooltip: months ? '下一年' : '下个月',
              onPressed: () => shift(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        if (!months)
          Row(
            children: [
              for (final char in '日一二三四五六'.split(''))
                Expanded(
                  child: Center(child: Text(char, style: small)),
                ),
            ],
          ),
        gap(6),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          mainAxisExtent: months ? 48 : 38,
          crossAxisCount: months ? 3 : 7,
          children: [
            if (months)
              for (int m = 1; m <= 12; m++)
                cell(DateTime(cursor.year, m), '$m月')
            else ...[
              for (int i = 0; i < first; i++) const SizedBox(),
              for (int d = 1; d <= count; d++)
                cell(DateTime(cursor.year, cursor.month, d), '$d'),
            ],
          ],
        ),
        gap(12),
        if (widget.single)
          TextButton(onPressed: () => select(today), child: const Text('回到今天'))
        else
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => setState(() {
                    start = null;
                    end = null;
                  }),
                  child: const Text('清空'),
                ),
              ),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: start == null
                      ? null
                      : () {
                          final a = start!, b = end ?? a;
                          Navigator.pop(
                            context,
                            months
                                ? DateSpan(
                                    DateTime(a.year, a.month),
                                    DateTime(b.year, b.month + 1, 0),
                                  )
                                : DateSpan(a, b),
                          );
                        },
                  child: const Text('确认范围'),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
