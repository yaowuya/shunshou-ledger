import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../domain/ledger.dart';
import 'studio_icons.dart';
import 'ui.dart';

/// 四款交互主题共用原型的字号、线性图标和页头。原版与卡通不走这套布局。
extension StudioStyle on LedgerPalette {
  bool get isStudio =>
      this == mintSpace ||
      this == midnightBeat ||
      this == blueCoast ||
      this == weekendReceipt;
  double get cardRadius => this == weekendReceipt ? 10 : 20;
  Color get heroColor => this == mintSpace
      ? const Color(0xffc9f6dd)
      : this == blueCoast
      ? const Color(0xffbfdefc)
      : surface;
}

/// 交互主题页面的水平留白；窄屏优先给流水和金额留出空间。
double studioInset(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 356 ? 12 : 18;

/// 金额可见性只在当前会话中共享。放在 Navigator 上方，详情页和弹层也能响应。
class AmountPrivacy extends StatefulWidget {
  const AmountPrivacy({super.key, required this.child});
  final Widget child;
  @override
  State<AmountPrivacy> createState() => _AmountPrivacyState();
}

class _AmountPrivacyState extends State<AmountPrivacy> {
  bool hidden = false;
  @override
  Widget build(BuildContext context) => _Privacy(
    hidden: hidden,
    toggle: () => setState(() => hidden = !hidden),
    child: widget.child,
  );
}

class _Privacy extends InheritedWidget {
  const _Privacy({
    required this.hidden,
    required this.toggle,
    required super.child,
  });
  final bool hidden;
  final VoidCallback toggle;
  @override
  bool updateShouldNotify(_Privacy oldWidget) => hidden != oldWidget.hidden;
}

/// 统一处理交互主题的金额遮挡。只影响展示，不改动录入框、账本或备份。
extension AmountDisplay on BuildContext {
  bool get amountsHidden =>
      palette.isStudio &&
      (dependOnInheritedWidgetOfExactType<_Privacy>()?.hidden ?? false);

  /// 切换当前会话内所有页面的显示状态，不写入外观偏好。
  void toggleAmounts() => getInheritedWidgetOfExactType<_Privacy>()?.toggle();

  /// 输入单位为分。隐藏时连同正负号一起遮挡；原版沿用原有格式。
  String displayMoney(int cents, {bool signed = false, bool whole = false}) {
    if (amountsHidden) return '¥••••';
    final value = money(cents, signed: signed, whole: whole);
    return palette.isStudio ? value.replaceFirst('-', '−') : value;
  }
}

/// 按 [studioIcons] 中的名称绘制操作图标；按钮本身提供读屏标签。
class StudioIcon extends StatelessWidget {
  const StudioIcon(this.name, {super.key, this.size = 19, this.color});
  final String name;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => SvgPicture.string(
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.75">${studioIcons[name]!}</svg>',
    theme: SvgTheme(currentColor: color ?? context.palette.ink),
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
}

/// 用已加载的分类图标库解析编号，只替换显示颜色，不修改账本里的图标映射。
class StudioCategoryIcon extends StatelessWidget {
  const StudioCategoryIcon(this.code, {super.key, this.size = 26, this.color});
  final String code;
  final double size;
  final Color? color;
  static final _fill = RegExp(r'#[\da-fA-F]{6}');
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fill = switch (palette) {
      midnightBeat => '#36412b',
      blueCoast => '#c6e2ff',
      weekendReceipt => '#ffd4c5',
      _ => '#e5f4ec',
    };
    return SvgPicture.string(
      Catalog.icons[code]!.svg.replaceAll(_fill, fill),
      theme: SvgTheme(currentColor: color ?? palette.accent),
      width: size,
      height: size,
      excludeFromSemantics: true,
    );
  }
}

/// 在页头切换金额显示，读屏提示描述下一次点击的效果。
class AmountVisibilityButton extends StatelessWidget {
  const AmountVisibilityButton({super.key});
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.amountsHidden ? '显示金额' : '隐藏金额',
    onPressed: context.toggleAmounts,
    icon: StudioIcon(context.amountsHidden ? 'off' : 'eye', size: 20),
  );
}

/// 容器页面通过 [onBack] 返回来源视图，独立路由未传回调时请求出栈。
class StudioHeader extends StatelessWidget {
  const StudioHeader(this.title, {super.key, this.onBack});
  final String title;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      minHeight: MediaQuery.sizeOf(context).height < 708 ? 54 : 62,
    ),
    child: Row(
      children: [
        IconButton(
          tooltip: '返回',
          onPressed: onBack ?? () => Navigator.maybePop(context),
          icon: const StudioIcon('left'),
        ),
        Expanded(
          child: fit(
            title,
            context.palette.strong.copyWith(fontSize: 20),
            alignment: Alignment.center,
          ),
        ),
        const AmountVisibilityButton(),
      ],
    ),
  );
}

/// 保持分和货币符号的字级差。长金额整体缩放，读屏仍读到完整金额。
class StudioAmount extends StatelessWidget {
  const StudioAmount(this.cents, {super.key, this.size = 36, this.color});
  final int cents;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final value = context.displayMoney(cents);
    final parts = value.split('¥');
    final number = parts.last.split('.');
    final style = context.palette.figure(size, color);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(
          style: style,
          children: [
            TextSpan(
              text: '${parts.first}¥',
              style: style.copyWith(fontSize: size * .65, letterSpacing: 1),
            ),
            TextSpan(text: number.first),
            if (number.length > 1)
              TextSpan(
                text: '.${number.last}',
                style: style.copyWith(fontSize: size * .7),
              ),
          ],
        ),
        maxLines: 1,
        semanticsLabel: value,
      ),
    );
  }
}

/// 概览与明细共用的流水内容。按金额排序时没有日期分组，须传 [showDate]。
class StudioTransaction extends StatelessWidget {
  const StudioTransaction({
    super.key,
    required this.book,
    required this.tx,
    this.showDate = false,
  });
  final Book book;
  final Tx tx;
  final bool showDate;
  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final small = MediaQuery.sizeOf(context).width < 360;
    final compact = MediaQuery.sizeOf(context).height < 708;
    final category = book.cat(tx.categoryId);
    final caption = [
      if (showDate) isoDay(tx.date),
      clock(tx.date),
      tx.note.isEmpty ? book.parent(tx).name : tx.note,
    ].join(' · ');
    return Container(
      constraints: BoxConstraints(minHeight: compact ? 60 : 69),
      padding: EdgeInsets.symmetric(vertical: compact ? 9 : 12),
      child: Row(
        children: [
          SizedBox(
            width: 31,
            child: Center(child: StudioCategoryIcon(category.icon)),
          ),
          gap(small ? 9 : 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  category.name,
                  style: colors.strong.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                gap(4),
                Text(
                  caption,
                  style: colors.small.copyWith(fontSize: small ? 12 : 13),
                  maxLines: showDate ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          gap(8),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * .34,
            ),
            child: fit(
              context.displayMoney(
                tx.income ? tx.cents : -tx.cents,
                signed: tx.income,
              ),
              colors.figure(
                small ? 14 : 16,
                tx.income ? colors.income : colors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
