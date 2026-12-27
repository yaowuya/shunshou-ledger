import 'package:flutter/material.dart';

// 白瓷原稿的色值也供现有的验收用例直接比对。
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

const porcelain = LedgerPalette._(
  canvas: canvas,
  surface: white,
  pale: pale,
  line: line,
  divider: line,
  ink: ink,
  muted: muted,
  accent: blue,
  mist: mist,
  income: green,
  mint: mint,
  expense: orange,
  peach: peach,
  action: ink,
  onAction: white,
  onAccent: white,
  danger: orange,
  gradientMiddle: white,
  gradientEnd: mist,
  chart: [blue, orange, Color(0xff783da3), green],
);

const night = LedgerPalette._(
  brightness: Brightness.dark,
  canvas: Color(0xff101417),
  surface: Color(0xff1b232e),
  pale: Color(0xff283342),
  line: Color(0xff364355),
  divider: Color(0xff313b48),
  ink: Color(0xfff0f4f9),
  muted: Color(0xffb3bfce),
  accent: Color(0xffaacdff),
  mist: Color(0xff293e59),
  income: Color(0xff79dfbc),
  mint: Color(0xff153e38),
  expense: Color(0xffffb586),
  peach: Color(0xff493024),
  action: Color(0xffd7e8ff),
  onAction: Color(0xff10233a),
  onAccent: Color(0xff112844),
  danger: Color(0xffac3829),
  gradientMiddle: Color(0xff1e2937),
  gradientEnd: Color(0xff22354c),
  chart: [
    Color(0xff338ced),
    Color(0xffe76624),
    Color(0xff9867d4),
    Color(0xff00a888),
  ],
);

const cartoon = LedgerPalette._(
  canvas: Color(0xffffdf54),
  surface: Color(0xfffffdf5),
  pale: Color(0xfffff1bb),
  line: Color(0xff31291c),
  divider: Color(0xffe0d8c3),
  ink: Color(0xff181814),
  muted: Color(0xff574e38),
  accent: Color(0xff174b6e),
  mist: Color(0xffbde4ff),
  income: Color(0xff00633f),
  mint: Color(0xffc4edaa),
  expense: Color(0xffa53815),
  peach: Color(0xffffb6cf),
  action: Color(0xff181814),
  onAction: Color(0xffffdf54),
  onAccent: Color(0xfffffdf5),
  danger: Color(0xffb03117),
  gradientMiddle: Color(0xfffff5c9),
  gradientEnd: Color(0xffffea93),
  chart: [
    Color(0xff2575bc),
    Color(0xffdf6231),
    Color(0xff9255ad),
    Color(0xff009584),
  ],
);

extension LedgerTheme on BuildContext {
  LedgerPalette get palette =>
      Theme.of(this).extension<LedgerPalette>() ?? porcelain;
}

@immutable
class LedgerPalette extends ThemeExtension<LedgerPalette> {
  const LedgerPalette._({
    this.brightness = Brightness.light,
    required this.canvas,
    required this.surface,
    required this.pale,
    required this.line,
    required this.divider,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.mist,
    required this.income,
    required this.mint,
    required this.expense,
    required this.peach,
    required this.action,
    required this.onAction,
    required this.onAccent,
    required this.danger,
    required this.gradientMiddle,
    required this.gradientEnd,
    required this.chart,
  });

  final Brightness brightness;
  final Color canvas, surface, pale, line, divider;
  final Color ink, muted, accent, mist, income, mint, expense, peach;
  final Color action, onAction, onAccent, danger, gradientMiddle, gradientEnd;
  final List<Color> chart;
  Color get onDanger => Colors.white;
  Color get clearKey => this == cartoon ? peach : pale;
  Color get operatorKey => this == cartoon ? mist : pale;
  Color get selectedTile => this == cartoon ? canvas : mist;
  Color get selectedBorder => this == cartoon ? ink : accent;
  Color get selectedTileForDock => this == cartoon ? canvas : pale;
  Color get progress => this == cartoon ? const Color(0xffff652e) : accent;

  // SVG 的轮廓使用 currentColor，原图中还有四种写死的双色填充。
  String categorySvg(String svg) {
    if (this == porcelain) return svg;
    final dark = brightness == Brightness.dark;
    return svg
        .replaceAll('#BAC8FF', dark ? '#5579A1' : '#76C1E8')
        .replaceAll('#FDBA74', dark ? '#995934' : '#FF8B48')
        .replaceAll('#A7F3D0', dark ? '#34836F' : '#68B883')
        .replaceAll('#D8DCE3', dark ? '#566576' : '#F0D477');
  }

  LinearGradient get gradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [surface, gradientMiddle, gradientEnd],
    stops: const [0, .44, 1],
  );

  TextStyle get small => TextStyle(fontSize: 12, color: muted, height: 1.45);
  TextStyle get strong =>
      TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ink);
  TextStyle figure(double size, [Color? color]) => TextStyle(
    fontSize: size,
    fontFamily: 'Jakarta',
    fontWeight: FontWeight.w800,
    color: color ?? ink,
    letterSpacing: size > 24 ? -.6 : -.15,
    height: 1.25,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  TextStyle mono([Color? color, double size = 12]) => TextStyle(
    fontSize: size,
    color: color ?? muted,
    fontFamily: 'DMMono',
    fontWeight: FontWeight.w500,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  // 切换整套预设，不混合不同主题的文字和背景色。
  @override
  LedgerPalette copyWith() => this;
  @override
  LedgerPalette lerp(LedgerPalette? other, double t) =>
      t < .5 ? this : other ?? this;
}
