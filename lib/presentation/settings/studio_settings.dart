import 'package:flutter/material.dart';

import '../../application/appearance.dart';
import '../../domain/ledger.dart';
import '../shared/studio.dart';
import '../shared/ui.dart';

/// 显示账本自创建以来的天数、流水和分类数，点击后交给账本选择器切换或新建。
class StudioCurrentBook extends StatelessWidget {
  const StudioCurrentBook(this.book, this.age, this.onTap, {super.key});

  final Book book;
  final int age;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final caption = colors.small.copyWith(fontSize: 13, height: 1.65);
    return Semantics(
      button: true,
      hint: '点击切换或新建账本',
      child: Material(
        color: colors.heroColor,
        borderRadius: BorderRadius.circular(colors.cardRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).width < 356 ? 15 : 18,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '当前账本',
                        style: colors.strong.copyWith(
                          fontWeight: FontWeight.w600,
                          height: 1.6,
                        ),
                      ),
                    ),
                    Expanded(
                      child: fit(
                        '$age 天',
                        caption,
                        alignment: Alignment.centerRight,
                      ),
                    ),
                    gap(4),
                    StudioIcon('right', size: 16, color: colors.muted),
                  ],
                ),
                Text(
                  book.name,
                  style: colors.strong.copyWith(fontSize: 22, height: 1.4),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                gap(6),
                Text(
                  '${book.rows.length} 笔记录 · ${book.leaves.length} 个子分类',
                  style: caption,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 将同组设置放在同一张卡内，相邻两项之间只显示一条分隔线。
class StudioSettingsGroup extends StatelessWidget {
  const StudioSettingsGroup(this.rows, {super.key});
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final padding = MediaQuery.sizeOf(context).width < 356 ? 12.0 : 16.0;
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(colors.cardRadius),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 1, horizontal: padding),
        child: Column(
          children: [
            for (final (i, row) in rows.indexed) ...[
              if (i > 0) const Divider(height: 1),
              row,
            ],
          ],
        ),
      ),
    );
  }
}

/// 设置行同时支持导航与开关；传入 [toggled] 时向读屏报告开关状态。
class StudioSetting extends StatelessWidget {
  const StudioSetting(
    this.label, {
    super.key,
    required this.onTap,
    this.value,
    this.detail,
    this.warning = false,
    this.arrow = true,
    this.toggled,
  });

  final String label;
  final VoidCallback onTap;
  final String? value, detail;
  final bool warning, arrow;
  final bool? toggled;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final style = colors.strong.copyWith(fontWeight: FontWeight.w400);
    return Semantics(
      button: true,
      toggled: toggled,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 59),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: style),
                    if (detail != null)
                      Text(
                        detail!,
                        style: colors.small.copyWith(
                          color: warning ? colors.expense : colors.muted,
                        ),
                      ),
                  ],
                ),
              ),
              if (value != null) ...[
                gap(6),
                Expanded(
                  child: fit(
                    value!,
                    style.copyWith(color: colors.muted),
                    alignment: Alignment.centerRight,
                  ),
                ),
              ],
              if (arrow) ...[
                gap(4),
                StudioIcon('right', size: 16, color: colors.muted),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 预览候选主题。跟随系统时同时展示浅色和深色，不固定为当前亮度。
class StudioAppearanceChoice extends StatelessWidget {
  const StudioAppearanceChoice(this.mode, this.active, this.onTap, {super.key});

  final Appearance mode;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final palette = mode.fixedPalette;
    final swatches = palette == null
        ? [porcelain.surface, porcelain.accent, night.canvas]
        : [
            palette.isStudio ? palette.heroColor : palette.canvas,
            palette.accent,
            switch (mode) {
              Appearance.midnight => palette.line,
              Appearance.receipt => palette.ink,
              _ => palette.surface,
            },
          ];
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.line)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 42,
              height: 16,
              child: Stack(
                children: [
                  for (final (index, color) in swatches.indexed)
                    Positioned(
                      left: index * 13,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: colors.ink.withValues(alpha: .12),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            gap(10),
            Expanded(
              child: Text(
                mode.label,
                style: colors.strong.copyWith(fontWeight: FontWeight.w500),
              ),
            ),
            if (active) Text('已选', style: colors.small.copyWith(fontSize: 14)),
            gap(4),
            const StudioIcon('right', size: 15),
          ],
        ),
      ),
    );
  }
}

/// 预算和主题选择共用原型的无徽标短表单，原版沿用原弹窗。
Future<T?> settingsDialog<T>(
  BuildContext context, {
  required String title,
  required Widget icon,
  required WidgetBuilder body,
}) {
  if (!context.palette.isStudio) {
    return ledgerDialog<T>(context, title: title, icon: icon, body: body);
  }
  FocusScope.of(context).unfocus();
  return showDialog<T>(
    context: context,
    barrierColor: const Color(0x66101417),
    builder: (ctx) => Dialog(
      backgroundColor: ctx.palette.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.all(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 13, 18, 20),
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
                    icon: const StudioIcon('close'),
                  ),
                ],
              ),
              gap(12),
              body(ctx),
            ],
          ),
        ),
      ),
    ),
  );
}
