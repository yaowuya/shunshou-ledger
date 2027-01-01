import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/ledger.dart';
import '../../domain/report.dart';
import '../shared/studio.dart';
import '../shared/ui.dart';

/// 按图表最大值计算整洁坐标轴刻度，笔数轴强制整数。
({double top, List<double> ticks}) chartTicks(
  double maxVal, {
  int targetCount = 4,
  bool integerOnly = false,
}) {
  if (maxVal <= 0) {
    final step = integerOnly ? 1.0 : 25.0;
    return (top: step * 4, ticks: [0, step, step * 2, step * 3, step * 4]);
  }
  final rawStep = maxVal / targetCount;
  final pow10 = math
      .pow(10, (math.log(rawStep) / math.ln10).floor())
      .toDouble();
  final frac = rawStep / pow10;
  final double niceFrac;
  if (frac <= 1) {
    niceFrac = 1;
  } else if (frac <= 2) {
    niceFrac = 2;
  } else if (frac <= 2.5 && (!integerOnly || pow10 >= 10)) {
    niceFrac = 2.5;
  } else if (frac <= 5) {
    niceFrac = 5;
  } else {
    niceFrac = 10;
  }
  var step = niceFrac * pow10;
  if (integerOnly) {
    step = math.max(1, step.ceil()).toDouble();
  } else if (step < 0.01) {
    step = 0.01;
  }
  final count = math.max(2, (maxVal / step).ceil());
  final top = (step * count * 100).round() / 100;
  return (
    top: top,
    ticks: [for (var i = 0; i <= count; i++) (step * i * 100).round() / 100],
  );
}

/// 同一坐标轴保持统一风格：达到一万时全部用 k，小数刻度保留至多两位有效小数。
String formatAxisTick(double val, {bool compact = false}) {
  if (val == 0) return '0';
  if (compact) {
    final k = val / 1000;
    final text = k == k.roundToDouble()
        ? k.toStringAsFixed(0)
        : k.toStringAsFixed(1);
    return '${text}k';
  }
  if ((val - val.roundToDouble()).abs() >= 1e-6) {
    return val.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }
  final rounded = val.round();
  return rounded.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
}

String _compactYuan(int cents) {
  final yuan = cents / 100;
  if (yuan.abs() >= 10000) {
    final w = yuan / 10000;
    return '¥${w == w.roundToDouble() ? w.toStringAsFixed(0) : w.toStringAsFixed(1)}万';
  }
  if (yuan.abs() >= 1000) {
    final k = yuan / 1000;
    return '¥${k == k.roundToDouble() ? k.toStringAsFixed(0) : k.toStringAsFixed(1)}k';
  }
  return '¥${yuan.round()}';
}

String _shareText(int part, int total) {
  if (total == 0) return '0%';
  final p = part * 100 / total;
  if (p > 0 && p < 0.1) return '<0.1%';
  if (part < total && p > 99.9) return '>99.9%';
  return '${p.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}%';
}

/// 单色蓝分位色阶（浅色由浅到深，深色由深到浅），已校验每档文字对比度 >= 4.5:1。
Color sequentialBlue(LedgerPalette colors, int level) {
  if (level <= 0) return colors.pale;
  const light = [
    Color(0xffcce3fd),
    Color(0xff9dc8f7),
    Color(0xff6aabf1),
    Color(0xff338ced),
    Color(0xff1757ac),
    Color(0xff0e3d7e),
  ];
  const dark = [
    Color(0xff1e385b),
    Color(0xff1d5292),
    Color(0xff257de0),
    Color(0xff519ced),
    Color(0xff84b9f3),
    Color(0xffcce3fd),
  ];
  final list = colors.brightness == Brightness.dark ? dark : light;
  return list[(level - 1).clamp(0, list.length - 1)];
}

Color heatmapInk(LedgerPalette colors, int level) {
  if (level <= 0) return colors.ink;
  if (colors.brightness == Brightness.dark) {
    return level >= 3 ? const Color(0xff111315) : const Color(0xfff0f4f9);
  }
  return level >= 5 ? Colors.white : const Color(0xff111315);
}

void _drawDashedLine(
  Canvas canvas,
  Offset start,
  Offset end,
  Paint paint, {
  double dash = 5,
  double gapLen = 4,
}) {
  final dx = end.dx - start.dx;
  final dy = end.dy - start.dy;
  final dist = math.sqrt(dx * dx + dy * dy);
  if (dist <= 0) return;
  final ux = dx / dist;
  final uy = dy / dist;
  var pos = 0.0;
  while (pos < dist) {
    final segEnd = math.min(dist, pos + dash);
    canvas.drawLine(
      Offset(start.dx + ux * pos, start.dy + uy * pos),
      Offset(start.dx + ux * segEnd, start.dy + uy * segEnd),
      paint,
    );
    pos += dash + gapLen;
  }
}

bool _sameList<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

double _chartTextScale(BuildContext context) =>
    MediaQuery.textScalerOf(context)
        .clamp(minScaleFactor: 1.0, maxScaleFactor: 1.35)
        .scale(10) /
    10;

double _measureWidth(String text, TextStyle style, double textScale) {
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.linear(textScale),
    maxLines: 1,
  )..layout();
  final w = tp.width;
  tp.dispose();
  return w;
}

double _calcPadL(
  List<double> ticks,
  bool isCount,
  bool compact,
  LedgerPalette colors,
  double textScale, {
  double minPad = 36,
  double maxPad = 62,
}) {
  var widest = 0.0;
  final style = colors.mono(colors.muted, 9.5);
  for (final tk in ticks) {
    final lbl = isCount
        ? '${tk.round()}'
        : formatAxisTick(tk, compact: compact);
    widest = math.max(widest, _measureWidth(lbl, style, textScale));
  }
  return (widest + 10).clamp(minPad, maxPad).toDouble();
}

void _paintText(
  Canvas canvas,
  String text,
  Offset anchor,
  TextStyle style, {
  TextAlign align = TextAlign.left,
  double? maxWidth,
  String? ellipsis,
  bool scaleDown = false,
  double textScale = 1.0,
}) {
  final tp =
      TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.linear(textScale),
        textAlign: align,
        maxLines: 1,
        ellipsis: scaleDown ? null : ellipsis,
      )..layout(
        maxWidth: scaleDown ? double.infinity : (maxWidth ?? double.infinity),
      );
  final factor =
      scaleDown && maxWidth != null && tp.width > maxWidth && maxWidth > 0
      ? maxWidth / tp.width
      : 1.0;
  final drawnW = tp.width * factor;
  final drawnH = tp.height * factor;
  final dx = switch (align) {
    TextAlign.center => anchor.dx - drawnW / 2,
    TextAlign.right => anchor.dx - drawnW,
    _ => anchor.dx,
  };
  final dy = anchor.dy - drawnH / 2;
  if (factor < 1.0) {
    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(factor);
    tp.paint(canvas, Offset.zero);
    canvas.restore();
  } else {
    tp.paint(canvas, Offset(dx, dy));
  }
  tp.dispose();
}

Widget _legendItem(LedgerPalette colors, Color swatch, String label) => Row(
  mainAxisSize: MainAxisSize.min,
  spacing: 5,
  children: [
    DecoratedBox(
      decoration: BoxDecoration(
        color: swatch,
        borderRadius: BorderRadius.circular(2.5),
      ),
      child: const SizedBox(width: 9, height: 9),
    ),
    Text(label, style: colors.small.copyWith(color: colors.ink, fontSize: 11)),
  ],
);

Widget _cardHeader(
  LedgerPalette colors,
  String title,
  String subtitle, {
  required bool table,
  required VoidCallback onToggleTable,
  required String tableTooltip,
}) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text(title, style: colors.strong),
          Text(subtitle, style: colors.small),
        ],
      ),
    ),
    IconButton(
      tooltip: table ? '查看图表' : tableTooltip,
      onPressed: onToggleTable,
      visualDensity: VisualDensity.compact,
      icon: Icon(
        table ? Icons.bar_chart_rounded : Icons.table_rows_outlined,
        size: 18,
        color: colors.accent,
      ),
    ),
  ],
);

Widget _metricRow(
  LedgerPalette colors,
  List<String> labels,
  int selected,
  ValueChanged<int> onSelect,
) => SingleChildScrollView(
  scrollDirection: Axis.horizontal,
  child: Row(
    spacing: 6,
    children: [
      for (final (i, label) in labels.indexed)
        Pill(
          label,
          active: i == selected,
          height: 34,
          horizontal: 11,
          size: 11.5,
          onTap: () => onSelect(i),
        ),
    ],
  ),
);

// 1. 二级分类标签柱状图（用 CustomPaint 绘制标签避免与下方排行 Text 冲突）
class SecondaryBarChart extends StatefulWidget {
  const SecondaryBarChart({
    super.key,
    required this.items,
    required this.totalExpense,
    required this.barColor,
    required this.onOpenCategory,
    this.parentName,
  });

  final List<ReportGroup> items;
  final int totalExpense;
  final Color barColor;
  final String? parentName;
  final ValueChanged<Category> onOpenCategory;

  @override
  State<SecondaryBarChart> createState() => _SecondaryBarChartState();
}

class _SecondaryBarChartState extends State<SecondaryBarChart> {
  int _metric = 0; // 0=金额 1=笔数 2=笔均
  bool _table = false;
  String? _hoveredId;

  double _valueOf(ReportGroup g) => switch (_metric) {
    1 => g.count.toDouble(),
    2 => g.average / 100,
    _ => g.cents / 100,
  };

  String _metricLabel(ReportGroup g) => switch (_metric) {
    1 => '${g.count} 笔',
    2 => money(g.average),
    _ => money(g.cents),
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final textScale = _chartTextScale(context);
    if (widget.items.isEmpty) return const SizedBox.shrink();
    if (widget.items.length == 1) {
      final only = widget.items.first;
      return Panel(
        radius: colors.isStudio ? colors.cardRadius : 16,
        padding: const EdgeInsets.all(12),
        onTap: () => widget.onOpenCategory(only.category),
        child: Row(
          spacing: 10,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  Text('仅 1 个二级分类，无需绘制单柱图', style: colors.small),
                  Text(
                    '${only.count} 笔 · 笔均 ${money(only.average)} · 占比 ${_shareText(only.cents, widget.totalExpense)}',
                    style: colors.small.copyWith(color: colors.ink),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: colors.accent, size: 18),
          ],
        ),
      );
    }

    final sorted = widget.items.toList()
      ..sort((a, b) {
        final cmp = _valueOf(b).compareTo(_valueOf(a));
        return cmp != 0 ? cmp : a.category.id.compareTo(b.category.id);
      });
    final isCount = _metric == 1;
    final maxVal = sorted.map(_valueOf).reduce(math.max);
    final axis = chartTicks(maxVal, targetCount: 3, integerOnly: isCount);
    final compact = !isCount && axis.top >= 10000;
    final meanVal =
        sorted.fold<double>(0, (s, g) => s + _valueOf(g)) / sorted.length;
    final hovered = _hoveredId == null
        ? sorted.first
        : sorted.firstWhere(
            (g) => g.category.id == _hoveredId,
            orElse: () => sorted.first,
          );

    return Panel(
      radius: colors.isStudio ? colors.cardRadius : 16,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          _cardHeader(
            colors,
            widget.parentName == null ? '二级标签柱状图' : '${widget.parentName}标签分析',
            sorted.length > 4
                ? '点击柱子查看明细 · 均值 ${isCount ? meanVal.toStringAsFixed(1) : _compactYuan((meanVal * 100).round())}'
                : '点击柱子查看对应二级分类明细',
            table: _table,
            onToggleTable: () => setState(() => _table = !_table),
            tableTooltip: '查看二级表',
          ),
          _metricRow(colors, const ['按金额', '按笔数', '按笔均'], _metric, (i) {
            setState(() => _metric = i);
          }),
          if (_table) ...[
            _tableHeader(colors, showAverage: _metric == 2),
            for (final g in sorted)
              InkWell(
                onTap: () => widget.onOpenCategory(g.category),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    spacing: 6,
                    children: [
                      Expanded(
                        flex: 4,
                        child: Text(
                          g.category.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: colors.small.copyWith(color: colors.ink),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: fit(
                          money(_metric == 2 ? g.average : g.cents),
                          colors.mono(colors.ink, 11.5),
                          alignment: Alignment.centerRight,
                        ),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: 34,
                          maxWidth: 52,
                        ),
                        child: fit(
                          '${g.count}笔',
                          colors.mono(colors.muted, 11),
                          alignment: Alignment.centerRight,
                        ),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: 42,
                          maxWidth: 56,
                        ),
                        child: fit(
                          _shareText(g.cents, widget.totalExpense),
                          colors.mono(colors.ink, 11),
                          alignment: Alignment.centerRight,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ] else ...[
            Semantics(
              excludeSemantics: true,
              label:
                  '${hovered.category.name}，${_metricLabel(hovered)}，占比${_shareText(hovered.cents, widget.totalExpense)}',
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.pale,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SizedBox(
                  height: 30,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _HoveredChipPainter(
                      left: hovered.category.name,
                      right:
                          '${_metricLabel(hovered)} · ${_shareText(hovered.cents, widget.totalExpense)}',
                      colors: colors,
                      textScale: textScale,
                    ),
                  ),
                ),
              ),
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final padL = _calcPadL(
                  axis.ticks,
                  isCount,
                  compact,
                  colors,
                  textScale,
                  minPad: 40,
                );
                const padR = 12.0;
                const padT = 22.0;
                const padB = 38.0;
                const height = 188.0;
                final plotH = height - padT - padB;
                final slotW = sorted.length <= 4 ? 48.0 : 54.0;
                final innerW = math.max(
                  constraints.maxWidth - padL - padR,
                  sorted.length * slotW,
                );
                final totalW = innerW + padL + padR;
                final step = innerW / sorted.length;
                final colW = math.min(24.0, math.max(12.0, step * 0.44));

                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: totalW,
                    height: height,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _SecondaryBarsPainter(
                              items: sorted,
                              values: sorted.map(_valueOf).toList(),
                              totalExpense: widget.totalExpense,
                              top: axis.top,
                              ticks: axis.ticks,
                              mean: meanVal,
                              isCount: isCount,
                              compact: compact,
                              barColor: widget.barColor,
                              hoveredId: _hoveredId,
                              colors: colors,
                              padL: padL,
                              padR: padR,
                              padT: padT,
                              padB: padB,
                              colW: colW,
                              textScale: textScale,
                            ),
                          ),
                        ),
                        for (final (i, g) in sorted.indexed)
                          Positioned(
                            left: padL + step * i,
                            top: padT - 4,
                            width: step,
                            height: plotH + padB,
                            child: Semantics(
                              button: true,
                              selected: _hoveredId == g.category.id,
                              excludeSemantics: true,
                              label:
                                  '${g.category.name}，${_metricLabel(g)}，占比${_shareText(g.cents, widget.totalExpense)}，查看明细',
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => widget.onOpenCategory(g.category),
                                onHover: (hover) {
                                  if (hover && _hoveredId != g.category.id) {
                                    setState(() => _hoveredId = g.category.id);
                                  }
                                },
                                onFocusChange: (focused) {
                                  if (focused && _hoveredId != g.category.id) {
                                    setState(() => _hoveredId = g.category.id);
                                  }
                                },
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _tableHeader(LedgerPalette colors, {required bool showAverage}) =>
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 4),
        child: Row(
          spacing: 6,
          children: [
            Expanded(flex: 4, child: fit('二级标签', colors.small)),
            Expanded(
              flex: 3,
              child: fit(
                showAverage ? '笔均' : '金额',
                colors.small,
                alignment: Alignment.centerRight,
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 34, maxWidth: 52),
              child: fit('笔数', colors.small, alignment: Alignment.centerRight),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 42, maxWidth: 56),
              child: fit('占比', colors.small, alignment: Alignment.centerRight),
            ),
          ],
        ),
      );
}

class _SecondaryBarsPainter extends CustomPainter {
  _SecondaryBarsPainter({
    required this.items,
    required this.values,
    required this.totalExpense,
    required this.top,
    required this.ticks,
    required this.mean,
    required this.isCount,
    required this.compact,
    required this.barColor,
    required this.hoveredId,
    required this.colors,
    required this.padL,
    required this.padR,
    required this.padT,
    required this.padB,
    required this.colW,
    required this.textScale,
  });

  final List<ReportGroup> items;
  final List<double> values;
  final int totalExpense;
  final double top, mean, padL, padR, padT, padB, colW, textScale;
  final List<double> ticks;
  final bool isCount, compact;
  final Color barColor;
  final String? hoveredId;
  final LedgerPalette colors;

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = size.width - padL - padR;
    final plotH = size.height - padT - padB;
    final gridPaint = Paint()
      ..color = colors.divider
      ..strokeWidth = 1;
    final tickStyle = colors.mono(colors.muted, 9.5);
    for (final tk in ticks) {
      final y = padT + plotH - (top == 0 ? 0 : tk / top * plotH);
      canvas.drawLine(Offset(padL, y), Offset(size.width - padR, y), gridPaint);
      _paintText(
        canvas,
        isCount ? '${tk.round()}' : formatAxisTick(tk, compact: compact),
        Offset(padL - 6, y),
        tickStyle,
        align: TextAlign.right,
        textScale: textScale,
      );
    }

    Rect? meanPillRect;
    if (mean > 0 && top > 0) {
      final my = padT + plotH - mean / top * plotH;
      final dashPaint = Paint()
        ..color = colors.muted.withValues(alpha: 0.72)
        ..strokeWidth = 1.5;
      _drawDashedLine(
        canvas,
        Offset(padL, my),
        Offset(size.width - padR, my),
        dashPaint,
      );
      final meanLabel = isCount
          ? '均值 ${mean.toStringAsFixed(1)}'
          : '均值 ${_compactYuan((mean * 100).round())}';
      final meanStyle = colors.mono(colors.muted, 9.5);
      final pillW = _measureWidth(meanLabel, meanStyle, textScale) + 8;
      final pillH = 14.0 * textScale;
      final labelY = my - pillH / 2 - 2 < padT - 4
          ? my + pillH / 2 + 2
          : my - pillH / 2 - 2;
      meanPillRect = Rect.fromLTWH(
        size.width - padR - pillW,
        labelY - pillH / 2,
        pillW,
        pillH,
      );
      final pillRR = RRect.fromRectAndRadius(
        meanPillRect,
        const Radius.circular(4),
      );
      canvas.drawRRect(
        pillRR,
        Paint()..color = colors.surface.withValues(alpha: 0.94),
      );
      canvas.drawRRect(
        pillRR,
        Paint()
          ..color = colors.divider
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
      _paintText(
        canvas,
        meanLabel,
        Offset(meanPillRect.right - 4, labelY),
        meanStyle,
        align: TextAlign.right,
        textScale: textScale,
      );
    }

    final step = plotW / items.length;
    for (var i = 0; i < items.length; i++) {
      final g = items[i];
      final v = values[i];
      final cx = padL + step * (i + 0.5);
      final bh = top <= 0 ? 0.0 : math.max(v > 0 ? 3.0 : 0.0, v / top * plotH);
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - colW / 2, padT + plotH - bh, colW, bh),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );
      final paint = Paint()
        ..color = hoveredId == g.category.id
            ? barColor.withValues(alpha: 0.85)
            : barColor;
      canvas.drawRRect(rect, paint);

      if (i == 0 || items.length <= 4) {
        final lbl = isCount ? '${g.count}' : _compactYuan((v * 100).round());
        final valY = math.max(10.0, padT + plotH - bh - 9);
        final valW = math.min(
          math.max(20.0, step - 4),
          _measureWidth(
            lbl,
            colors.mono(colors.ink, 10).copyWith(fontWeight: FontWeight.w700),
            textScale,
          ),
        );
        final valRect = Rect.fromCenter(
          center: Offset(cx, valY),
          width: valW + 2,
          height: 12 * textScale,
        );
        final collidesMean =
            meanPillRect != null && meanPillRect.overlaps(valRect);
        if (!collidesMean) {
          _paintText(
            canvas,
            lbl,
            Offset(cx, valY),
            colors.mono(colors.ink, 10).copyWith(fontWeight: FontWeight.w700),
            align: TextAlign.center,
            maxWidth: math.max(20.0, step - 4),
            scaleDown: true,
            textScale: textScale,
          );
        }
      }

      _paintText(
        canvas,
        g.category.name,
        Offset(cx, padT + plotH + 14),
        TextStyle(fontSize: 10.5, color: colors.ink),
        align: TextAlign.center,
        maxWidth: math.max(24, step - 4),
        ellipsis: '…',
        textScale: textScale,
      );
      _paintText(
        canvas,
        _shareText(g.cents, totalExpense),
        Offset(cx, padT + plotH + 28),
        colors.mono(colors.muted, 9.5),
        align: TextAlign.center,
        maxWidth: math.max(20, step - 2),
        scaleDown: true,
        textScale: textScale,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SecondaryBarsPainter old) =>
      !_sameList(old.items, items) ||
      !_sameList(old.values, values) ||
      !_sameList(old.ticks, ticks) ||
      old.totalExpense != totalExpense ||
      old.mean != mean ||
      old.top != top ||
      old.hoveredId != hoveredId ||
      old.barColor != barColor ||
      old.colors != colors ||
      old.isCount != isCount ||
      old.compact != compact ||
      old.textScale != textScale;
}

class _HoveredChipPainter extends CustomPainter {
  _HoveredChipPainter({
    required this.left,
    required this.right,
    required this.colors,
    required this.textScale,
  });
  final String left, right;
  final LedgerPalette colors;
  final double textScale;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final rightPainter = TextPainter(
      text: TextSpan(text: right, style: colors.mono(colors.ink, 11)),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.linear(textScale),
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: math.max(0, size.width * 0.55));
    rightPainter.paint(
      canvas,
      Offset(
        size.width - 10 - rightPainter.width,
        cy - rightPainter.height / 2,
      ),
    );
    final leftMax = math.max(24.0, size.width - 26 - rightPainter.width);
    rightPainter.dispose();
    _paintText(
      canvas,
      left,
      Offset(10, cy),
      colors.small.copyWith(color: colors.ink, fontWeight: FontWeight.w700),
      maxWidth: leftMax,
      ellipsis: '…',
      textScale: textScale,
    );
  }

  @override
  bool shouldRepaint(covariant _HoveredChipPainter old) =>
      old.left != left ||
      old.right != right ||
      old.colors != colors ||
      old.textScale != textScale;
}

// 2. 预算消耗节奏与月底预测
class BudgetPaceCard extends StatefulWidget {
  const BudgetPaceCard({
    super.key,
    required this.pace,
    required this.monthLabel,
    required this.excludeBig,
  });

  final BudgetPace pace;
  final String monthLabel;
  final bool excludeBig;

  @override
  State<BudgetPaceCard> createState() => _BudgetPaceCardState();
}

class _BudgetPaceCardState extends State<BudgetPaceCard> {
  bool _table = false;
  int? _activeDay;

  @override
  void didUpdateWidget(BudgetPaceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.monthLabel != widget.monthLabel ||
        oldWidget.pace.monthDays != widget.pace.monthDays ||
        (_activeDay != null && _activeDay! > widget.pace.elapsedDays)) {
      _activeDay = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final textScale = _chartTextScale(context);
    final pace = widget.pace;
    final pct = (pace.spent / pace.budget).clamp(0.0, 1.0);
    final timePct = (pace.elapsedDays / pace.monthDays).clamp(0.0, 1.0);
    final barColor = pace.overBudget ? colors.expense : colors.chart[0];
    final diff = pace.projected - pace.budget;
    final usedPercent = (pace.spent * 100 / pace.budget).toStringAsFixed(1);
    final selected = _activeDay == null
        ? null
        : pace.points[(_activeDay! - 1).clamp(0, pace.points.length - 1)];

    return Panel(
      radius: colors.isStudio ? colors.cardRadius : 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          _cardHeader(
            colors,
            '预算消耗节奏与预测（${widget.monthLabel}）',
            widget.excludeBig ? '日常口径（已排除单笔 ≥ ¥1,000）· 仅供参考' : '累计支出 vs 匀速参考虚线',
            table: _table,
            onToggleTable: () => setState(() => _table = !_table),
            tableTooltip: '查看预算表',
          ),
          Row(
            spacing: 8,
            children: [
              Expanded(
                flex: 7,
                child: fit(
                  '月预算 ${money(pace.budget)} · 已用 $usedPercent%',
                  colors.small.copyWith(color: colors.ink),
                ),
              ),
              Flexible(
                flex: 4,
                child: fit(
                  pace.overBudget
                      ? '超支 ${money(-pace.remaining)}'
                      : '余 ${money(pace.remaining)}',
                  colors
                      .mono(colors.ink, 12)
                      .copyWith(fontWeight: FontWeight.w700),
                  alignment: Alignment.centerRight,
                ),
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final tickX = (w * timePct - 1)
                  .clamp(0.0, math.max(0.0, w - 2))
                  .toDouble();
              return SizedBox(
                height: 16,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: 10,
                      width: w,
                      decoration: BoxDecoration(
                        color: colors.mist,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    Container(
                      height: 10,
                      width: w * pct,
                      decoration: BoxDecoration(
                        color: barColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    Positioned(
                      left: tickX,
                      top: 0,
                      bottom: 0,
                      child: Container(
                        width: 2,
                        decoration: BoxDecoration(
                          color: colors.ink,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          Text(
            pace.dailyAvailable == null
                ? '竖线为时间进度 ${(timePct * 100).round()}% · 已超预算'
                : '竖线为时间进度 ${(timePct * 100).round()}% · 剩余 ${pace.remainingDays} 天日均可用 ${money(pace.dailyAvailable!)}',
            style: colors.small,
          ),
          if (_table) ...[
            for (final pt in pace.points.where(
              (p) => p.dayCents > 0 || p.day == 1 || p.day == pace.elapsedDays,
            ))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  spacing: 6,
                  children: [
                    SizedBox(
                      width: 44,
                      child: Text('${pt.day}日', style: colors.small),
                    ),
                    Expanded(
                      child: fit(
                        '当日 ${money(pt.dayCents)}',
                        colors.mono(colors.muted, 11),
                      ),
                    ),
                    Expanded(
                      child: fit(
                        money(pt.cumCents),
                        colors.mono(colors.ink, 11.5),
                        alignment: Alignment.centerRight,
                      ),
                    ),
                  ],
                ),
              ),
          ] else ...[
            if (selected != null)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.pale,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: fit(
                    '${selected.day}日 · 累计 ${money(selected.cumCents)} · 当日 ${money(selected.dayCents)}',
                    colors.mono(colors.ink, 11),
                  ),
                ),
              ),
            LayoutBuilder(
              builder: (context, constraints) {
                final maxYuan =
                    math.max(
                      math.max(pace.budget, pace.projected),
                      pace.spent,
                    ) /
                    100 *
                    1.1;
                final axis = chartTicks(maxYuan, targetCount: 3);
                final compact = axis.top >= 10000;
                final padL = _calcPadL(
                  axis.ticks,
                  false,
                  compact,
                  colors,
                  textScale,
                  minPad: 38,
                );
                final rightStyle = colors
                    .mono(colors.ink, 9.5)
                    .copyWith(fontWeight: FontWeight.w700);
                final padR =
                    math
                        .max(
                          _measureWidth(
                            '预算 ${_compactYuan(pace.budget)}',
                            rightStyle,
                            textScale,
                          ),
                          _measureWidth(
                            '预计 ${_compactYuan(pace.projected)}',
                            rightStyle,
                            textScale,
                          ),
                        )
                        .clamp(56.0, 88.0)
                        .toDouble() +
                    14;
                const padT = 16.0;
                const padB = 26.0;
                const height = 176.0;
                final plotW = math.max(1.0, constraints.maxWidth - padL - padR);
                void updateDay(double localX) {
                  final frac = ((localX - padL) / plotW).clamp(0.0, 1.0);
                  final day = (1 + frac * (pace.monthDays - 1)).round().clamp(
                    1,
                    pace.elapsedDays,
                  );
                  if (_activeDay != day) setState(() => _activeDay = day);
                }

                final summaryLabel =
                    '预算消耗节奏图，月预算${money(pace.budget)}，已支出${money(pace.spent)}，月底预计${money(pace.projected)}，${pace.dailyAvailable == null ? '已超预算' : '剩余日均可用${money(pace.dailyAvailable!)}'}。可切换表格查看逐日数据。';
                return Semantics(
                  label: summaryLabel,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => updateDay(d.localPosition.dx),
                    onHorizontalDragUpdate: (d) =>
                        updateDay(d.localPosition.dx),
                    child: SizedBox(
                      width: constraints.maxWidth,
                      height: height,
                      child: CustomPaint(
                        painter: _BudgetPacePainter(
                          pace: pace,
                          activeDay: _activeDay,
                          colors: colors,
                          padL: padL,
                          padR: padR,
                          padT: padT,
                          padB: padB,
                          textScale: textScale,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                _legendItem(colors, colors.chart[0], '实际累计'),
                _legendItem(colors, colors.muted, '预算线与匀速参考（虚线）'),
              ],
            ),
          ],
          Text(
            '按前 ${pace.elapsedDays} 天日均推算，月底预计支出 ${money(pace.projected)}，${diff > 0 ? '较预算超支 ${money(diff)}' : '预计结余 ${money(-diff)}'}。',
            style: colors.small,
          ),
        ],
      ),
    );
  }
}

class _BudgetPacePainter extends CustomPainter {
  _BudgetPacePainter({
    required this.pace,
    required this.activeDay,
    required this.colors,
    required this.padL,
    required this.padR,
    required this.padT,
    required this.padB,
    required this.textScale,
  });

  final BudgetPace pace;
  final int? activeDay;
  final LedgerPalette colors;
  final double padL, padR, padT, padB, textScale;

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = size.width - padL - padR;
    final plotH = size.height - padT - padB;
    final maxYuan =
        math.max(math.max(pace.budget, pace.projected), pace.spent) / 100 * 1.1;
    final axis = chartTicks(maxYuan, targetCount: 3);
    final compact = axis.top >= 10000;
    final gridPaint = Paint()
      ..color = colors.divider
      ..strokeWidth = 1;
    final tickStyle = colors.mono(colors.muted, 9.5);
    for (final tk in axis.ticks) {
      final y = padT + plotH - (axis.top == 0 ? 0 : tk / axis.top * plotH);
      canvas.drawLine(Offset(padL, y), Offset(size.width - padR, y), gridPaint);
      _paintText(
        canvas,
        formatAxisTick(tk, compact: compact),
        Offset(padL - 5, y),
        tickStyle,
        align: TextAlign.right,
        textScale: textScale,
      );
    }

    double xOf(int day) =>
        padL +
        (pace.monthDays <= 1 ? 0 : (day - 1) / (pace.monthDays - 1) * plotW);
    double yOf(int cents) =>
        padT + plotH - (axis.top == 0 ? 0 : (cents / 100) / axis.top * plotH);

    final keptX = <double>[];
    for (final d in <int>{1, pace.monthDays, pace.elapsedDays, 10, 20}) {
      if (d < 1 || d > pace.monthDays) continue;
      final tx = xOf(d);
      if (keptX.any((prev) => (prev - tx).abs() < 26 * textScale)) continue;
      keptX.add(tx);
      _paintText(
        canvas,
        '$d日',
        Offset(tx, size.height - 10),
        tickStyle,
        align: TextAlign.center,
        textScale: textScale,
      );
    }

    final refPaint = Paint()
      ..color = colors.muted
      ..strokeWidth = 1.5;
    final budY = yOf(pace.budget);
    _drawDashedLine(
      canvas,
      Offset(padL, budY),
      Offset(size.width - padR, budY),
      refPaint,
    );
    final pacePaint = Paint()
      ..color = colors.muted.withValues(alpha: 0.6)
      ..strokeWidth = 1.5;
    _drawDashedLine(
      canvas,
      Offset(xOf(1), yOf((pace.budget / pace.monthDays).round())),
      Offset(xOf(pace.monthDays), budY),
      pacePaint,
      dash: 3,
      gapLen: 4,
    );

    final lineColor = colors.chart[0];
    final path = Path();
    final area = Path();
    for (var i = 0; i < pace.points.length; i++) {
      final pt = pace.points[i];
      final x = xOf(pt.day);
      final y = yOf(pt.cumCents);
      if (i == 0) {
        path.moveTo(x, y);
        area.moveTo(x, padT + plotH);
        area.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        area.lineTo(x, y);
      }
    }
    final last = pace.points.last;
    area.lineTo(xOf(last.day), padT + plotH);
    area.close();
    canvas.drawPath(area, Paint()..color = lineColor.withValues(alpha: 0.1));
    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    if (pace.elapsedDays < pace.monthDays) {
      _drawDashedLine(
        canvas,
        Offset(xOf(last.day), yOf(last.cumCents)),
        Offset(xOf(pace.monthDays), yOf(pace.projected)),
        Paint()
          ..color = lineColor
          ..strokeWidth = 2,
        dash: 5,
        gapLen: 3,
      );
      final projPos = Offset(xOf(pace.monthDays), yOf(pace.projected));
      canvas.drawCircle(projPos, 4, Paint()..color = colors.surface);
      canvas.drawCircle(
        projPos,
        4,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    final endPos = Offset(xOf(last.day), yOf(last.cumCents));
    canvas.drawCircle(endPos, 5, Paint()..color = colors.surface);
    canvas.drawCircle(endPos, 3.5, Paint()..color = lineColor);

    if (activeDay != null) {
      final pt = pace.points[(activeDay! - 1).clamp(0, pace.points.length - 1)];
      final ax = xOf(pt.day);
      final ay = yOf(pt.cumCents);
      canvas.drawLine(
        Offset(ax, padT),
        Offset(ax, padT + plotH),
        Paint()
          ..color = colors.muted.withValues(alpha: 0.55)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(Offset(ax, ay), 5.5, Paint()..color = colors.surface);
      canvas.drawCircle(Offset(ax, ay), 4, Paint()..color = lineColor);
    }

    var budLblY = budY;
    var projLblY = yOf(pace.projected);
    if ((budLblY - projLblY).abs() < 13) {
      if (pace.projected >= pace.budget) {
        projLblY -= 7;
        budLblY += 7;
      } else {
        projLblY += 7;
        budLblY -= 7;
      }
    }
    final maxLblY = math.max(10.0, padT + plotH);
    _paintText(
      canvas,
      '预算 ${_compactYuan(pace.budget)}',
      Offset(size.width - padR + 9, budLblY.clamp(10.0, maxLblY).toDouble()),
      colors.mono(colors.muted, 9.5),
      maxWidth: math.max(12, padR - 10),
      ellipsis: '…',
      textScale: textScale,
    );
    _paintText(
      canvas,
      '预计 ${_compactYuan(pace.projected)}',
      Offset(size.width - padR + 9, projLblY.clamp(10.0, maxLblY).toDouble()),
      colors.mono(colors.ink, 9.5).copyWith(fontWeight: FontWeight.w700),
      maxWidth: math.max(12, padR - 10),
      ellipsis: '…',
      textScale: textScale,
    );
  }

  @override
  bool shouldRepaint(covariant _BudgetPacePainter old) =>
      old.pace != pace ||
      old.activeDay != activeDay ||
      old.colors != colors ||
      old.textScale != textScale;
}

// 3. 每日消费日历热力图（单色蓝分位阶梯）
class DailyHeatmapCard extends StatefulWidget {
  const DailyHeatmapCard({
    super.key,
    required this.report,
    required this.onOpenDay,
  });

  final AnalyticsReport report;
  final ValueChanged<DateTime> onOpenDay;

  @override
  State<DailyHeatmapCard> createState() => _DailyHeatmapCardState();
}

class _DailyHeatmapCardState extends State<DailyHeatmapCard> {
  bool _table = false;
  (int, int)? _selectedMonth;

  @override
  void didUpdateWidget(DailyHeatmapCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedMonth != null &&
        !widget.report.heatmapMonths.contains(_selectedMonth)) {
      _selectedMonth = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    final months = widget.report.heatmapMonths;
    final foundIdx = _selectedMonth == null
        ? -1
        : months.indexOf(_selectedMonth!);
    final idx = foundIdx >= 0 ? foundIdx : months.length - 1;
    final (year, month) = months[idx];
    final days = widget.report.heatmapFor(year, month);
    final offset = days.first.date.weekday - 1; // 0=周一..6=周日
    final activeDays = days.where((d) => d.inRange && d.cents > 0).toList()
      ..sort((a, b) => b.cents.compareTo(a.cents));

    return Panel(
      radius: colors.isStudio ? colors.cardRadius : 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          _cardHeader(
            colors,
            '每日消费热力图',
            dark ? '颜色越亮支出越高，点日期查看当天支出' : '颜色越深支出越高，点日期查看当天支出',
            table: _table,
            onToggleTable: () => setState(() => _table = !_table),
            tableTooltip: '查看日历表',
          ),
          Row(
            children: [
              if (months.length > 1)
                IconButton(
                  tooltip: '上个月',
                  visualDensity: VisualDensity.compact,
                  onPressed: idx > 0
                      ? () => setState(() => _selectedMonth = months[idx - 1])
                      : null,
                  icon: const Icon(Icons.chevron_left_rounded, size: 18),
                ),
              Expanded(
                child: Text(
                  '$year年$month月',
                  style: colors.strong.copyWith(fontSize: 13),
                  textAlign: months.length > 1
                      ? TextAlign.center
                      : TextAlign.left,
                ),
              ),
              if (months.length > 1)
                IconButton(
                  tooltip: '下个月',
                  visualDensity: VisualDensity.compact,
                  onPressed: idx < months.length - 1
                      ? () => setState(() => _selectedMonth = months[idx + 1])
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded, size: 18),
                ),
            ],
          ),
          if (_table) ...[
            if (activeDays.isEmpty)
              Text('本月范围内暂无支出', style: colors.small)
            else
              for (final d in activeDays)
                InkWell(
                  onTap: () => widget.onOpenDay(d.date),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: Text(
                            '$month月${d.date.day}日 · ${d.count} 笔',
                            style: colors.small.copyWith(color: colors.ink),
                          ),
                        ),
                        fit(
                          money(d.cents),
                          colors.mono(colors.ink, 12),
                          alignment: Alignment.centerRight,
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: colors.muted,
                        ),
                      ],
                    ),
                  ),
                ),
          ] else ...[
            Row(
              children: [
                for (final w in const ['一', '二', '三', '四', '五', '六', '日'])
                  Expanded(
                    child: Text(
                      w,
                      textAlign: TextAlign.center,
                      style: colors.small.copyWith(fontSize: 11),
                    ),
                  ),
              ],
            ),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
                childAspectRatio: 1.05,
              ),
              itemCount: offset + days.length,
              itemBuilder: (context, index) {
                if (index < offset) return const SizedBox.shrink();
                final d = days[index - offset];
                final bg = !d.inRange
                    ? Colors.transparent
                    : sequentialBlue(colors, d.level);
                final fg = !d.inRange
                    ? colors.muted.withValues(alpha: 0.62)
                    : heatmapInk(colors, d.level);
                final showAmt = d.inRange && d.cents >= 10000;
                final amtTxt = d.cents >= 100000
                    ? '${(d.cents / 100000).toStringAsFixed(1)}k'
                    : '${(d.cents / 100).round()}';
                final tile = DecoratedBox(
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(7),
                    border: d.inRange && d.level >= 1
                        ? Border.all(
                            color: colors.accent.withValues(alpha: 0.22),
                            width: 0.8,
                          )
                        : null,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${d.date.day}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: fg,
                                height: 1.05,
                              ),
                            ),
                          ),
                        ),
                        if (showAmt)
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                amtTxt,
                                style: TextStyle(
                                  fontSize: 9,
                                  color: fg,
                                  height: 1.05,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
                if (!d.inRange || d.cents == 0) return tile;
                return Semantics(
                  button: true,
                  excludeSemantics: true,
                  label:
                      '$month月${d.date.day}日，${d.count}笔，支出${money(d.cents)}',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(7),
                    onTap: () => widget.onOpenDay(d.date),
                    child: tile,
                  ),
                );
              },
            ),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('低', style: colors.small.copyWith(fontSize: 11)),
                for (var lv = 0; lv <= 6; lv++)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: sequentialBlue(colors, lv),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: const SizedBox(width: 13, height: 10),
                  ),
                Text('高（单色蓝分位阶梯）', style: colors.small.copyWith(fontSize: 11)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// 4. 星期分布（工作日 vs 周末）
class WeekdayChartCard extends StatefulWidget {
  const WeekdayChartCard({
    super.key,
    required this.report,
    required this.onOpenWeekday,
  });

  final AnalyticsReport report;
  final ValueChanged<int> onOpenWeekday;

  @override
  State<WeekdayChartCard> createState() => _WeekdayChartCardState();
}

class _WeekdayChartCardState extends State<WeekdayChartCard> {
  int _metric = 0; // 0=日均 1=总额 2=笔数
  bool _table = false;

  double _val(WeekdayStat s) => switch (_metric) {
    1 => s.cents / 100,
    2 => s.count.toDouble(),
    _ => s.average / 100,
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final textScale = _chartTextScale(context);
    final stats = widget.report.weekdays;
    final isCount = _metric == 2;
    final maxV = stats.map(_val).reduce(math.max);
    final axis = chartTicks(maxV, targetCount: 3, integerOnly: isCount);
    final compact = !isCount && axis.top >= 10000;
    const names = ['一', '二', '三', '四', '五', '六', '日'];

    return Panel(
      radius: colors.isStudio ? colors.cardRadius : 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          _cardHeader(
            colors,
            '星期分布（工作日 vs 周末）',
            '日均分母取当期该星期实际出现天数',
            table: _table,
            onToggleTable: () => setState(() => _table = !_table),
            tableTooltip: '查看星期表',
          ),
          _metricRow(colors, const ['日均', '总额', '笔数'], _metric, (i) {
            setState(() => _metric = i);
          }),
          if (_table) ...[
            for (final s in stats)
              InkWell(
                onTap: s.count > 0
                    ? () => widget.onOpenWeekday(s.weekday)
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    spacing: 6,
                    children: [
                      SizedBox(
                        width: 44,
                        child: Text(
                          '周${names[s.weekday - 1]}',
                          style: colors.small.copyWith(color: colors.ink),
                        ),
                      ),
                      Expanded(
                        child: fit(
                          '日均 ${money(s.average)}',
                          colors.mono(colors.ink, 11.5),
                        ),
                      ),
                      Expanded(
                        child: fit(
                          money(s.cents),
                          colors.mono(colors.muted, 11),
                          alignment: Alignment.centerRight,
                        ),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: 34,
                          maxWidth: 52,
                        ),
                        child: fit(
                          '${s.count}笔',
                          colors.mono(colors.muted, 11),
                          alignment: Alignment.centerRight,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ] else ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final padL = _calcPadL(
                  axis.ticks,
                  isCount,
                  compact,
                  colors,
                  textScale,
                  minPad: 38,
                );
                const padR = 8.0;
                const padT = 20.0;
                const padB = 24.0;
                const height = 166.0;
                final plotW = math.max(1.0, constraints.maxWidth - padL - padR);
                final plotH = height - padT - padB;
                final step = plotW / 7;
                final colW = math.min(24.0, step * 0.48);
                return SizedBox(
                  width: constraints.maxWidth,
                  height: height,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _CategoricalBarPainter(
                            labels: names,
                            values: stats.map(_val).toList(),
                            barColors: [
                              for (final s in stats)
                                s.isWeekend ? colors.chart[1] : colors.chart[0],
                            ],
                            top: axis.top,
                            ticks: axis.ticks,
                            isCount: isCount,
                            compact: compact,
                            colors: colors,
                            padL: padL,
                            padR: padR,
                            padT: padT,
                            padB: padB,
                            colW: colW,
                            textScale: textScale,
                          ),
                        ),
                      ),
                      for (final (i, s) in stats.indexed)
                        Positioned(
                          left: padL + step * i,
                          top: padT - 4,
                          width: step,
                          height: plotH + padB,
                          child: Semantics(
                            button: s.count > 0,
                            excludeSemantics: true,
                            label:
                                '周${names[i]}，${s.isWeekend ? '周末' : '工作日'}，日均${money(s.average)}，总额${money(s.cents)}，${s.count}笔',
                            child: InkWell(
                              onTap: s.count > 0
                                  ? () => widget.onOpenWeekday(s.weekday)
                                  : null,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                _legendItem(colors, colors.chart[0], '工作日'),
                _legendItem(colors, colors.chart[1], '周末'),
              ],
            ),
          ],
          Text(
            '工作日日均 ${money(widget.report.weekdayAverage)} · 周末日均 ${money(widget.report.weekendAverage)}',
            style: colors.small,
          ),
        ],
      ),
    );
  }
}

// 5. 金额分档分布
class AmountBucketsCard extends StatefulWidget {
  const AmountBucketsCard({
    super.key,
    required this.report,
    required this.onOpenBucket,
  });

  final AnalyticsReport report;
  final ValueChanged<AmountBucket> onOpenBucket;

  @override
  State<AmountBucketsCard> createState() => _AmountBucketsCardState();
}

class _AmountBucketsCardState extends State<AmountBucketsCard> {
  int _metric = 0; // 0=笔数 1=金额
  bool _table = false;

  double _val(AmountBucket b) =>
      _metric == 0 ? b.count.toDouble() : b.cents / 100;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final textScale = _chartTextScale(context);
    final buckets = widget.report.amountBuckets;
    final isCount = _metric == 0;
    final maxV = buckets.map(_val).reduce(math.max);
    final axis = chartTicks(maxV, targetCount: 4, integerOnly: isCount);
    final compact = !isCount && axis.top >= 10000;
    final totalCount = buckets.fold<int>(0, (s, b) => s + b.count);

    return Panel(
      radius: colors.isStudio ? colors.cardRadius : 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          _cardHeader(
            colors,
            '金额分档分布',
            '区分小额高频累积与少数大额拉高总额',
            table: _table,
            onToggleTable: () => setState(() => _table = !_table),
            tableTooltip: '查看分档表',
          ),
          _metricRow(colors, const ['按笔数', '按金额'], _metric, (i) {
            setState(() => _metric = i);
          }),
          if (_table) ...[
            for (final b in buckets)
              InkWell(
                onTap: b.count > 0 ? () => widget.onOpenBucket(b) : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    spacing: 6,
                    children: [
                      SizedBox(
                        width: 62,
                        child: Text(
                          b.label,
                          style: colors.small.copyWith(color: colors.ink),
                        ),
                      ),
                      Expanded(
                        child: fit(
                          '${b.count}笔 (${_shareText(b.count, totalCount)})',
                          colors.mono(colors.muted, 11),
                        ),
                      ),
                      Expanded(
                        child: fit(
                          money(b.cents),
                          colors.mono(colors.ink, 11.5),
                          alignment: Alignment.centerRight,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ] else ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final padL = _calcPadL(
                  axis.ticks,
                  isCount,
                  compact,
                  colors,
                  textScale,
                  minPad: 36,
                );
                const padR = 4.0;
                const padT = 20.0;
                const padB = 26.0;
                const height = 166.0;
                final plotW = math.max(1.0, constraints.maxWidth - padL - padR);
                final plotH = height - padT - padB;
                final step = plotW / buckets.length;
                final colW = math.min(24.0, step * 0.42);
                return SizedBox(
                  width: constraints.maxWidth,
                  height: height,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _CategoricalBarPainter(
                            labels: [for (final b in buckets) b.label],
                            values: buckets.map(_val).toList(),
                            barColors: List.filled(
                              buckets.length,
                              colors.chart[0],
                            ),
                            top: axis.top,
                            ticks: axis.ticks,
                            isCount: isCount,
                            compact: compact,
                            colors: colors,
                            padL: padL,
                            padR: padR,
                            padT: padT,
                            padB: padB,
                            colW: colW,
                            textScale: textScale,
                          ),
                        ),
                      ),
                      for (final (i, b) in buckets.indexed)
                        Positioned(
                          left: padL + step * i,
                          top: padT - 4,
                          width: step,
                          height: plotH + padB,
                          child: Semantics(
                            button: b.count > 0,
                            excludeSemantics: true,
                            label:
                                '单笔${b.label}，${b.count}笔，支出${money(b.cents)}',
                            child: InkWell(
                              onTap: b.count > 0
                                  ? () => widget.onOpenBucket(b)
                                  : null,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoricalBarPainter extends CustomPainter {
  _CategoricalBarPainter({
    required this.labels,
    required this.values,
    required this.barColors,
    required this.top,
    required this.ticks,
    required this.isCount,
    required this.compact,
    required this.colors,
    required this.padL,
    required this.padR,
    required this.padT,
    required this.padB,
    required this.colW,
    required this.textScale,
  });

  final List<String> labels;
  final List<double> values, ticks;
  final List<Color> barColors;
  final double top, padL, padR, padT, padB, colW, textScale;
  final bool isCount, compact;
  final LedgerPalette colors;

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = size.width - padL - padR;
    final plotH = size.height - padT - padB;
    final gridPaint = Paint()
      ..color = colors.divider
      ..strokeWidth = 1;
    final tickStyle = colors.mono(colors.muted, 9.5);
    for (final tk in ticks) {
      final y = padT + plotH - (top == 0 ? 0 : tk / top * plotH);
      canvas.drawLine(Offset(padL, y), Offset(size.width - padR, y), gridPaint);
      _paintText(
        canvas,
        isCount ? '${tk.round()}' : formatAxisTick(tk, compact: compact),
        Offset(padL - 5, y),
        tickStyle,
        align: TextAlign.right,
        textScale: textScale,
      );
    }

    var peakI = 0;
    for (var i = 1; i < values.length; i++) {
      if (values[i] > values[peakI]) peakI = i;
    }
    final step = plotW / labels.length;
    for (var i = 0; i < labels.length; i++) {
      final v = values[i];
      final cx = padL + step * (i + 0.5);
      final bh = top <= 0 ? 0.0 : math.max(v > 0 ? 3.0 : 0.0, v / top * plotH);
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - colW / 2, padT + plotH - bh, colW, bh),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );
      canvas.drawRRect(rect, Paint()..color = barColors[i]);
      if (i == peakI && v > 0) {
        final lbl = isCount ? '${v.round()}' : _compactYuan((v * 100).round());
        _paintText(
          canvas,
          lbl,
          Offset(cx, math.max(10, padT + plotH - bh - 8)),
          colors.mono(colors.ink, 9.5).copyWith(fontWeight: FontWeight.w700),
          align: TextAlign.center,
          maxWidth: math.max(20, step - 2),
          scaleDown: true,
          textScale: textScale,
        );
      }
      _paintText(
        canvas,
        labels[i],
        Offset(cx, padT + plotH + 13),
        colors.mono(colors.ink, 10),
        align: TextAlign.center,
        maxWidth: math.max(20, step - 3),
        scaleDown: true,
        textScale: textScale,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CategoricalBarPainter old) =>
      !_sameList(old.labels, labels) ||
      !_sameList(old.values, values) ||
      !_sameList(old.ticks, ticks) ||
      !_sameList(old.barColors, barColors) ||
      old.top != top ||
      old.colW != colW ||
      old.compact != compact ||
      old.colors != colors ||
      old.isCount != isCount ||
      old.textScale != textScale;
}

// 6. 二八集中度（使用 CustomPaint 绘制行，避免与消费洞察上方 Text 断言冲突）
class ParetoCard extends StatefulWidget {
  const ParetoCard({
    super.key,
    required this.report,
    required this.onOpenCategory,
  });

  final AnalyticsReport report;
  final ValueChanged<Category> onOpenCategory;

  @override
  State<ParetoCard> createState() => _ParetoCardState();
}

class _ParetoCardState extends State<ParetoCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    final textScale = _chartTextScale(context);
    final items = widget.report.pareto;
    if (items.isEmpty) return const SizedBox.shrink();
    final reach = widget.report.paretoCount;
    final defaultCount = math.min(
      items.length,
      math.max(6, math.min(12, reach)),
    );
    final targetCount = math.min(items.length, math.max(defaultCount, reach));
    final showCount = _expanded ? targetCount : defaultCount;
    final shown = items.take(showCount).toList();
    final canExpand = targetCount > defaultCount;

    return Panel(
      radius: colors.isStudio ? colors.cardRadius : 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text('二八集中度', style: colors.strong),
              Text(
                '前 $reach 个二级分类（共 ${items.length} 个）占 80%+ 支出',
                style: colors.small,
              ),
            ],
          ),
          for (final (i, item) in shown.indexed)
            Semantics(
              button: true,
              excludeSemantics: true,
              label:
                  '${item.group.category.name}，${money(item.group.cents)}，累计${_shareText(item.cumulativeCents, widget.report.expense)}${item.crossedEighty ? '，跨过80%' : ''}',
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => widget.onOpenCategory(item.group.category),
                child: SizedBox(
                  height: 40,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _ParetoRowPainter(
                      name: item.group.category.name,
                      amount: money(item.group.cents),
                      cumShare: _shareText(
                        item.cumulativeCents,
                        widget.report.expense,
                      ),
                      fraction: widget.report.expense == 0
                          ? 0
                          : (item.cumulativeCents / widget.report.expense)
                                .clamp(0.0, 1.0)
                                .toDouble(),
                      core: i < reach,
                      crossed: item.crossedEighty,
                      colors: colors,
                      textScale: textScale,
                    ),
                  ),
                ),
              ),
            ),
          if (canExpand)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                style: TextButton.styleFrom(
                  foregroundColor: colors.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  _expanded
                      ? '收起至前 $defaultCount 项'
                      : '展开至 80% 节点（其余 ${targetCount - defaultCount} 项）',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
          Text(
            dark
                ? '虚线为累计 80% 位置；高亮条为达到 80% 前的核心分类。'
                : '虚线为累计 80% 位置；深色条为达到 80% 前的核心分类。',
            style: colors.small,
          ),
        ],
      ),
    );
  }
}

class _ParetoRowPainter extends CustomPainter {
  _ParetoRowPainter({
    required this.name,
    required this.amount,
    required this.cumShare,
    required this.fraction,
    required this.core,
    required this.crossed,
    required this.colors,
    required this.textScale,
  });

  final String name, amount, cumShare;
  final double fraction, textScale;
  final bool core, crossed;
  final LedgerPalette colors;

  @override
  void paint(Canvas canvas, Size size) {
    final scaler = TextScaler.linear(textScale);
    final rightText = '$amount · 累计 $cumShare';
    final rightPainter = TextPainter(
      text: TextSpan(text: rightText, style: colors.mono(colors.muted, 10.5)),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: math.max(0, size.width * 0.62));
    rightPainter.paint(canvas, Offset(size.width - rightPainter.width, 4));

    double reservedBadge = 0;
    TextPainter? badgePainter;
    if (crossed) {
      badgePainter = TextPainter(
        text: TextSpan(
          text: '跨过80%',
          style: colors.small.copyWith(
            fontSize: 10,
            color: colors.accent,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      reservedBadge = badgePainter.width + 6;
    }

    final leftMax = math.max(
      24.0,
      size.width - rightPainter.width - reservedBadge - 8,
    );
    final leftPainter = TextPainter(
      text: TextSpan(
        text: name,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: colors.ink,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: leftMax);
    leftPainter.paint(canvas, const Offset(0, 3));
    if (badgePainter != null) {
      badgePainter.paint(canvas, Offset(leftPainter.width + 5, 4.5));
      badgePainter.dispose();
    }
    rightPainter.dispose();
    leftPainter.dispose();

    const barTop = 26.0;
    const barH = 7.0;
    final track = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, barTop, size.width, barH),
      const Radius.circular(999),
    );
    canvas.drawRRect(track, Paint()..color = colors.pale);

    final fillColor = core
        ? colors.chart[0]
        : colors.chart[0].withValues(alpha: 0.35);
    final fill = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, barTop, size.width * fraction, barH),
      const Radius.circular(999),
    );
    canvas.drawRRect(fill, Paint()..color = fillColor);

    final markX = size.width * 0.8;
    _drawDashedLine(
      canvas,
      Offset(markX, barTop - 3),
      Offset(markX, barTop + barH + 3),
      Paint()
        ..color = colors.muted
        ..strokeWidth = 1.5,
      dash: 2.5,
      gapLen: 2,
    );
  }

  @override
  bool shouldRepaint(covariant _ParetoRowPainter old) =>
      old.name != name ||
      old.amount != amount ||
      old.cumShare != cumShare ||
      old.fraction != fraction ||
      old.core != core ||
      old.crossed != crossed ||
      old.colors != colors ||
      old.textScale != textScale;
}
