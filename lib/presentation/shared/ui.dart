import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../domain/ledger.dart';

import 'palette.dart';

export 'palette.dart';

const screenPadding = EdgeInsets.fromLTRB(16, 18, 16, 20);
Widget gap(double n) => SizedBox(height: n, width: n);
Widget fit(
  String text,
  TextStyle style, {
  Alignment alignment = Alignment.centerLeft,
}) => FittedBox(
  fit: BoxFit.scaleDown,
  alignment: alignment,
  child: Text(text, style: style, maxLines: 1),
);

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
    this.hero = false,
    this.color,
    this.border,
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool hero;
  final Color? color, border;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000016),
            offset: Offset(0, 2),
            blurRadius: 3,
          ),
        ],
      ),
      child: Material(
        color: color ?? colors.surface,
        borderRadius: r,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: r,
            border: Border.all(color: border ?? colors.line),
            gradient: hero ? colors.gradient : null,
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: r,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// 胶囊按钮或标签。横向列表按标签自然宽度排布，限宽时只缩小文字并保留完整内容。
class Pill extends StatelessWidget {
  const Pill(
    this.label, {
    super.key,
    this.onTap,
    this.active = false,
    this.accent = false,
    this.bg,
    this.fg,
    this.icon,
    this.horizontal = 12,
    this.height = 32,
    this.size = 12,
  });
  final String label;
  final VoidCallback? onTap;
  final bool active, accent;
  final Color? bg, fg;
  final IconData? icon;
  final double horizontal, height, size;
  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final textColor =
        fg ??
        (active ? (accent ? colors.accent : colors.onAction) : colors.muted);
    return Semantics(
      container: onTap != null,
      button: onTap != null,
      selected: onTap == null ? null : active,
      child: Material(
        color:
            bg ??
            (active ? (accent ? colors.mist : colors.action) : colors.surface),
        animationDuration: const Duration(milliseconds: 100),
        shape: StadiumBorder(
          side: BorderSide(
            color: active && accent
                ? colors.accent
                : bg != null || active
                ? Colors.transparent
                : colors.line,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: height),
            padding: EdgeInsets.symmetric(horizontal: horizontal, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: textColor),
                  gap(4),
                ],
                // 横向列表按文字自然宽度展开；底栏等固定宽度的按钮只缩放超出的文字。
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: TextStyle(
                        color: textColor,
                        fontSize: size,
                        fontWeight: active || fg != null
                            ? FontWeight.w600
                            : FontWeight.w500,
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
}

class Segments extends StatelessWidget {
  const Segments(
    this.labels,
    this.selected,
    this.onSelect, {
    super.key,
    this.horizontal = 11,
    this.height = 29,
  });
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final double horizontal, height;
  @override
  Widget build(BuildContext context) => Panel(
    radius: 100,
    padding: const EdgeInsets.all(4),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, label) in labels.indexed)
          Pill(
            label,
            active: i == selected,
            bg: i == selected
                ? context.palette.action
                : context.palette.surface,
            horizontal: horizontal,
            height: height,
            onTap: () => onSelect(i),
          ),
      ],
    ),
  );
}

class Strip extends StatelessWidget {
  const Strip(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(spacing: 6, children: children),
  );
}

class LedgerIcon extends StatelessWidget {
  const LedgerIcon({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .3),
    child: SvgPicture.asset(
      'assets/porcelain-book.svg',
      width: size,
      height: size,
      excludeFromSemantics: true,
    ),
  );
}

class BadgeIcon extends StatelessWidget {
  const BadgeIcon(this.icon, {super.key, this.size = 40, this.color, this.bg});
  final IconData icon;
  final double size;
  final Color? color, bg;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: bg ?? context.palette.mist,
      borderRadius: BorderRadius.circular(size * .3),
    ),
    child: Icon(icon, color: color ?? context.palette.accent, size: size * .55),
  );
}

class CatIcon extends StatelessWidget {
  const CatIcon(this.code, {super.key, this.size = 40});
  final String code;
  final double size;
  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final e = Catalog.icons[code]!;
    final (fg, bg) = switch (e.tone) {
      'warm' => (colors.expense, colors.peach),
      'mint' => (colors.income, colors.mint),
      'ink' => (colors.ink, colors.pale),
      _ => (colors.accent, colors.mist),
    };
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * .28),
      ),
      child: SvgPicture.string(
        colors.categorySvg(e.svg),
        width: size * .61,
        height: size * .61,
        theme: SvgTheme(currentColor: fg),
        excludeFromSemantics: true,
      ),
    );
  }
}

class Heading extends StatelessWidget {
  const Heading(
    this.title, {
    super.key,
    this.subtitle,
    this.trailing,
    this.onBack,
  });
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (onBack != null) ...[RoundBack(onBack), gap(10)],
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            fit(title, context.palette.strong.copyWith(fontSize: 20)),
            if (subtitle != null)
              Text(
                subtitle!,
                style: context.palette.small,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
      if (trailing != null) ...[gap(6), trailing!],
    ],
  );
}

class RoundBack extends StatelessWidget {
  const RoundBack([this.action, Key? key]) : super(key: key);
  final VoidCallback? action;
  @override
  Widget build(BuildContext context) => Material(
    color: context.palette.surface,
    shape: CircleBorder(side: BorderSide(color: context.palette.line)),
    child: BackButton(
      color: context.palette.ink,
      onPressed: action,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(38),
        minimumSize: const Size.square(38),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        iconSize: 19,
      ),
    ),
  );
}

class SearchBox extends StatelessWidget {
  const SearchBox(this.controller, this.hint, this.onChange, {super.key});
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChange;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChange,
    style: const TextStyle(fontSize: 13),
    onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
    decoration: InputDecoration(
      prefixIcon: const Icon(Icons.search, size: 19),
      prefixIconConstraints: const BoxConstraints(minWidth: 38),
      hintText: hint,
      filled: true,
      fillColor: context.palette.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      isDense: true,
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: '清空搜索',
              icon: const Icon(Icons.cancel_outlined, size: 17),
              onPressed: () {
                controller.clear();
                onChange('');
              },
            ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(40),
        borderSide: BorderSide(color: context.palette.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(40),
        borderSide: BorderSide(color: context.palette.accent),
      ),
    ),
  );
}

/// 限制单栏页面宽度。启用 [extendBottom] 时，子布局负责避开底部手势区。
class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.child, this.extendBottom = false});
  final Widget child;
  final bool extendBottom;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: !extendBottom,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SizedBox.expand(child: child),
        ),
      ),
    ),
  );
}

void toast(BuildContext context, String text) {
  if (!context.mounted) return;
  final overlay = Overlay.of(context);
  final entry = OverlayEntry(
    builder: (ctx) => Positioned(
      top: MediaQuery.paddingOf(ctx).top + 62,
      left: 22,
      right: 22,
      child: IgnorePointer(
        child: Center(
          child: Material(
            color: ctx.palette.action,
            elevation: 4,
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Text(
                text,
                style: ctx.palette.small.copyWith(color: ctx.palette.onAction),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  Future.delayed(const Duration(milliseconds: 1550), () {
    if (entry.mounted) entry.remove();
  });
}

String errorText(Object e) =>
    e is FormatException ? e.message : '操作失败，请检查文件和可用空间后重试';

/// 短表单和确认操作在可用区域居中。键盘与系统边距由 Dialog 统一处理。
Future<T?> ledgerDialog<T>(
  BuildContext context, {
  required String title,
  required Widget icon,
  required WidgetBuilder body,
}) {
  FocusScope.of(context).unfocus();
  return showDialog<T>(
    context: context,
    barrierColor: const Color(0x5c111827),
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Panel(
          radius: 26,
          padding: EdgeInsets.zero,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    icon,
                    gap(10),
                    Expanded(
                      child: Text(
                        title,
                        style: ctx.palette.strong.copyWith(fontSize: 17),
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      iconSize: 19,
                      color: ctx.palette.muted,
                      style: IconButton.styleFrom(
                        backgroundColor: ctx.palette.canvas,
                        minimumSize: const Size.square(34),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => Navigator.maybePop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                gap(16),
                body(ctx),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class DialogActions extends StatelessWidget {
  const DialogActions(
    this.label,
    this.submit, {
    super.key,
    this.destructive = false,
    this.secondary = '取消',
    this.onSecondary,
  });
  final String label, secondary;
  final VoidCallback? submit, onSecondary;
  final bool destructive;
  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: [
      Expanded(
        child: Pill(
          secondary,
          height: 44,
          size: 14,
          horizontal: 6,
          bg: context.palette.pale,
          fg: context.palette.ink,
          onTap: onSecondary ?? () => Navigator.pop(context),
        ),
      ),
      Expanded(
        child: Pill(
          label,
          height: 44,
          size: 14,
          horizontal: 6,
          bg: destructive ? context.palette.danger : context.palette.action,
          fg: destructive ? context.palette.onDanger : context.palette.onAction,
          onTap: submit,
        ),
      ),
    ],
  );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String description, {
  String action = '确认删除',
  String secondary = '取消',
  bool destructive = true,
  Widget? summary,
}) async =>
    await ledgerDialog<bool>(
      context,
      title: title,
      icon: Builder(
        builder: (ctx) => BadgeIcon(
          destructive
              ? Icons.warning_amber_rounded
              : Icons.info_outline_rounded,
          size: 34,
          bg: destructive ? ctx.palette.peach : ctx.palette.mist,
          color: destructive ? ctx.palette.expense : ctx.palette.accent,
        ),
      ),
      body: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (summary != null) ...[summary, gap(10)],
          Text(description, style: ctx.palette.small.copyWith(fontSize: 14)),
          gap(18),
          DialogActions(
            action,
            () => Navigator.pop(ctx, true),
            secondary: secondary,
            destructive: destructive,
          ),
        ],
      ),
    ) ??
    false;

/// 记账队列、明细左滑和详情页都显示同一笔流水的信息，再由用户确认。
Future<bool> confirmDeleteBill(
  BuildContext context,
  Book book,
  Tx tx, {
  bool canUndo = false,
}) {
  final c = book.cat(tx.categoryId);
  return confirm(
    context,
    '删除这笔${tx.income ? '收入' : '支出'}？',
    canUndo ? '离开记账页前，可以撤销最近一次删除。' : '删除后无法撤销。',
    summary: Builder(
      builder: (ctx) => Panel(
        color: ctx.palette.canvas,
        radius: 16,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            CatIcon(c.icon, size: 34),
            gap(9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          c.name,
                          style: ctx.palette.strong,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      gap(4),
                      Expanded(
                        child: fit(
                          money(tx.cents, signed: tx.income),
                          ctx.palette.figure(
                            15,
                            tx.income ? ctx.palette.income : ctx.palette.ink,
                          ),
                          alignment: Alignment.centerRight,
                        ),
                      ),
                    ],
                  ),
                  gap(3),
                  Text(
                    '${isoDay(tx.date)}  ${clock(tx.date)}',
                    style: ctx.palette.small,
                  ),
                  if (tx.note.isNotEmpty)
                    Text(
                      tx.note,
                      style: ctx.palette.small,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<T?> sheet<T>(
  BuildContext context,
  String title,
  Widget child, {
  bool enableDrag = true,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
  ),
  enableDrag: enableDrag,
  showDragHandle: enableDrag,
  builder: (ctx) => Padding(
    padding: EdgeInsets.only(
      top: enableDrag ? 0 : 16,
      bottom: MediaQuery.viewInsetsOf(ctx).bottom,
    ),
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: ctx.palette.strong.copyWith(fontSize: 18),
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.maybePop(ctx),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            gap(10),
            child,
          ],
        ),
      ),
    ),
  ),
);
