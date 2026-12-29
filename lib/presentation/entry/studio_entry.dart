import 'package:flutter/material.dart';

import '../../domain/ledger.dart';
import '../shared/studio.dart';
import '../shared/ui.dart';

/// 按安全区内的可用高度收紧间距，连续录入时给回执留出一行。
class StudioEntryLayout {
  StudioEntryLayout(BoxConstraints box, {required bool withReceipt})
    : narrow = box.maxWidth <= 355,
      compact = box.maxHeight < (withReceipt ? 760 : 715),
      short = box.maxHeight < (withReceipt ? 668 : 614),
      tight = withReceipt && box.maxHeight < 600,
      height = box.maxHeight;

  final bool narrow, compact, short, tight;
  final double height;

  // 最小格高按实际图标、间隔和文字计算。大字号才允许单独滚动网格。
  double get iconSize => short
      ? 22
      : compact
      ? 24
      : 26;
  double get labelSize => short || narrow ? 12 : 13;
  double get labelGap => short
      ? 2
      : compact
      ? 4
      : narrow
      ? 3
      : 6;

  /// 按系统字号预留完整的一行分类名，避免大字号只露出图标。
  double minCellHeight(TextScaler scaler) =>
      iconSize +
      labelGap +
      (scaler.scale(labelSize) * 1.2).ceil() +
      (tight ? 1 : 2);

  EdgeInsets get padding => EdgeInsets.fromLTRB(
    narrow ? 9 : 14,
    short ? 3 : 1,
    narrow ? 9 : 14,
    short ? 3 : 7,
  );
  double get spacing => tight
      ? 3
      : short
      ? 5
      : compact
      ? 6
      : 10;
  double get keyGap => tight
      ? 4
      : narrow || short
      ? 5
      : compact
      ? 6
      : 7;
  double get keyHeight {
    // 三行分类优先完整显示，极短屏把不足的高度均摊到四行按键。
    if (tight) return (36 + (height - 544) / 8).clamp(36.0, 39.0);
    if (height < 544) return (44 + (height - 544) / 4).clamp(36.0, 44.0);
    return (height / 16 + 3).clamp(44.0, 56.0);
  }

  double get gridPadding => short
      ? 6
      : compact || narrow
      ? 8
      : 10;
  double get groupHeight => short
      ? 34
      : compact
      ? 38
      : 41;
  double get groupGap => short
      ? 4
      : compact
      ? 6
      : 8;
  double get shortcutHeight => short
      ? 40
      : compact
      ? 41
      : 44;
}

/// 在支出和收入之间切换。仅有可撤销的回执删除时显示撤销入口。
class StudioEntryHeader extends StatelessWidget {
  const StudioEntryHeader({
    super.key,
    required this.layout,
    required this.income,
    required this.onSelect,
    required this.onUndo,
  });

  final StudioEntryLayout layout;
  final bool income;
  final ValueChanged<int> onSelect;
  final VoidCallback? onUndo;

  void _guide(BuildContext context) {
    ledgerDialog<void>(
      context,
      title: '操作说明',
      icon: StudioIcon('info', size: 22, color: context.palette.accent),
      body: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('选好分类和日期，输入金额后点「保存」。点金额旁的分类可跳到它所在的大类。'),
          gap(12),
          const Text('也可以输入 18 + 5，按等号得到 23 元，再点「保存」。点金额可移动光标或选中数字。'),
          gap(12),
          const Text('点「修改」更正刚记的账，点「本次已记」查看这次保存的全部账单。'),
          gap(18),
          Pill(
            '知道了',
            active: true,
            height: 44,
            size: 14,
            onTap: () => Navigator.pop(ctx),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final buttonSize = layout.short ? 40.0 : 44.0;
    Widget iconButton(String icon, String label, VoidCallback onTap) =>
        SizedBox.square(
          dimension: buttonSize,
          child: IconButton(
            tooltip: label,
            onPressed: onTap,
            icon: StudioIcon(icon, size: 18, color: colors.ink),
          ),
        );
    return Row(
      children: [
        iconButton('left', '返回', () => Navigator.maybePop(context)),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Material(
              color: colors.surface,
              shape: StadiumBorder(side: BorderSide(color: colors.line)),
              child: Padding(
                padding: EdgeInsets.all(layout.short ? 3 : 4),
                child: Row(
                  spacing: 3,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (index, label) in const ['支出', '收入'].indexed)
                      Pill(
                        label,
                        active: income == (index == 1),
                        bg: income == (index == 1)
                            ? colors.action
                            : colors.surface,
                        horizontal: layout.narrow ? 18 : 23,
                        height: layout.short ? 34 : 39,
                        size: 14,
                        onTap: () => onSelect(index),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (onUndo != null)
          Tooltip(
            message: '撤销最近一次删除',
            child: Pill(
              '撤销',
              height: buttonSize,
              horizontal: 8,
              fg: colors.accent,
              bg: colors.mist,
              onTap: onUndo,
            ),
          ),
        iconButton('info', '操作说明', () => _guide(context)),
      ],
    );
  }
}

/// 沿用记账页的金额输入框和选区；点分类只定位所属大类，不改变已选项。
class StudioEntryAmount extends StatelessWidget {
  const StudioEntryAmount({
    super.key,
    required this.layout,
    required this.amount,
    required this.category,
    required this.tip,
    required this.onFocus,
    required this.onCategory,
  });

  final StudioEntryLayout layout;
  final Widget amount;
  final Category? category;
  final String tip;
  final VoidCallback onFocus, onCategory;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final ticket = colors == weekendReceipt;
    final c = category;
    return CustomPaint(
      foregroundPainter: ticket ? _TicketEdges(colors.ink) : null,
      child: Container(
        decoration: BoxDecoration(
          color: colors == blueCoast
              ? const Color(0xffcde6ff)
              : colors.heroColor,
          border: colors == midnightBeat
              ? Border.all(color: colors.line)
              : null,
          borderRadius: BorderRadius.circular(colors.cardRadius),
        ),
        padding: EdgeInsets.symmetric(
          horizontal: layout.narrow ? 13 : 16,
          vertical: layout.tight
              ? 3
              : layout.short
              ? 5
              : layout.compact
              ? 6
              : 15,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (ctx, box) => Row(
                spacing: 6,
                children: [
                  GestureDetector(
                    onTap: onFocus,
                    child: Text('¥', style: colors.figure(23, colors.accent)),
                  ),
                  Expanded(child: amount),
                  if (c != null)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: 44,
                        maxWidth: box.maxWidth * .44,
                      ),
                      child: Material(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(ticket ? 8 : 15),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: onCategory,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: layout.narrow ? 8 : 12,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 5,
                              children: [
                                StudioCategoryIcon(
                                  c.icon,
                                  size: layout.narrow ? 19 : 23,
                                  color: colors.accent,
                                ),
                                Flexible(
                                  child: Text(
                                    c.name,
                                    semanticsLabel: '${c.name}，跳到所属大类',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: colors.strong.copyWith(
                                      fontSize: 13,
                                      color: colors.accent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (!layout.short) ...[
              gap(layout.compact ? 1 : 4),
              Text(
                tip,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: colors.small.copyWith(color: colors.ink, height: 1.6),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TicketEdges extends CustomPainter {
  const _TicketEdges(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (double x = 8; x <= size.width - 8; x += 4) {
      canvas.drawCircle(Offset(x, 1), 1, paint);
      canvas.drawCircle(Offset(x, size.height - 1), 1, paint);
    }
  }

  @override
  bool shouldRepaint(_TicketEdges oldDelegate) => color != oldDelegate.color;
}

/// 只负责按键显示和触发回调；算式与光标仍由同一个金额控制器处理。
class StudioEntryKey extends StatelessWidget {
  const StudioEntryKey(
    this.label, {
    super.key,
    required this.layout,
    required this.primary,
    required this.main,
    required this.soft,
    required this.onTap,
  });

  final String label;
  final StudioEntryLayout layout;
  final bool primary, main, soft;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final operatorLabel = switch (label) {
      '+' => '加号',
      '−' => '减号',
      _ => null,
    };
    final keyColor = primary
        ? colors.action
        : !main && colors == midnightBeat
        ? const Color(0xff222422)
        : soft
        ? colors.mist
        : colors.surface;
    final font = main || label.length > 1
        ? colors.strong.copyWith(
            fontSize: main ? 17 : 15,
            fontWeight: FontWeight.w600,
          )
        : colors.figure(
            layout.short
                ? 19
                : operatorLabel != null
                ? 23
                : 21,
          );
    return SizedBox(
      height: main ? layout.keyHeight * 2 + layout.keyGap : layout.keyHeight,
      child: Material(
        color: keyColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            colors == weekendReceipt ? 8 : 15,
          ),
          side: soft ? BorderSide.none : BorderSide(color: colors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: label == 'back'
                ? Semantics(
                    label: '退格',
                    child: const StudioIcon('backspace', size: 20),
                  )
                : Padding(
                    padding: const EdgeInsets.all(2),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        semanticsLabel: operatorLabel,
                        style: font.copyWith(
                          color: primary ? colors.onAction : colors.ink,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// 用图标、文字和选中标记展示二级分类，选中状态由记账页维护。
class StudioEntryCategory extends StatelessWidget {
  const StudioEntryCategory({
    super.key,
    required this.category,
    required this.active,
    required this.layout,
    required this.onTap,
  });

  final Category category;
  final bool active;
  final StudioEntryLayout layout;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final foreground = active ? colors.accent : colors.ink;
    final background = colors == midnightBeat
        ? const Color(0xff222522)
        : colors.canvas;
    return Semantics(
      selected: active,
      button: true,
      child: Material(
        color: active ? colors.mist : background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            colors == weekendReceipt ? 8 : 14,
          ),
          side: active
              ? BorderSide(color: colors.accent, width: 1.5)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    StudioCategoryIcon(
                      category.icon,
                      color: foreground,
                      size: layout.iconSize,
                    ),
                    gap(layout.labelGap),
                    Flexible(
                      child: Text(
                        category.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          height: 1.2,
                          fontSize: layout.labelSize,
                          fontWeight: active
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: foreground,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (active)
                Positioned(
                  top: 7,
                  right: 7,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.accent,
                    ),
                    child: const SizedBox.square(dimension: 6),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
