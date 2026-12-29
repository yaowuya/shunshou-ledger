import 'package:flutter/material.dart';

import '../../domain/ledger.dart';
import '../../domain/overview_summary.dart';
import '../shared/studio.dart';
import '../shared/ui.dart';

/// 一行一笔，和概览共用滚动视口。笔数很多时只创建可见区域附近的行。
class StudioReceipt extends StatelessWidget {
  const StudioReceipt({
    super.key,
    required this.summary,
    required this.onDay,
    required this.onMonth,
    required this.onDetail,
  });
  final OverviewSummary summary;
  final VoidCallback onDay, onMonth;
  final ValueChanged<Tx> onDetail;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final narrow = MediaQuery.sizeOf(context).width < 356;
    final compact = MediaQuery.sizeOf(context).height < 708;
    final inset = narrow ? 16.0 : 21.0;
    final today = summary.asOf;
    final bills = summary.week.last.bills;
    final rows = bills.rows;
    Widget edge(bool top) => CustomPaint(
      size: const Size(double.infinity, 7),
      painter: _PaperEdge(colors.surface, top),
    );
    Widget rule() => Container(height: 1, color: colors.ink);
    Widget paper(Widget child) => Material(
      color: colors.surface,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: inset),
        child: child,
      ),
    );
    Widget line(Tx tx, int index) {
      final category = summary.book.cat(tx.categoryId).name;
      final value = context.displayMoney(
        tx.income ? tx.cents : -tx.cents,
        signed: tx.income,
      );
      return paper(
        Column(
          children: [
            if (index != 0)
              CustomPaint(
                size: const Size(double.infinity, 1),
                painter: _DottedLine(colors.line),
              ),
            InkWell(
              onTap: () => onDetail(tx),
              child: Container(
                constraints: BoxConstraints(minHeight: compact ? 55 : 62),
                padding: EdgeInsets.symmetric(vertical: compact ? 7 : 9),
                child: Row(
                  spacing: narrow ? 8 : 12,
                  children: [
                    Text(
                      clock(tx.date),
                      style: colors.small.copyWith(fontSize: 13),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tx.note.isEmpty ? category : tx.note,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: colors.strong,
                          ),
                          gap(3),
                          Text(
                            category,
                            style: colors.small,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * .34,
                      ),
                      child: fit(
                        value,
                        colors.figure(
                          narrow ? 14 : 16,
                          tx.income ? colors.income : colors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              edge(true),
              paper(
                Column(
                  children: [
                    gap(compact ? 12 : 17),
                    Row(
                      children: [
                        Expanded(
                          child: fit(
                            '今日小票',
                            colors.strong.copyWith(
                              fontSize: 24,
                              letterSpacing: .72,
                            ),
                          ),
                        ),
                        gap(6),
                        Transform.rotate(
                          angle: -.14,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: colors.accent,
                                width: 2,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '顺手记',
                              style: colors.strong.copyWith(
                                color: colors.accent,
                                letterSpacing: 1.1,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    gap(10),
                    Row(
                      children: [
                        Expanded(
                          child: fit(
                            '${isoDay(today).replaceAll('-', '.')}　周${'一二三四五六日'[today.weekday - 1]}',
                            colors.small.copyWith(fontSize: 13),
                          ),
                        ),
                        gap(6),
                        Text(
                          '共 ${rows.length} 笔',
                          style: colors.small.copyWith(fontSize: 13),
                        ),
                      ],
                    ),
                    gap(compact ? 9 : 14),
                    rule(),
                    gap(5),
                    if (rows.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 19),
                        child: Text('今天还没有记录', style: colors.small),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (_, i) => line(rows[i], i),
        ),
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              paper(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    gap(5),
                    if (bills.income > 0) ...[
                      fit(
                        '今日收入 ${context.displayMoney(bills.income)}',
                        colors.strong.copyWith(color: colors.income),
                      ),
                      gap(10),
                    ],
                    rule(),
                    InkWell(
                      onTap: onDay,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: compact ? 10 : 15,
                        ),
                        child: Row(
                          children: [
                            Text(
                              '支出合计',
                              style: colors.strong.copyWith(fontSize: 16),
                            ),
                            gap(8),
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: StudioAmount(
                                  bills.expense,
                                  size: 28,
                                  color: colors.accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Material(
                color: colors.surface,
                child: InkWell(
                  onTap: onMonth,
                  child: Column(
                    children: [
                      CustomPaint(
                        size: const Size(double.infinity, 2),
                        painter: _DottedLine(
                          const Color(0xffa3a29a),
                          notch: colors.canvas,
                        ),
                      ),
                      gap(15),
                      FractionallySizedBox(
                        widthFactor: .75,
                        child: CustomPaint(
                          size: const Size(double.infinity, 28),
                          painter: _Barcode(
                            '${today.month}${two(today.day)}${context.amountsHidden ? 0 : bills.expense}',
                            colors.ink,
                          ),
                        ),
                      ),
                      gap(7),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: fit(
                              '查看本月 ${summary.monthCount} 笔明细',
                              colors.small,
                            ),
                          ),
                          StudioIcon('right', size: 14, color: colors.muted),
                        ],
                      ),
                      gap(15),
                    ],
                  ),
                ),
              ),
              edge(false),
              gap(15),
            ],
          ),
        ),
      ],
    );
  }
}

class _PaperEdge extends CustomPainter {
  _PaperEdge(this.paper, this.top);
  final Color paper;
  final bool top;
  @override
  void paint(Canvas canvas, Size size) {
    final y = top ? size.height : 0.0;
    final count = (size.width / 15).round();
    final step = size.width / count;
    final path = Path()..moveTo(0, y);
    for (var i = 0; i < count; i++) {
      path
        ..lineTo(i * step, size.height - y)
        ..lineTo((i + .5) * step, y)
        ..lineTo((i + 1) * step, size.height - y);
    }
    path
      ..lineTo(size.width, y)
      ..close();
    canvas.drawPath(path, Paint()..color = paper);
  }

  @override
  bool shouldRepaint(_PaperEdge old) => old.paper != paper || old.top != top;
}

class _DottedLine extends CustomPainter {
  _DottedLine(this.color, {this.notch});
  final Color color;
  final Color? notch;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final y = size.height / 2;
    for (double x = 0; x < size.width; x += size.height * 2) {
      canvas.drawCircle(Offset(x, y), y, paint);
    }
    if (notch != null) {
      paint.color = notch!;
      for (final x in [0.0, size.width]) {
        canvas.drawCircle(Offset(x, y), 12, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DottedLine old) =>
      old.color != color || old.notch != notch;
}

/// 原稿的装饰图案，仅有条纹，没有支付或扫描功能。
class _Barcode extends CustomPainter {
  _Barcode(this.digits, this.color);
  final String digits;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    var x = 0.0;
    for (var i = 0; i < 84; i++) {
      final digit = digits.codeUnitAt(i % digits.length) - 48;
      final width = 1 + ((digit + i * 3) % 5) * .54;
      path.addRect(Rect.fromLTWH(x, 0, width, size.height));
      x += width + 1 + (digit + i) % 3;
    }
    canvas.save();
    canvas.scale(size.width / x, 1);
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Barcode old) =>
      old.digits != digits || old.color != color;
}
