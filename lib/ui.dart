import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'ledger.dart';

const ink = Color(0xff111315),
    muted = Color(0xff616873),
    blue = Color(0xff3b5bdb),
    mist = Color(0xffeef2ff),
    canvas = Color(0xfff6f7fa),
    line = Color(0xffe4e7ed),
    pale = Color(0xfff1f3f6),
    green = Color(0xff047857),
    mint = Color(0xffe6f7f0),
    orange = Color(0xffc2410c),
    peach = Color(0xfffff0e6),
    white = Colors.white;
const gradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [white, white, mist],
  stops: [0, .44, 1],
);
const screenPadding = EdgeInsets.fromLTRB(16, 18, 16, 20);
const small = TextStyle(fontSize: 12, color: muted, height: 1.45);
const strong = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ink);
TextStyle figure(double size, [Color color = ink]) => TextStyle(
  fontSize: size,
  fontFamily: 'Jakarta',
  fontWeight: FontWeight.w800,
  color: color,
  letterSpacing: size > 24 ? -.6 : -.15,
  height: 1.25,
  fontFeatures: const [FontFeature.tabularFigures()],
);
TextStyle mono([Color color = muted, double size = 12]) => TextStyle(
  fontSize: size,
  color: color,
  fontFamily: 'DMMono',
  fontWeight: FontWeight.w500,
  fontFeatures: const [FontFeature.tabularFigures()],
);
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
    this.color = white,
    this.border = line,
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool hero;
  final Color color, border;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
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
        color: color,
        borderRadius: r,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: r,
            border: Border.all(color: border),
            gradient: hero ? gradient : null,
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
    final textColor = fg ?? (active ? (accent ? blue : white) : muted);
    return Semantics(
      button: onTap != null,
      selected: active,
      child: Material(
        color: bg ?? (active ? (accent ? mist : ink) : white),
        animationDuration: const Duration(milliseconds: 100),
        shape: StadiumBorder(
          side: BorderSide(
            color: active && accent
                ? blue
                : bg != null || active
                ? Colors.transparent
                : line,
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
                Text(
                  label,
                  style: TextStyle(
                    color: textColor,
                    fontSize: size,
                    fontWeight: active || fg != null
                        ? FontWeight.w600
                        : FontWeight.w500,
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
            bg: i == selected ? ink : white,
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

class BadgeIcon extends StatelessWidget {
  const BadgeIcon(
    this.icon, {
    super.key,
    this.size = 40,
    this.color = blue,
    this.bg = mist,
  });
  final IconData icon;
  final double size;
  final Color color, bg;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(size * .3),
    ),
    child: Icon(icon, color: color, size: size * .55),
  );
}

class CatIcon extends StatelessWidget {
  const CatIcon(this.code, {super.key, this.size = 40});
  final String code;
  final double size;
  @override
  Widget build(BuildContext context) {
    final e = Catalog.icons[code]!;
    final (fg, bg) = switch (e.tone) {
      'warm' => (orange, peach),
      'mint' => (green, mint),
      'ink' => (ink, pale),
      _ => (blue, mist),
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
        e.svg,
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
            fit(title, strong.copyWith(fontSize: 20)),
            if (subtitle != null)
              Text(
                subtitle!,
                style: small,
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
    color: white,
    shape: const CircleBorder(side: BorderSide(color: line)),
    child: BackButton(
      color: ink,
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
      fillColor: white,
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
        borderSide: const BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(40),
        borderSide: const BorderSide(color: blue),
      ),
    ),
  );
}

class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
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
            color: ink,
            elevation: 4,
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Text(
                text,
                style: small.copyWith(color: white),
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
Future<bool> confirm(
  BuildContext context,
  String title,
  String description, {
  String action = '确认删除',
}) async =>
    (await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: white,
        title: Text(title, style: strong.copyWith(fontSize: 18)),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: orange),
            child: Text(action),
          ),
        ],
      ),
    )) ??
    false;
Future<T?> sheet<T>(BuildContext context, String title, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: white,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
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
                      child: Text(title, style: strong.copyWith(fontSize: 18)),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.pop(ctx),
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
