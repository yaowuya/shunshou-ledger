import 'package:flutter/material.dart';

import 'studio.dart';
import 'ui.dart';

/// 底色延伸到手势区；只有手势区上方的按钮可点。
class StudioDock extends StatelessWidget {
  const StudioDock({super.key, required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;

  static double _barHeight(BuildContext context) =>
      MediaQuery.sizeOf(context).height < 708 ? 61 : 66;

  /// 页面需要为底栏预留的总高度，包含系统底部安全区。
  static double height(BuildContext context) =>
      _barHeight(context) + MediaQuery.paddingOf(context).bottom;

  static const _items = [
    ('概览', 'home'),
    ('明细', 'bills'),
    ('记一笔', 'add'),
    ('统计', 'stats'),
    ('设置', 'settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    Widget item(int i) {
      final (label, icon) = _items[i];
      final add = i == 2;
      final active = i == index;
      final fg = add
          ? colors.onAction
          : active
          ? colors.accent
          : colors.muted;
      final radius = BorderRadius.circular(
        add ? (colors == weekendReceipt ? 9 : 42) : 14,
      );
      return Expanded(
        flex: add ? 158 : 100,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: add ? 2 : .5),
          child: Semantics(
            button: true,
            selected: active,
            child: Material(
              key: ValueKey('studio-nav-$i'),
              color: add ? colors.action : colors.surface,
              borderRadius: radius,
              child: InkWell(
                onTap: () => onTap(i),
                borderRadius: radius,
                child: Container(
                  height: add ? 45 : 50,
                  padding: EdgeInsets.symmetric(
                    horizontal: add ? 4 : 1,
                    vertical: 2,
                  ),
                  alignment: Alignment.center,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Flex(
                      direction: add ? Axis.horizontal : Axis.vertical,
                      mainAxisSize: MainAxisSize.min,
                      spacing: 3,
                      children: [
                        StudioIcon(icon, color: fg),
                        Text(
                          label,
                          style: TextStyle(
                            color: fg,
                            fontSize: add ? 14 : 12,
                            height: 1.2,
                            fontWeight: active || add
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final vertical = (_barHeight(context) - 51) / 2;
    return Container(
      padding: EdgeInsets.fromLTRB(
        6,
        vertical,
        6,
        vertical + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.divider)),
      ),
      child: Row(children: [for (var i = 0; i < _items.length; i++) item(i)]),
    );
  }
}
