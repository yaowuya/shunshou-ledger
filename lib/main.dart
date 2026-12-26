import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';

import 'analytics.dart';
import 'appearance.dart';
import 'bills.dart';
import 'entry.dart';
import 'filter.dart';
import 'ledger.dart';
import 'overview.dart';
import 'settings.dart';
import 'store.dart';
import 'ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Directory? directory;
  try {
    directory = await getApplicationSupportDirectory();
    Catalog.load(await rootBundle.loadString('assets/categories.json'));
    final store = await LedgerStore.open(directory);
    runApp(LedgerApp(store: store));
  } catch (_) {
    runApp(
      _ThemedApp(
        appearance: directory == null
            ? AppearancePreference.memory()
            : await AppearancePreference.open(directory),
        home: Builder(
          builder: (context) {
            final colors = context.palette;
            return Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(30),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.folder_off_outlined,
                        color: colors.expense,
                        size: 36,
                      ),
                      gap(18),
                      Text('暂时无法打开账本', style: colors.strong),
                      gap(8),
                      const Text(
                        '已保留本地文件。请检查可用空间或恢复有效的账本文件后重试。',
                        textAlign: TextAlign.center,
                      ),
                      gap(14),
                      FilledButton(onPressed: main, child: const Text('重新打开')),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class LedgerApp extends StatelessWidget {
  const LedgerApp({super.key, required this.store});
  final LedgerStore store;
  @override
  Widget build(BuildContext context) => _ThemedApp(
    appearance: store.appearance,
    home: _Shell(store: store),
  );
}

class _ThemedApp extends StatelessWidget {
  const _ThemedApp({required this.appearance, required this.home});
  final AppearancePreference appearance;
  final Widget home;

  static final _light = _theme(porcelain);
  static final _dark = _theme(night);
  static final _cartoon = _theme(cartoon);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Appearance>(
    valueListenable: appearance,
    child: home,
    builder: (context, mode, child) => MaterialApp(
      title: '顺手记',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: mode == Appearance.cartoon ? _cartoon : _light,
      darkTheme: _dark,
      themeMode: mode == Appearance.cartoon
          ? ThemeMode.light
          : ThemeMode.system,
      themeAnimationDuration: Duration.zero,
      builder: (context, content) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              ),
          child: content!,
        );
      },
      home: child,
    ),
  );
}

ThemeData _theme(LedgerPalette colors) {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: colors.accent,
        brightness: colors.brightness,
      ).copyWith(
        primary: colors.accent,
        onPrimary: colors.onAccent,
        onSurface: colors.ink,
        surface: colors.surface,
        error: colors.expense,
      );
  return ThemeData(
    useMaterial3: true,
    extensions: [colors],
    scaffoldBackgroundColor: colors.canvas,
    colorScheme: scheme,
    dividerTheme: DividerThemeData(color: colors.divider, thickness: 1),
    bottomSheetTheme: BottomSheetThemeData(
      modalBackgroundColor: colors.surface,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: colors.action,
        foregroundColor: colors.onAction,
        minimumSize: const Size(72, 44),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.canvas,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: colors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: colors.accent, width: 1.3),
      ),
      hintStyle: colors.small.copyWith(fontSize: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: colors.line),
      ),
    ),
  );
}

class _Shell extends StatefulWidget {
  const _Shell({required this.store});
  final LedgerStore store;
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> with WidgetsBindingObserver {
  int index = 0, lens = 0, period = 2;
  BillsQuery? drilldown;
  Timer? midnight;
  late DateTime _lastRefresh;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    schedule();
  }

  void schedule() {
    midnight?.cancel();
    // 这个时间只作刷新标记，日期仍取设备当前值，兼容前台校时。
    _lastRefresh = DateTime.now();
    midnight = Timer(
      DateTime(
        _lastRefresh.year,
        _lastRefresh.month,
        _lastRefresh.day + 1,
      ).difference(_lastRefresh),
      () {
        if (mounted) setState(schedule);
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(schedule);
    }
  }

  @override
  void dispose() {
    midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void nav(int next, {int initialLens = 0, int initialPeriod = 2}) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (next == 2) {
      openEntry(context, widget.store);
      return;
    }
    setState(() {
      drilldown = null;
      // 点回来源标签时只关闭明细，保留从概览带入的统计视角和期间。
      if (next == index) return;
      index = next;
      lens = initialLens;
      period = initialPeriod;
    });
  }

  // 暂时覆盖当前页，返回明细来源时保留滚动位置、时间范围和图表选中项。
  void bills(BillsQuery filter) => setState(() => drilldown = filter);
  void goBack() {
    if (drilldown != null) {
      setState(() => drilldown = null);
    } else {
      nav(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final colors = context.palette;
    final activeIndex = drilldown == null ? index : 1;
    // Scaffold 调整正文高度后会移除内部键盘边距，在外层判断底栏是否可见。
    final showNavigation = MediaQuery.viewInsetsOf(context).bottom == 0;
    return PopScope(
      canPop: index == 0 && drilldown == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) goBack();
      },
      child: PageFrame(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) => Stack(
            children: [
              Positioned.fill(
                bottom: showNavigation ? 78 : 0,
                child: KeyedSubtree(
                  key: ValueKey(store.book.id),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Offstage(
                        offstage: drilldown != null,
                        child: switch (index) {
                          1 => BillsPage(
                            store: store,
                            initial: const BillsQuery(),
                          ),
                          3 => AnalyticsPage(
                            book: store.book,
                            onBills: bills,
                            initialLens: lens,
                            initialPeriod: period,
                          ),
                          4 => SettingsPage(store: store, onHome: () => nav(0)),
                          _ => Overview(
                            lastRefresh: _lastRefresh,
                            store: store,
                            onBills: bills,
                            onAnalytics: (l, p) =>
                                nav(3, initialLens: l, initialPeriod: p),
                            onSettings: () => nav(4),
                            onBudget: () => showBudget(context, store),
                          ),
                        },
                      ),
                      if (drilldown != null)
                        BillsPage(
                          store: store,
                          initial: drilldown!,
                          onBack: goBack,
                        ),
                    ],
                  ),
                ),
              ),
              if (showNavigation)
                Positioned(
                  bottom: 16,
                  left: 10,
                  right: 10,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: Material(
                        color: colors.surface,
                        elevation: 9,
                        shadowColor: const Color(0x400d1831),
                        shape: StadiumBorder(
                          side: BorderSide(color: colors.line),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 6,
                          ),
                          child: Row(
                            children: [
                              for (final (i, s) in [
                                '概览',
                                '明细',
                                '记一笔',
                                '统计',
                                '设置',
                              ].indexed)
                                Expanded(
                                  flex: i == 2 ? 17 : 10,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 1,
                                    ),
                                    child: Pill(
                                      s,
                                      height: 42,
                                      size: 13,
                                      horizontal: 0,
                                      bg: i == 2
                                          ? colors.action
                                          : i == activeIndex
                                          ? colors.selectedTileForDock
                                          : colors.surface,
                                      fg: i == 2
                                          ? colors.onAction
                                          : i == activeIndex
                                          ? colors.ink
                                          : colors.muted,
                                      active: i == activeIndex,
                                      icon: i == 2 ? Icons.add : null,
                                      onTap: () => nav(i),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
