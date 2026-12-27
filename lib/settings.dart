import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel, PlatformException;

import 'appearance.dart';
import 'backup.dart';
import 'categories.dart';
import 'ledger.dart';
import 'store.dart';
import 'ui.dart';

Future<void> showBudget(BuildContext context, LedgerStore store) =>
    ledgerDialog<void>(
      context,
      title: '设置月度支出预算',
      icon: const BadgeIcon(Icons.pie_chart_outline_rounded, size: 34),
      body: (_) => _Budget(store),
    );

class _Budget extends StatefulWidget {
  const _Budget(this.store);
  final LedgerStore store;
  @override
  State<_Budget> createState() => _BudgetState();
}

class _BudgetState extends State<_Budget> {
  late final field = TextEditingController(
    text: widget.store.book.budget == 0
        ? ''
        : decimal(widget.store.book.budget),
  );
  String? error;
  bool saving = false;
  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    final dialog = ModalRoute.of(context)!;
    if (!dialog.isCurrent) return;
    final n = parseCents(field.text);
    if (n == null || n < 10000) {
      setState(() => error = '预算至少 100 元，请输入有效金额');
      return;
    }
    setState(() => saving = true);
    try {
      await widget.store.setBudget(n);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        saving = false;
        error = errorText(e);
      });
      return;
    }
    if (!mounted || !dialog.isCurrent) return;
    // Flutter 退场动画开始时已放开遮罩；阻止连点落到下层的导入按钮。
    final guard = OverlayEntry(
      builder: (_) => const ModalBarrier(dismissible: false),
    );
    Overlay.of(context).insert(guard);
    try {
      Navigator.pop(context);
      await dialog.completed;
    } finally {
      guard.remove();
      guard.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: field,
        enabled: !saving,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onSubmitted: (_) => save(),
        decoration: InputDecoration(
          labelText: '每月预算金额（元）',
          prefixText: '¥ ',
          errorText: error,
        ),
      ),
      gap(14),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final v in [600000, 1000000, 1500000])
            Pill(
              money(v, whole: true),
              bg: context.palette.mist,
              fg: context.palette.accent,
              horizontal: 10,
              onTap: saving
                  ? null
                  : () => setState(() {
                      field.text = '${v ~/ 100}';
                      error = null;
                    }),
            ),
        ],
      ),
      gap(24),
      DialogActions('保存预算', saving ? null : save),
    ],
  );
}

class _BookPicker extends StatefulWidget {
  const _BookPicker(this.store);
  final LedgerStore store;
  @override
  State<_BookPicker> createState() => _BookPickerState();
}

class _BookPickerState extends State<_BookPicker> {
  final name = TextEditingController();
  String? error;
  bool busy = false;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> pick([Book? book]) async {
    if (busy) return;
    busy = true;
    try {
      if (book == null) {
        await widget.store.create(name.text);
      } else {
        await widget.store.select(book.id);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final b in widget.store.books) ...[
        Panel(
          border: b.id == widget.store.book.id
              ? context.palette.accent
              : context.palette.line,
          radius: 16,
          onTap: () => pick(b),
          child: Row(
            children: [
              const BadgeIcon(Icons.book_outlined),
              gap(10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.name, style: context.palette.strong),
                    Text('${b.rows.length} 笔', style: context.palette.small),
                  ],
                ),
              ),
              if (b.id == widget.store.book.id)
                Icon(
                  Icons.check_circle,
                  color: context.palette.accent,
                  size: 20,
                ),
            ],
          ),
        ),
        gap(10),
      ],
      gap(8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: name,
              maxLength: 24,
              onSubmitted: (_) => pick(),
              decoration: InputDecoration(
                hintText: '输入新账本名称',
                isDense: true,
                errorText: error,
                counterText: '',
              ),
            ),
          ),
          gap(8),
          Pill('新建', active: true, height: 44, horizontal: 20, onTap: pick),
        ],
      ),
      gap(10),
      Text('新账本从零开始，分类、预算和流水独立保存。', style: context.palette.small),
    ],
  );
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.store, required this.onHome});
  final LedgerStore store;
  final VoidCallback onHome;
  @override
  State<SettingsPage> createState() => _SettingsState();
}

class _SettingsState extends State<SettingsPage> {
  LedgerStore get store => widget.store;
  Book get book => store.book;
  List<File> history = [];
  bool busy = false;
  String? historyError;
  @override
  void initState() {
    super.initState();
    readHistory();
  }

  Future<void> readHistory() async {
    if (store.directory == null) return;
    try {
      final items = await Backup.history(store.directory!, book);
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

  Future<File> snapshot({bool csv = false, int? year, String? filename}) async {
    final file = await Backup.snapshot(
      store.directory!,
      book,
      filename ?? Backup.filename(book, csv: csv, year: year),
      Backup.encode(book, csv: csv, year: year),
    );
    await readHistory();
    return file;
  }

  Future<void> saveCopy(File file) async {
    if (Platform.isAndroid) {
      try {
        final message = await const MethodChannel('shunshou/backup')
            .invokeMethod<String>('saveCopy', {'path': file.path});
        if (mounted) toast(context, message ?? '已取消另存，本地快照已保留');
      } on PlatformException {
        if (mounted) toast(context, '另存失败，本地快照已保留');
      }
      return;
    }
    final path = await FilePicker.platform.saveFile(
      dialogTitle: '另存备份文件',
      fileName: file.uri.pathSegments.last,
      bytes: await file.readAsBytes(),
    );
    if (mounted) toast(context, path == null ? '已取消另存，本地快照已保留' : '已保存到所选位置');
  }

  Future<void> backup() async {
    bool csv = false, annual = false;
    late String filename;
    final year = DateTime.now().year;
    final thisYear = book.rows.where((r) => r.date.year == year).length;
    final go = await sheet<bool>(
      context,
      '生成本地备份',
      StatefulBuilder(
        builder: (ctx, update) {
          final y = annual ? year : null;
          final empty = (annual ? thisYear : book.rows.length) == 0;
          filename = Backup.filename(book, csv: csv, year: y);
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
                    Text(filename, style: ctx.palette.strong),
                    gap(4),
                    Text(
                      '${(Backup.encode(book, csv: csv, year: y).length / 1024).toStringAsFixed(1)} KB · 生成后可另存到设备文件夹',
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
    final file = await snapshot(
      csv: csv,
      year: annual ? year : null,
      filename: filename,
    );
    if (!mounted) return;
    final share = await sheet<bool>(
      context,
      '已生成本地快照',
      Builder(
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(file.uri.pathSegments.last, style: ctx.palette.strong),
            gap(10),
            Text(
              '卸载应用会移除本机快照，建议另存一份。文件内含原始账目，请妥善保管。',
              style: ctx.palette.small,
            ),
            gap(16),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(Platform.isAndroid ? '另存到下载目录' : '另存到文件夹'),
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
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: false,
      withData: false,
      dialogTitle: '选择 JSON 或 CSV 账单文件',
    );
    if (picked == null || !mounted) return;
    final f = picked.files.single;
    if (f.size > 32 * 1024 * 1024 &&
        !await confirm(
          context,
          '这是一个较大的备份文件',
          '读取和校验可能需要较多内存，请确保设备有足够的可用空间。',
          action: '继续读取',
          destructive: false,
        )) {
      return;
    }
    if (!mounted) return;
    final bytes =
        f.bytes ?? (f.path == null ? null : await File(f.path!).readAsBytes());
    if (bytes == null) throw const FormatException('无法读取所选文件');
    await preview(f.name, bytes);
  }

  Future<void> preview(String name, Uint8List bytes) async {
    if (!mounted) return;
    final expected = book;
    final plan = Backup.preview(expected, bytes);
    final warnLegacyCsv =
        !plan.includesSettings &&
        plan.replaced.rows.every((row) => row.conflictOf == null);
    String budget(int cents) => cents == 0 ? '未设置' : money(cents, whole: true);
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
      await snapshot();
    }
    if (!mounted) return;
    await store.replace(
      replace ? plan.replaced : plan.merged,
      expected: expected,
    );
    if (mounted) {
      toast(
        context,
        replace
            ? '已恢复 ${plan.replaced.rows.length} 笔流水'
            : '已导入 ${plan.added} 笔新记录，新增 ${plan.addedCategories} 个分类',
      );
    }
  }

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
    return AbsorbPointer(
      absorbing: busy,
      child: ListView(
        padding: screenPadding,
        children: [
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
            onTap: () => sheet<void>(context, '切换或管理账本', _BookPicker(store)),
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
          gap(14),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('最近本地快照', style: colors.strong),
                gap(6),
                Text(
                  historyError ??
                      (history.isEmpty
                          ? '暂无快照，点击「生成本地备份」保存第一份'
                          : '点击可恢复预览，右侧按钮另存文件'),
                  style: colors.small,
                ),
                for (final file in history) ...[
                  const Divider(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => run(
                            () async => preview(
                              file.uri.pathSegments.last,
                              await file.readAsBytes(),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              file.uri.pathSegments.last,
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
        ],
      ),
    );
  }
}

class _AppearancePanel extends StatelessWidget {
  const _AppearancePanel(this.preference);
  final AppearancePreference preference;

  Future<void> _choose(BuildContext context) async {
    final choice = await ledgerDialog<Appearance>(
      context,
      title: '主题外观',
      icon: const BadgeIcon(Icons.palette_outlined, size: 34),
      body: (ctx) {
        void pick(Appearance option) {
          if (ModalRoute.of(ctx)?.isCurrent == true) Navigator.pop(ctx, option);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Option(
              '跟随系统',
              '随手机自动切换原版白瓷与黑夜模式',
              preference.value == Appearance.system,
              () => pick(Appearance.system),
            ),
            gap(10),
            _Option(
              '卡通版',
              '固定使用亮黄配色，不随系统切换',
              preference.value == Appearance.cartoon,
              () => pick(Appearance.cartoon),
            ),
          ],
        );
      },
    );
    if (choice == null) return;
    try {
      await preference.select(choice);
    } on FileSystemException {
      if (context.mounted) toast(context, '无法保存主题，已保留原设置');
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Appearance>(
    valueListenable: preference,
    builder: (context, mode, _) {
      final colors = context.palette;
      final label = mode == Appearance.cartoon ? '卡通版' : '跟随系统';
      return Panel(
        onTap: () => _choose(context),
        child: Row(
          children: [
            const BadgeIcon(Icons.palette_outlined, size: 34),
            gap(10),
            Expanded(child: Text('主题外观', style: colors.strong)),
            Pill('$label ›', fg: colors.accent, bg: colors.mist, height: 27),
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
