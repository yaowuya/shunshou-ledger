import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';

import '../application/appearance.dart';
import '../application/backup_controller.dart';
import '../domain/ledger.dart';
import '../application/ledger_store.dart';
import '../presentation/shared/studio.dart';
import '../presentation/shared/ui.dart';
import 'app_shell.dart';

/// 加载本地分类与账本后启动；文件损坏时只提供安全重试。
Future<void> startLedgerApp() async {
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
                      FilledButton(
                        onPressed: startLedgerApp,
                        child: const Text('重新打开'),
                      ),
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

/// 应用根视图。各账本共享外观设置，测试可注入仅操作临时目录的备份控制器。
class LedgerApp extends StatelessWidget {
  const LedgerApp({super.key, required this.store, this.backups});
  final LedgerStore store;
  final BackupController? backups;
  @override
  Widget build(BuildContext context) => _ThemedApp(
    appearance: store.appearance,
    home: AppShell(key: ObjectKey(store), store: store, backups: backups),
  );
}

class _ThemedApp extends StatelessWidget {
  const _ThemedApp({required this.appearance, required this.home});
  final AppearancePreference appearance;
  final Widget home;

  static final _themes = <Appearance, ThemeData>{};
  static final _dark = _theme(night);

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
      theme: _themes.putIfAbsent(
        mode,
        () => _theme(mode.fixedPalette ?? porcelain),
      ),
      // 只有跟随系统提供第二套配色，固定主题始终使用自身的亮度。
      darkTheme: mode == Appearance.system ? _dark : null,
      themeAnimationDuration: Duration.zero,
      builder: (context, content) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              ),
          child: AmountPrivacy(child: content!),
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
