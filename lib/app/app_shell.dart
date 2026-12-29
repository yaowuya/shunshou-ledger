import 'dart:async';

import 'package:flutter/material.dart';

import '../presentation/analytics/analytics_page.dart';
import '../presentation/analytics/studio_report.dart';
import '../presentation/shared/studio.dart';
import '../presentation/shared/studio_dock.dart';
import '../application/backup_controller.dart';
import '../application/baidu_backup.dart';
import '../presentation/bills/bills_page.dart';
import '../presentation/entry/entry_page.dart';
import '../domain/filter.dart';
import '../presentation/overview/overview_page.dart';
import '../presentation/settings/book_controls.dart';
import '../presentation/settings/settings_page.dart';
import '../application/ledger_store.dart';
import '../presentation/shared/ui.dart';

/// 顶层导航、临时明细栈与前台生命周期。
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.store, required this.backups});
  final LedgerStore store;
  final BackupController? backups;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int index = 0, lens = 0, period = 0;
  BillsQuery? drilldown;
  bool detailedStats = false;
  Timer? midnight;
  late DateTime _lastRefresh;
  BackupController? _backups;
  bool _checkOnOpen = true;

  @override
  void initState() {
    super.initState();
    final directory = widget.store.directory;
    _backups =
        widget.backups ??
        (directory == null
            ? null
            : BackupController(directory, baidu: BaiduBackups.fromBuild()));
    WidgetsBinding.instance.addObserver(this);
    schedule();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _opened();
      }
    });
  }

  // 与午夜刷新分开。短暂失焦只续做原检查，不重新读取日期、账本和授权。
  void _opened() {
    final controller = _backups;
    if (controller == null) return;
    if (!_checkOnOpen) {
      unawaited(controller.resumeInterrupted());
      return;
    }
    _checkOnOpen = false;
    unawaited(controller.onOpen(widget.store.books, DateTime.now()));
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
      _opened();
    } else {
      _backups?.suspend();
      if (state != AppLifecycleState.inactive) _checkOnOpen = true;
    }
  }

  @override
  void dispose() {
    if (widget.backups == null) {
      _backups?.dispose();
    } else {
      _backups?.suspend();
    }
    midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void nav(int next, {int initialLens = 0, int initialPeriod = 0}) {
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
      detailedStats = false;
      lens = initialLens;
      period = initialPeriod;
    });
  }

  // 暂时覆盖当前页，返回明细来源时保留滚动位置、时间范围和图表选中项。
  void bills(BillsQuery filter) => setState(() => drilldown = filter);
  void goBack() {
    if (drilldown != null) {
      setState(() => drilldown = null);
    } else if (index == 3 && detailedStats) {
      setState(() => detailedStats = false);
    } else {
      nav(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final colors = context.palette;
    final studio = colors.isStudio;
    final activeIndex = drilldown == null ? index : 1;
    // Scaffold 调整正文高度后会移除内部键盘边距，在外层判断底栏是否可见。
    final showNavigation = MediaQuery.viewInsetsOf(context).bottom == 0;
    return PopScope(
      canPop: index == 0 && drilldown == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) goBack();
      },
      child: PageFrame(
        extendBottom: studio && showNavigation,
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) => Stack(
            children: [
              Positioned.fill(
                bottom: !showNavigation
                    ? 0
                    : studio
                    ? StudioDock.height(context)
                    : 78,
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
                            initial: BillsQuery(currentMonth: studio),
                            onBack: studio ? goBack : null,
                          ),
                          3 when studio => Stack(
                            fit: StackFit.expand,
                            children: [
                              Offstage(
                                offstage: detailedStats,
                                child: StudioReport(
                                  book: store.book,
                                  onBills: bills,
                                  onBack: goBack,
                                  onBudget: () => showBudget(context, store),
                                  onMore: () =>
                                      setState(() => detailedStats = true),
                                ),
                              ),
                              if (detailedStats)
                                AnalyticsPage(
                                  book: store.book,
                                  onBills: bills,
                                  onBack: goBack,
                                ),
                            ],
                          ),
                          3 => AnalyticsPage(
                            book: store.book,
                            onBills: bills,
                            initialLens: lens,
                            initialPeriod: period,
                          ),
                          4 => SettingsPage(
                            store: store,
                            onHome: () => nav(0),
                            backups: _backups,
                          ),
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
              if (showNavigation && studio)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: StudioDock(index: activeIndex, onTap: nav),
                )
              else if (showNavigation)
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
                                          ? colors.entryAction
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
