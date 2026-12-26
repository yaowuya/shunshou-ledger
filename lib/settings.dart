import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel, PlatformException;

import 'backup.dart';
import 'categories.dart';
import 'ledger.dart';
import 'store.dart';
import 'ui.dart';

Future<void> showBudget(BuildContext context, LedgerStore store) =>
    sheet<void>(context, '设置月度支出预算', _Budget(store));

class _Budget extends StatefulWidget {
  const _Budget(this.store);
  final LedgerStore store;
  @override
  State<_Budget> createState() => _BudgetState();
}

class _BudgetState extends State<_Budget> {
  late final field = TextEditingController(
    text: decimal(widget.store.book.budget),
  );
  String? error;
  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final n = parseCents(field.text);
    if (n == null || n < 10000) {
      setState(() => error = '预算至少 100 元，请输入有效金额');
      return;
    }
    try {
      await widget.store.setBudget(n);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: field,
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
              bg: mist,
              fg: blue,
              horizontal: 10,
              onTap: () => setState(() {
                field.text = '${v ~/ 100}';
                error = null;
              }),
            ),
        ],
      ),
      gap(24),
      _Actions('保存预算', save),
    ],
  );
}

class _Actions extends StatelessWidget {
  const _Actions(this.label, this.submit);
  final String label;
  final VoidCallback submit;
  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: [
      Expanded(
        child: Pill(
          '取消',
          height: 44,
          size: 14,
          bg: pale,
          onTap: () => Navigator.pop(context),
        ),
      ),
      Expanded(
        flex: 2,
        child: Pill(label, active: true, height: 44, size: 14, onTap: submit),
      ),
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
          border: b.id == widget.store.book.id ? blue : line,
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
                    Text(b.name, style: strong),
                    Text(
                      '${b.rows.length} 笔 · ${b.id == 'demo' ? '示例账本' : '独立账本'}',
                      style: small,
                    ),
                  ],
                ),
              ),
              if (b.id == widget.store.book.id)
                const Icon(Icons.check_circle, color: blue, size: 20),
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
      const Text('新账本从零开始，分类、预算和流水独立保存。', style: small),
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
    final go = await sheet<bool>(
      context,
      '生成本地备份',
      StatefulBuilder(
        builder: (ctx, update) {
          final y = annual ? year : null;
          filename = Backup.filename(book, csv: csv, year: y);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final value in [false, true]) ...[
                _Option(
                  value ? 'CSV 账单明细' : 'JSON 完整账本',
                  value ? '适合 Excel' : '含分类、图标与预算',
                  csv == value,
                  () => update(() => csv = value),
                ),
                gap(8),
              ],
              gap(6),
              Strip([
                for (final value in [false, true])
                  Pill(
                    value
                        ? '仅 $year 年（${book.rows.where((r) => r.date.year == year).length} 笔）'
                        : '全部记录（${book.rows.length} 笔）',
                    active: annual == value,
                    accent: true,
                    horizontal: 8,
                    onTap: () => update(() => annual = value),
                  ),
              ]),
              gap(12),
              Panel(
                color: canvas,
                radius: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(filename, style: strong),
                    gap(4),
                    Text(
                      '${(Backup.encode(book, csv: csv, year: y).length / 1024).toStringAsFixed(1)} KB · 生成后可另存到设备文件夹',
                      style: small,
                    ),
                  ],
                ),
              ),
              gap(20),
              _Actions('立即备份', () => Navigator.pop(ctx, true)),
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
            Text(file.uri.pathSegments.last, style: strong),
            gap(10),
            const Text('卸载应用会移除本机快照，建议另存一份。文件内含原始账目，请妥善保管。', style: small),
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
    bool replace = false;
    final go = await sheet<bool>(
      context,
      '导入预览',
      StatefulBuilder(
        builder: (ctx, update) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(name, style: strong),
            gap(8),
            Text(
              replace
                  ? '将用 ${plan.replaced.rows.length} 笔记录覆盖「${book.name}」的 ${book.rows.length} 笔记录'
                  : '识别到 ${plan.added} 笔新记录 · 跳过 ${plan.duplicates} 笔重复',
              style: small,
            ),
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
            _Actions('确认导入', () => Navigator.pop(ctx, true)),
          ],
        ),
      ),
    );
    if (go != true || !mounted) return;
    if (replace) {
      if (!await confirm(
            context,
            '确认覆盖当前账本？',
            '将以文件中的数据替换「${book.name}」的全部流水。其他账本不受影响。',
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
            : '已导入 ${plan.added} 笔新记录',
      );
    }
  }

  Future<void> reset() async {
    final expected = book;
    if (!await confirm(
          context,
          '重置本地演示数据？',
          '将先生成快照，再恢复家庭账本的 6 笔示例、初始分类与月预算。其他账本不受影响。',
          action: '确认重置',
        ) ||
        !mounted) {
      return;
    }
    await snapshot();
    if (!mounted) return;
    await store.resetDemo(expected: expected);
    if (mounted) toast(context, '已恢复示例数据');
  }

  @override
  Widget build(BuildContext context) {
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
                  create
                      ? Icons.cloud_download_outlined
                      : Icons.file_upload_outlined,
                  bg: create ? mint : mist,
                  color: create ? green : blue,
                ),
                Text(
                  create ? '${two(today.month)}-${two(today.day)}' : '多格式',
                  style: small,
                ),
              ],
            ),
            gap(14),
            fit(create ? '生成本地备份' : '从本地文件导入', strong.copyWith(fontSize: 15)),
            gap(4),
            fit(create ? 'JSON 快照或 CSV' : '随手记 / CSV 表格', small),
            gap(14),
            Pill(
              create ? '立即备份 ›' : '选择文件 ›',
              height: 28,
              bg: create ? mint : mist,
              fg: create ? green : blue,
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
    final summaries = [
      ('总账单', '${book.rows.length} 笔'),
      ('分类数', '$leaves 项'),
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
            trailing: const Pill(
              '本地存储',
              fg: green,
              bg: mint,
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
                          const Text('当前账本 · 点击切换或新建 ›', style: small),
                          gap(4),
                          Text(
                            book.name,
                            style: strong.copyWith(fontSize: 20),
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
                              Text(s.$1, style: small),
                              gap(4),
                              fit(s.$2, mono(i == 2 ? green : ink, 14)),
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
                const BadgeIcon(
                  Icons.pie_chart_outline_rounded,
                  color: orange,
                  bg: peach,
                  size: 34,
                ),
                gap(9),
                const Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('月度支出预算', style: strong),
                      Text('首页实时追踪预算剩余', style: small),
                    ],
                  ),
                ),
                gap(6),
                Flexible(
                  flex: 2,
                  child: fit(
                    '${money(book.budget, whole: true)} ›',
                    figure(14, blue),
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
                    const Expanded(child: Text('分类与图标管理', style: strong)),
                    const Pill('管理 ›', fg: blue, bg: mist, height: 27),
                  ],
                ),
                gap(8),
                const Text('一二级分类增删改与排序，实时同步记一笔', style: small),
                gap(12),
                Strip([
                  for (final p in book.groups(false).take(3))
                    Pill(p.name, bg: pale, horizontal: 8, height: 27, fg: ink),
                  if (leaves > 3)
                    Pill(
                      '+${leaves - 3}',
                      height: 27,
                      bg: mist,
                      fg: blue,
                      horizontal: 8,
                    ),
                ]),
              ],
            ),
          ),
          gap(14),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('最近本地快照', style: strong),
                gap(6),
                Text(
                  historyError ??
                      (history.isEmpty
                          ? '暂无快照，点击「生成本地备份」保存第一份'
                          : '点击可恢复预览，右侧按钮另存文件'),
                  style: small,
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
                              style: small.copyWith(color: ink),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => run(() => saveCopy(file)),
                        tooltip: '另存快照',
                        icon: const Icon(
                          Icons.file_download_outlined,
                          size: 20,
                          color: blue,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (book.id == 'demo')
            TextButton(
              onPressed: () => run(reset),
              child: const Text('重置本地演示数据', style: TextStyle(color: orange)),
            ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option(this.title, this.detail, this.active, this.action);
  final String title, detail;
  final bool active;
  final VoidCallback action;
  @override
  Widget build(BuildContext context) => Panel(
    onTap: action,
    color: active ? mist : white,
    border: active ? blue : line,
    radius: 16,
    padding: const EdgeInsets.all(13),
    child: Row(
      children: [
        Icon(
          active ? Icons.radio_button_checked : Icons.radio_button_off,
          color: active ? blue : muted,
          size: 20,
        ),
        gap(10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: strong),
              Text(detail, style: small),
            ],
          ),
        ),
      ],
    ),
  );
}
