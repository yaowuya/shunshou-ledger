import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';

import 'analytics.dart';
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
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
    ),
  );
  try {
    Catalog.load(await rootBundle.loadString('assets/categories.json'));
    final store = await LedgerStore.open(
      await getApplicationSupportDirectory(),
    );
    runApp(LedgerApp(store: store));
  } catch (_) {
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(30),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.folder_off_outlined,
                    color: orange,
                    size: 36,
                  ),
                  gap(18),
                  const Text('暂时无法打开账本', style: strong),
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
        ),
      ),
    );
  }
}

class LedgerApp extends StatelessWidget {
  const LedgerApp({super.key, required this.store});
  final LedgerStore store;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '顺手记',
    debugShowCheckedModeBanner: false,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: canvas,
      colorScheme: ColorScheme.fromSeed(
        seedColor: blue,
      ).copyWith(primary: blue, onSurface: ink, surface: white, error: orange),
      dividerTheme: const DividerThemeData(color: line, thickness: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ink,
          foregroundColor: white,
          minimumSize: const Size(72, 44),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: small.copyWith(fontSize: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: line),
        ),
      ),
    ),
    home: _Shell(store: store),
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
  BillsQuery query = const BillsQuery();
  Timer? midnight;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    schedule();
  }

  void schedule() {
    midnight?.cancel();
    final d = DateTime.now();
    midnight = Timer(DateTime(d.year, d.month, d.day + 1).difference(d), () {
      if (mounted) {
        setState(() {});
        schedule();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {});
      schedule();
    }
  }

  @override
  void dispose() {
    midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void nav(
    int next, {
    BillsQuery filter = const BillsQuery(),
    int initialLens = 0,
    int initialPeriod = 2,
  }) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (next == 2) {
      openEntry(context, widget.store);
      return;
    }
    setState(() {
      index = next;
      query = filter;
      lens = initialLens;
      period = initialPeriod;
    });
  }

  void bills(BillsQuery filter) => nav(1, filter: filter);
  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return PopScope(
      canPop: index == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) nav(0);
      },
      child: PageFrame(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) => Stack(
            children: [
              Positioned.fill(
                bottom: MediaQuery.viewInsetsOf(context).bottom == 0 ? 78 : 0,
                child: KeyedSubtree(
                  key: ValueKey(store.book.id),
                  child: switch (index) {
                    1 => BillsPage(store: store, initial: query),
                    3 => AnalyticsPage(
                      book: store.book,
                      onBills: bills,
                      initialLens: lens,
                      initialPeriod: period,
                    ),
                    4 => SettingsPage(store: store, onHome: () => nav(0)),
                    _ => Overview(
                      store: store,
                      onBills: bills,
                      onAnalytics: (l, p) =>
                          nav(3, initialLens: l, initialPeriod: p),
                      onSettings: () => nav(4),
                      onBudget: () => showBudget(context, store),
                    ),
                  },
                ),
              ),
              if (MediaQuery.viewInsetsOf(context).bottom == 0)
                Positioned(
                  bottom: 16,
                  left: 10,
                  right: 10,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: Material(
                        color: white,
                        elevation: 9,
                        shadowColor: const Color(0x400d1831),
                        shape: const StadiumBorder(
                          side: BorderSide(color: line),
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
                                          ? ink
                                          : i == index
                                          ? pale
                                          : white,
                                      fg: i == 2
                                          ? white
                                          : i == index
                                          ? ink
                                          : muted,
                                      active: i == index,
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
