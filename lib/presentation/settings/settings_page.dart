import 'package:flutter/material.dart';

import '../../application/appearance.dart';
import '../../application/backup_actions.dart';
import '../../application/backup_controller.dart';
import '../../application/ledger_store.dart';
import '../../domain/ledger.dart';
import '../categories/categories_page.dart';
import '../shared/studio.dart';
import '../shared/ui.dart';
import 'backup_page.dart';
import 'book_controls.dart';
import 'studio_settings.dart';

/// 账本设置、手动导出和恢复确认。文件读写由应用层协调。
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.store,
    required this.onHome,
    this.backups,
  });
  final LedgerStore store;
  final BackupController? backups;
  final VoidCallback onHome;
  @override
  State<SettingsPage> createState() => _SettingsState();
}

class _SettingsState extends State<SettingsPage> {
  LedgerStore get store => widget.store;
  Book get book => store.book;
  late final actions = BackupActions(store, widget.backups);
  List<BackupSnapshot> history = [];
  bool busy = false;
  String? historyError;
  @override
  void initState() {
    super.initState();
    readHistory();
  }

  Future<void> readHistory() async {
    try {
      final items = await actions.history();
      if (mounted) {
        setState(() {
          history = items;
          historyError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => historyError = '读取快照失败，请检查设备存储空间');
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openBackups(BackupController backups) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => BackupPage(
          controller: backups,
          store: store,
          saveCopy: saveCopy,
          preview: previewSnapshot,
        ),
      ),
    );
    if (mounted) await readHistory();
  }

  Future<void> previewSnapshot(BackupSnapshot file) async {
    final result = await actions.preview(file);
    if (mounted) await preview(result);
  }

  Future<void> saveCopy(BackupSnapshot file) async {
    final message = await file.saveCopy();
    if (mounted) toast(context, message);
  }

  Future<void> backup() async {
    bool csv = false, annual = false;
    final owner = book;
    BackupDraft? draft;
    final year = DateTime.now().year;
    final thisYear = book.rows.where((r) => r.date.year == year).length;
    final go = await sheet<bool>(
      context,
      '生成本地备份',
      StatefulBuilder(
        builder: (ctx, update) {
          final y = annual ? year : null;
          final empty = (annual ? thisYear : book.rows.length) == 0;
          // 仅在选项变化时重新编码，主题、键盘重建时复用展示的文件。
          if (draft == null || draft!.csv != csv || draft!.year != y) {
            draft = BackupDraft(owner, csv: csv, year: y);
          }
          final export = draft!;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final value in [false, true]) ...[
                _Option(
                  value ? 'CSV 账单明细' : 'JSON 完整账本',
                  value
                      ? (empty ? '所选范围没有流水，可备份 JSON' : '适合 Excel')
                      : '含分类、图标与预算',
                  csv == value,
                  value && empty ? null : () => update(() => csv = value),
                ),
                gap(8),
              ],
              gap(6),
              Strip([
                for (final value in [false, true])
                  Pill(
                    value
                        ? '仅 $year 年（$thisYear 笔）'
                        : '全部记录（${book.rows.length} 笔）',
                    active: annual == value,
                    accent: true,
                    horizontal: 8,
                    onTap: () => update(() {
                      annual = value;
                      if ((annual ? thisYear : book.rows.length) == 0) {
                        csv = false;
                      }
                    }),
                  ),
              ]),
              gap(12),
              Panel(
                color: ctx.palette.canvas,
                radius: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(export.name, style: ctx.palette.strong),
                    gap(4),
                    Text(
                      '${(export.size / 1024).toStringAsFixed(1)} KB · 生成后可另存到设备文件夹',
                      style: ctx.palette.small,
                    ),
                  ],
                ),
              ),
              gap(20),
              DialogActions('立即备份', () => Navigator.pop(ctx, true)),
            ],
          );
        },
      ),
    );
    if (go != true || !mounted) return;
    final file = await actions.save(draft: draft!);
    await readHistory();
    if (!mounted) return;
    final share = await sheet<bool>(
      context,
      '已生成本地快照',
      Builder(
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(file.name, style: ctx.palette.strong),
            gap(10),
            Text(
              '卸载应用会移除本机快照，建议另存一份。文件内含原始账目，请妥善保管。',
              style: ctx.palette.small,
            ),
            gap(16),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(actions.usesDownloads ? '另存到下载目录' : '另存到文件夹'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('完成'),
            ),
          ],
        ),
      ),
    );
    if (share == true && mounted) await saveCopy(file);
  }

  Future<void> pick() async {
    final result = await actions.pick(
      () async =>
          mounted &&
          await confirm(
            context,
            '这是一个较大的备份文件',
            '读取和校验可能需要较多内存，请确保设备有足够的可用空间。',
            action: '继续读取',
            destructive: false,
          ),
    );
    if (result != null && mounted) await preview(result);
  }

  Future<void> preview(RestorePreview result) async {
    final expected = result.expected;
    final name = result.name;
    final plan = result.plan;
    final warnLegacyCsv =
        !plan.includesSettings &&
        plan.replaced.rows.every((row) => row.conflictOf == null);
    String budget(int cents) =>
        cents == 0 ? '未设置' : context.displayMoney(cents, whole: true);
    final replaceInfo = plan.includesSettings
        ? '将替换全部流水、分类和图标。月预算：${budget(expected.budget)} → ${budget(plan.replaced.budget)}。'
        : '将替换全部流水，保留现有预算和分类，并补充缺少的分类。';
    bool replace = false;
    final go = await sheet<bool>(
      context,
      '导入预览',
      StatefulBuilder(
        builder: (ctx, update) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(name, style: ctx.palette.strong),
            gap(8),
            Text(
              replace
                  ? '将用 ${plan.replaced.rows.length} 笔记录覆盖「${book.name}」的 ${book.rows.length} 笔记录'
                  : '识别到 ${plan.added} 笔新记录 · 跳过 ${plan.duplicates} 笔重复',
              style: ctx.palette.small,
            ),
            gap(6),
            Text(
              replace
                  ? replaceInfo
                  : '新增 ${plan.addedCategories} 个分类，现有预算与流水保持不变。',
              style: ctx.palette.small.copyWith(
                color: replace ? ctx.palette.expense : ctx.palette.muted,
              ),
            ),
            if (replace && warnLegacyCsv) ...[
              gap(6),
              Text(
                '旧版 CSV 不保留冲突来源，恢复后再次合并原文件可能重复记账。建议用 JSON 恢复。',
                style: ctx.palette.small,
              ),
            ],
            gap(16),
            _Option(
              '合并去重（推荐）',
              '保留当前账目，追加新记录',
              !replace,
              () => update(() => replace = false),
            ),
            gap(10),
            _Option(
              '覆盖当前账本',
              '覆盖前自动生成完整快照',
              replace,
              () => update(() => replace = true),
            ),
            gap(20),
            DialogActions('确认导入', () => Navigator.pop(ctx, true)),
          ],
        ),
      ),
    );
    if (go != true || !mounted) return;
    if (replace) {
      if (!await confirm(
            context,
            '确认覆盖当前账本？',
            '「${expected.name}」$replaceInfo\n覆盖前会保留完整快照。',
            action: '确认覆盖',
          ) ||
          !mounted) {
        return;
      }
    }
    if (!mounted) return;
    await actions.apply(result, replace: replace, onSnapshotSaved: readHistory);
    if (mounted) {
      toast(
        context,
        replace
            ? '已恢复 ${plan.replaced.rows.length} 笔流水'
            : '已导入 ${plan.added} 笔新记录，新增 ${plan.addedCategories} 个分类',
      );
    }
  }

  Widget _backupLink(BackupController backups) => ListenableBuilder(
    listenable: backups,
    builder: (context, _) {
      final colors = context.palette;
      final status = backups.status(book);
      final baidu = backups.baidu?.status(book);
      final problem =
          status.localError ??
          (baidu?.expired == true ? '百度网盘授权已失效，请重新绑定' : baidu?.error) ??
          status.remoteError;
      final detail =
          problem ??
          (backups.baidu == null
              ? '每日自动备份 · WebDAV · 文件分享'
              : '每日自动备份 · 百度网盘 · WebDAV');
      if (colors.isStudio) {
        return StudioSetting(
          '备份与网盘',
          detail: detail,
          warning: problem != null,
          onTap: () => openBackups(backups),
        );
      }
      return Panel(
        onTap: () => openBackups(backups),
        child: Row(
          children: [
            const BadgeIcon(Icons.cloud_upload_outlined, size: 34),
            gap(10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('备份与网盘', style: colors.strong),
                  Text(
                    detail,
                    style: colors.small.copyWith(
                      color: problem == null ? colors.muted : colors.expense,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: colors.muted),
          ],
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final today = DateTime.now();
    final age = day(book.created).isAfter(day(today))
        ? 1
        : DateSpan(book.created, today).days;
    final compact = MediaQuery.sizeOf(context).width < 365;
    Widget tile(bool create) => Expanded(
      child: Panel(
        padding: EdgeInsets.all(compact ? 11 : 15),
        radius: 24,
        onTap: () => run(create ? backup : pick),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                BadgeIcon(
                  create ? Icons.download_rounded : Icons.file_upload_outlined,
                  bg: create ? colors.mint : colors.mist,
                  color: create ? colors.income : colors.accent,
                ),
                Flexible(
                  child: fit(
                    create ? '${two(today.month)}-${two(today.day)}' : '多格式',
                    colors.small,
                    alignment: Alignment.centerRight,
                  ),
                ),
              ],
            ),
            gap(14),
            fit(
              create ? '生成本地备份' : '从本地文件导入',
              colors.strong.copyWith(fontSize: 15),
            ),
            gap(4),
            fit(create ? 'JSON 快照或 CSV' : 'JSON 或 CSV 表格', colors.small),
            gap(14),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Pill(
                create ? '立即备份 ›' : '选择文件 ›',
                height: 28,
                bg: create ? colors.mint : colors.mist,
                fg: create ? colors.income : colors.accent,
              ),
            ),
          ],
        ),
      ),
    );
    void categories() => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => CategoriesPage(store: store)),
    );
    final leaves = book.leaves.length;
    final expenseGroups = book.groups(false);
    final summaries = [
      ('总账单', '${book.rows.length} 笔'),
      ('子分类数', '$leaves 项'),
      ('快照数', '${history.length} 份'),
    ];
    void books() => sheet<void>(context, '切换或管理账本', BookPicker(store));
    final studio = colors.isStudio;
    final inset = studioInset(context);
    final sections = studio
        ? [
            StudioHeader('账本与设置', onBack: widget.onHome),
            if (MediaQuery.sizeOf(context).height > 700) gap(5),
            StudioCurrentBook(book, age, books),
            gap(12),
            StudioSettingsGroup([
              StudioSetting(
                '月度支出预算',
                value: book.budget == 0
                    ? '未设置'
                    : context.displayMoney(book.budget),
                onTap: () => showBudget(context, store),
              ),
              StudioSetting(
                '隐藏金额',
                value: context.amountsHidden ? '已开启' : '已关闭',
                toggled: context.amountsHidden,
                arrow: false,
                onTap: context.toggleAmounts,
              ),
              _AppearancePanel(store.appearance),
              StudioSetting('分类与图标管理', onTap: categories),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(1, 18, 1, 12),
              child: Text('备份与恢复', style: colors.strong.copyWith(fontSize: 16)),
            ),
            StudioSettingsGroup([
              StudioSetting(
                '生成本地备份',
                value: 'JSON 或 CSV',
                onTap: () => run(backup),
              ),
              StudioSetting('从本地文件导入', value: '选择文件', onTap: () => run(pick)),
              if (widget.backups case final backups?) _backupLink(backups),
            ]),
          ]
        : [
            Heading(
              '账本与设置',
              onBack: widget.onHome,
              trailing: Pill(
                '本地存储',
                fg: colors.income,
                bg: colors.mint,
                icon: Icons.lock_outline_rounded,
                height: 27,
              ),
            ),
            gap(16),
            Panel(
              hero: true,
              radius: 26,
              onTap: books,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('当前账本 · 点击切换或新建 ›', style: colors.small),
                            gap(4),
                            Text(
                              book.name,
                              style: colors.strong.copyWith(fontSize: 20),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      gap(4),
                      Pill('$age 天', active: true, height: 26),
                    ],
                  ),
                  gap(15),
                  Row(
                    spacing: 8,
                    children: [
                      for (final (i, s) in summaries.indexed)
                        Expanded(
                          child: Panel(
                            padding: const EdgeInsets.all(10),
                            radius: 15,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.$1, style: colors.small),
                                gap(4),
                                fit(
                                  s.$2,
                                  colors.mono(
                                    i == 2 ? colors.income : colors.ink,
                                    14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            gap(14),
            Row(spacing: 12, children: [tile(true), tile(false)]),
            gap(14),
            Panel(
              onTap: () => showBudget(context, store),
              child: Row(
                children: [
                  BadgeIcon(
                    Icons.pie_chart_outline_rounded,
                    color: colors.expense,
                    bg: colors.peach,
                    size: 34,
                  ),
                  gap(9),
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('月度支出预算', style: colors.strong),
                        Text('首页实时追踪预算剩余', style: colors.small),
                      ],
                    ),
                  ),
                  gap(6),
                  Flexible(
                    flex: 2,
                    child: fit(
                      book.budget == 0
                          ? '未设置 ›'
                          : '${money(book.budget, whole: true)} ›',
                      colors.figure(14, colors.accent),
                      alignment: Alignment.centerRight,
                    ),
                  ),
                ],
              ),
            ),
            gap(14),
            Panel(
              onTap: categories,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const BadgeIcon(Icons.grid_view_rounded, size: 34),
                      gap(10),
                      Expanded(child: Text('分类与图标管理', style: colors.strong)),
                      Pill(
                        '管理 ›',
                        fg: colors.accent,
                        bg: colors.mist,
                        height: 27,
                      ),
                    ],
                  ),
                  gap(8),
                  Text('一二级分类增删改与排序，实时同步记一笔', style: colors.small),
                  gap(12),
                  Strip([
                    for (final p in expenseGroups.take(3))
                      Pill(
                        p.name,
                        bg: colors.pale,
                        horizontal: 8,
                        height: 27,
                        fg: colors.ink,
                      ),
                    if (expenseGroups.length > 3)
                      Pill(
                        '+${expenseGroups.length - 3}',
                        height: 27,
                        bg: colors.mist,
                        fg: colors.accent,
                        horizontal: 8,
                      ),
                  ]),
                ],
              ),
            ),
            gap(14),
            _AppearancePanel(store.appearance),
            if (widget.backups case final backups?) ...[
              gap(14),
              _backupLink(backups),
            ],
          ];
    return AbsorbPointer(
      absorbing: busy,
      child: ListView(
        // 切换布局时不沿用原版较长页面的滚动偏移。
        key: studio ? ValueKey(colors) : null,
        padding: studio
            ? EdgeInsets.fromLTRB(inset, 0, inset, 16)
            : screenPadding,
        children: [
          ...sections,
          gap(14),
          Panel(
            radius: studio ? colors.cardRadius : 22,
            border: studio ? colors.surface : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (studio)
                  Row(
                    children: [
                      Expanded(child: Text('最近本地快照', style: colors.strong)),
                      Text('${history.length} 份', style: colors.small),
                    ],
                  )
                else
                  Text('最近本地快照', style: colors.strong),
                gap(6),
                Text(
                  historyError ??
                      (history.isEmpty
                          ? '暂无手动或保护快照，点「生成本地备份」可另存一份'
                          : '点击可恢复预览，右侧按钮另存文件'),
                  style: colors.small,
                ),
                for (final file in history) ...[
                  const Divider(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => run(() => previewSnapshot(file)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              file.name,
                              style: colors.small.copyWith(color: colors.ink),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => run(() => saveCopy(file)),
                        tooltip: '另存快照',
                        icon: Icon(
                          Icons.file_download_outlined,
                          size: 20,
                          color: colors.accent,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (studio)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 5),
              child: Text(
                '账本保存在本机，卸载前请另存快照。隐藏金额只影响屏幕显示，备份文件仍包含完整金额。',
                style: colors.small.copyWith(fontSize: 13, height: 1.8),
              ),
            ),
        ],
      ),
    );
  }
}

class _AppearancePanel extends StatelessWidget {
  const _AppearancePanel(this.preference);
  final AppearancePreference preference;

  Future<void> _choose(BuildContext context) async {
    final studio = context.palette.isStudio;
    final choice = await settingsDialog<Appearance>(
      context,
      title: studio ? '选择设计方案' : '主题外观',
      icon: const BadgeIcon(Icons.palette_outlined, size: 34),
      body: (ctx) {
        void pick(Appearance option) {
          if (ModalRoute.of(ctx)?.isCurrent == true) Navigator.pop(ctx, option);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: studio ? 0 : 8,
          children: [
            for (final option in Appearance.values)
              _option(ctx, option, () => pick(option)),
          ],
        );
      },
    );
    if (choice == null) return;
    try {
      await preference.select(choice);
    } on Exception {
      if (context.mounted) toast(context, '无法保存主题，已保留原设置');
    }
  }

  Widget _option(BuildContext context, Appearance option, VoidCallback onTap) {
    final colors = context.palette;
    final active = preference.value == option;
    final palette = option.fixedPalette;
    final swatches = palette == null
        ? [porcelain.surface, porcelain.accent, night.accent, night.canvas]
        : [palette.canvas, palette.mist, palette.accent, palette.ink];
    return Semantics(
      container: true,
      button: true,
      selected: active,
      hint: palette == null
          ? '随系统切换浅色与深色'
          : palette.brightness == Brightness.dark
          ? '固定深色'
          : '固定浅色',
      child: colors.isStudio
          ? StudioAppearanceChoice(option, active, onTap)
          : Panel(
              onTap: onTap,
              color: active ? colors.mist : colors.surface,
              border: active ? colors.accent : colors.line,
              radius: 16,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
              child: Row(
                children: [
                  Icon(
                    active
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked,
                    color: active ? colors.accent : colors.muted,
                    size: 20,
                  ),
                  gap(10),
                  Expanded(child: Text(option.label, style: colors.strong)),
                  for (final color in swatches) ...[
                    gap(4),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colors.ink.withValues(alpha: .14),
                        ),
                      ),
                      child: const SizedBox.square(dimension: 17),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Appearance>(
    valueListenable: preference,
    builder: (context, mode, _) {
      final colors = context.palette;
      if (colors.isStudio) {
        return StudioSetting(
          '主题外观',
          value: '${mode.label} ›',
          arrow: false,
          onTap: () => _choose(context),
        );
      }
      return Panel(
        onTap: () => _choose(context),
        child: Row(
          children: [
            const BadgeIcon(Icons.palette_outlined, size: 34),
            gap(10),
            Expanded(child: Text('主题外观', style: colors.strong)),
            Pill(
              '${mode.label} ›',
              fg: colors.accent,
              bg: colors.mist,
              height: 27,
            ),
          ],
        ),
      );
    },
  );
}

class _Option extends StatelessWidget {
  const _Option(this.title, this.detail, this.active, this.action);
  final String title, detail;
  final bool active;
  final VoidCallback? action;
  @override
  Widget build(BuildContext context) => Panel(
    onTap: action,
    color: active ? context.palette.mist : context.palette.surface,
    border: active ? context.palette.accent : context.palette.line,
    radius: 16,
    padding: const EdgeInsets.all(13),
    child: Row(
      children: [
        Icon(
          active ? Icons.radio_button_checked : Icons.radio_button_off,
          color: active ? context.palette.accent : context.palette.muted,
          size: 20,
        ),
        gap(10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: action == null
                    ? context.palette.strong.copyWith(
                        color: context.palette.muted,
                      )
                    : context.palette.strong,
              ),
              Text(detail, style: context.palette.small),
            ],
          ),
        ),
      ],
    ),
  );
}
