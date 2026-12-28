import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../shared/dates.dart';
import 'category_search.dart';
import 'entry_receipt.dart';
import 'keypad.dart';
import '../../domain/ledger.dart';
import '../../application/ledger_store.dart';
import '../shared/ui.dart';

Future<void> openEntry(
  BuildContext context,
  LedgerStore store, {
  Tx? edit,
  Tx? repeat,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => EntryPage(store: store, edit: edit, repeat: repeat),
  ),
);

class EntryPage extends StatefulWidget {
  const EntryPage({super.key, required this.store, this.edit, this.repeat});
  final LedgerStore store;
  final Tx? edit, repeat;
  @override
  State<EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends State<EntryPage> {
  String note = '';
  final queue = <Tx>[];
  final activeGroup = GlobalKey();
  final gridScroll = ScrollController();
  ({Tx row, int index})? removed;
  ({
    TextEditingValue amount,
    String note,
    bool income,
    DateTime? date,
    String? group,
    Category? selected,
  })?
  draft;
  final keypad = Keypad();
  late final amountFocus = FocusNode(onKeyEvent: _amountKey);
  late final String bookId = widget.store.book.id;
  Book get book => widget.store.books.firstWhere((b) => b.id == bookId);
  DateTime? pickedDate;
  DateTime get date => pickedDate ?? daysAgo(0);
  bool income = false;
  bool saving = false, changingReceipt = false;
  bool get busy => saving || changingReceipt;
  bool revealPending = false;
  Timer? restoredDraftGuard;
  String? group;
  Category? selected;
  Tx? editing;
  static const prompts = {
    '早餐': '好好吃早饭，开启元气一天 ☀️',
    '中餐': '忙碌之余，记得好好犒劳自己',
    '晚餐': '结束一天的忙碌，吃顿热乎的吧',
    '买菜': '人间烟火气，最抚凡人心',
    '日常用品': '把小家打理得井井有条',
    '零食': '偶尔一点甜，心情会变好 ✨',
    '打车': '早点安全到家，路上注意安全',
    '医疗': '照顾好身体，比什么都重要 🌿',
    '工资收入': '辛苦啦，这是认真生活的回馈 ✨',
  };
  // 连续录入期间保持点选位置稳定，下一次进入再更新排序。
  late final List<Category> common = book.commonExpenses;

  List<Category> get options {
    if (group != null) return book.children(group!);
    return income ? const [] : common;
  }

  @override
  void initState() {
    super.initState();
    final tx = widget.edit ?? widget.repeat;
    if (tx != null) {
      load(tx, repeat: widget.repeat != null);
      _revealSelection();
    } else {
      final meal = book.defaultMeal();
      // 常用已排满时只替换末格，不打乱前面常点的分类。
      if (meal != null && !common.contains(meal)) common.last = meal;
      selected = meal ?? common.firstOrNull;
    }
  }

  @override
  void dispose() {
    restoredDraftGuard?.cancel();
    amountFocus.dispose();
    keypad.dispose();
    gridScroll.dispose();
    super.dispose();
  }

  void changeType(bool value) {
    income = value;
    selected = value
        ? book.leaves.where((e) => e.income).firstOrNull
        : common.firstOrNull;
    group = value ? selected?.parentId : null;
  }

  void load(Tx tx, {bool repeat = false}) {
    editing = repeat ? null : tx;
    income = tx.income;
    selected = book.cat(tx.categoryId);
    group = selected!.parentId;
    pickedDate = repeat ? null : day(tx.date);
    keypad.load(tx.cents);
    note = tx.note;
  }

  // 回执编辑只有一层，切到其他已记账单时也保留最初的草稿。
  void clear() {
    editing = null;
    final previous = draft;
    draft = null;
    if (previous == null) {
      keypad.clear();
      note = '';
      return;
    }
    keypad.value = previous.amount;
    note = previous.note;
    pickedDate = previous.date;
    income = previous.income;
    group = previous.group;
    selected = previous.selected;
    _revealSelection();
  }

  Future<void> _editReceipt(Tx tx) async {
    if (busy) return;
    if (editing?.id == tx.id) {
      setState(clear);
      return;
    }
    if (editing != null &&
        !await confirm(
          context,
          '切换修改的账单？',
          '将放弃对当前账单尚未保存的修改。',
          action: '切换修改',
          secondary: '继续填写',
        )) {
      return;
    }
    if (!mounted || busy) return;
    setState(() {
      draft ??= (
        amount: keypad.value,
        note: note,
        income: income,
        date: pickedDate,
        group: group,
        selected: selected,
      );
      load(tx);
    });
    _revealSelection();
  }

  Future<void> _more(Tx tx) async {
    if (busy) return;
    final action = await receiptActions(context, book, tx);
    if (!mounted || busy || action == null) return;
    switch (action) {
      case ReceiptAction.edit:
        if (editing?.id != tx.id) await _editReceipt(tx);
      case ReceiptAction.repeat:
        if (!await confirm(
              context,
              '再记一笔？',
              '用这笔账单的分类、金额和备注替换当前输入，日期改为今天。点保存后才会新增。',
              action: '填入',
              destructive: false,
            ) ||
            !mounted) {
          return;
        }
        setState(() {
          draft = null;
          load(tx, repeat: true);
        });
        _revealSelection();
      case ReceiptAction.delete:
        await remove(tx);
    }
  }

  Future<void> _search() async {
    if (busy) return;
    amountFocus.unfocus();
    final result = await searchCategory(
      context,
      book,
      income: income,
      selectedId: selected?.id,
    );
    if (result == null || !mounted) return;
    setState(() {
      group = result.parentId;
      selected = result;
    });
    _revealSelection();
  }

  // 搜索或回填可直接跳到横向列表末端的大类和第三行以后的子类。
  void _revealSelection() {
    revealPending = true;
  }

  void _scheduleReveal(int columns) {
    revealPending = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = activeGroup.currentContext;
      if (target != null) Scrollable.ensureVisible(target, alignment: .5);
      if (!gridScroll.hasClients || !gridScroll.position.hasContentDimensions) {
        return;
      }
      final index = options.indexWhere((c) => c.id == selected?.id);
      if (index < 0) return;
      final rows = (options.length / columns).ceil();
      final view = gridScroll.position.viewportDimension;
      final extent = gridScroll.position.maxScrollExtent;
      final center = (index ~/ columns + .5) * (view + extent) / rows;
      gridScroll.jumpTo((center - view / 2).clamp(0.0, extent));
    });
  }

  // 使用页面键盘时，Android 冷启动可能还没有系统输入连接。
  // 仅处理金额框里的普通按键，选区、粘贴等快捷键仍交给 TextField。
  KeyEventResult _amountKey(FocusNode node, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (busy ||
        event is KeyUpEvent ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.character;
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      press('back');
    } else if (key != null &&
        key.length == 1 &&
        '0123456789.+-='.contains(key)) {
      press(key);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void press(String k) {
    restoredDraftGuard?.cancel();
    try {
      keypad.press(k);
    } on FormatException catch (e) {
      toast(context, e.message);
    }
  }

  Future<void> save() async {
    if (busy || (restoredDraftGuard?.isActive ?? false)) return;
    if (keypad.pending) {
      press('=');
      return;
    }
    if (keypad.cents == 0) {
      await Navigator.maybePop(context);
      return;
    }
    final c = selected;
    if (c == null || options.isEmpty) {
      toast(context, '请选择二级分类');
      return;
    }
    final t = editing?.date ?? DateTime.now();
    final chosen = date;
    final tx = Tx(
      id: editing?.id ?? uid(),
      conflictOf: editing?.conflictOf,
      categoryId: c.id,
      income: income,
      cents: keypad.cents,
      date: parseWall(
        wallStamp(
          DateTime.utc(
            chosen.year,
            chosen.month,
            chosen.day,
            t.hour,
            t.minute,
            t.second,
            t.millisecond,
            t.microsecond,
          ),
        ),
      ),
      note: note,
    );
    final action = editing == null ? '已记下' : '已保存';
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => saving = true);
    try {
      await widget.store.save(tx, bookId: bookId, expected: editing);
      if (!mounted) return;
      // 原位连点保存时，第二下不能把刚恢复的另一笔草稿也写入。
      if (draft?.amount.text.isNotEmpty == true) {
        restoredDraftGuard?.cancel();
        restoredDraftGuard = Timer(
          kDoubleTapTimeout,
          () => restoredDraftGuard = null,
        );
      }
      setState(() {
        queue.removeWhere((e) => e.id == tx.id);
        queue.insert(0, tx);
        clear();
      });
      toast(
        context,
        '$action「${c.name} ${money(tx.cents, signed: tx.income)}」',
      );
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> remove(Tx tx) async {
    if (!await confirmDeleteBill(context, book, tx, canUndo: true) ||
        !mounted ||
        busy) {
      return;
    }
    setState(() => changingReceipt = true);
    try {
      await widget.store.delete(tx.id, bookId: bookId, expected: tx);
      if (!mounted) return;
      setState(() {
        removed = (row: tx, index: queue.indexOf(tx));
        queue.remove(tx);
        if (editing?.id == tx.id) clear();
      });
      toast(context, '已删除一笔，可在右上角撤销');
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    } finally {
      if (mounted) setState(() => changingReceipt = false);
    }
  }

  Future<void> _undo() async {
    final last = removed;
    if (busy || last == null) return;
    setState(() => changingReceipt = true);
    try {
      await widget.store.restoreDeleted(last.row, bookId: bookId);
      if (!mounted) return;
      setState(() {
        queue.insert(last.index.clamp(0, queue.length), last.row);
        removed = null;
      });
      toast(context, '已恢复这笔账单');
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    } finally {
      if (mounted) setState(() => changingReceipt = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final changedNote =
        (note.isNotEmpty && note != (editing ?? widget.repeat)?.note) ||
        (draft != null &&
            (draft!.note.isNotEmpty || draft!.amount.text.isNotEmpty));
    return PopScope(
      canPop: !changingReceipt && !changedNote,
      onPopInvokedWithResult: (popped, _) async {
        if (popped || !changedNote || busy) return;
        final discard = await confirm(
          context,
          '放弃这笔记录？',
          '金额和备注还未保存，退出后需要重新填写。',
          action: '放弃填写',
          secondary: '继续填写',
        );
        if (discard && context.mounted) Navigator.pop(context);
      },
      child: _page(context),
    );
  }

  Widget _page(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PageFrame(
      child: LayoutBuilder(
        builder: (context, box) {
          final colors = context.palette;
          final showQueue = queue.isNotEmpty && !keyboard;
          final compact = box.maxHeight < (showQueue ? 810 : 710);
          final short = box.maxHeight < 610;
          final tight = showQueue && box.maxHeight < 582;
          final spacing = tight
              ? 3.0
              : short
              ? 4.0
              : compact
              ? 6.0
              : 10.0;
          // 放大字号时允许整页滚动，给分类网格至少留出一行操作空间。
          final largeText = MediaQuery.textScalerOf(context).scale(12) > 16;
          final minH = keyboard
              ? (largeText ? 430.0 : 300.0)
              : largeText
              ? (showQueue ? 764.0 : 640.0)
              : (showQueue ? 554.0 : 520.0);
          final h = math.max(box.maxHeight, minH);
          // 按扣除安全区后的可用高度取键高，避免真机状态栏占高后挤压分类块。
          // 先限幅再按回执收一成，高屏出现已记栏时也能把空间还给分类网格。
          final baseKey = (h * .069).clamp(36.0, 50.0);
          final keyHeight = (baseKey * (showQueue ? .9 : 1)).clamp(36.0, 50.0);
          return SingleChildScrollView(
            child: SizedBox(
              height: h,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  tight
                      ? 3
                      : compact
                      ? 6
                      : 12,
                  16,
                  tight
                      ? 4
                      : compact
                      ? 7
                      : 12,
                ),
                child: Column(
                  spacing: spacing,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const RoundBack(),
                        Segments(
                          const ['支出', '收入'],
                          income ? 1 : 0,
                          (i) {
                            if (!busy && income != (i == 1)) {
                              setState(() => changeType(i == 1));
                              _revealSelection();
                            }
                          },
                          horizontal: largeText ? 9 : 20,
                          height: 32,
                        ),
                        if (removed == null)
                          const SizedBox(width: 38)
                        else
                          Tooltip(
                            message: '撤销最近一次删除',
                            child: Pill(
                              '撤销',
                              height: 38,
                              horizontal: 8,
                              fg: colors.accent,
                              bg: colors.mist,
                              onTap: busy ? null : _undo,
                            ),
                          ),
                      ],
                    ),
                    _amount(
                      colors,
                      compact,
                      hidePrompt: compact && (showQueue || short),
                    ),
                    if (showQueue)
                      AbsorbPointer(
                        absorbing: busy,
                        child: EntryReceipt(
                          key: const ValueKey('entry-receipt'),
                          book: book,
                          rows: queue,
                          editingId: editing?.id,
                          height: h,
                          onEdit: _editReceipt,
                          onMore: _more,
                        ),
                      ),
                    Expanded(child: _categories(colors, compact)),
                    AbsorbPointer(absorbing: busy, child: _details()),
                    if (!keyboard)
                      TextFieldTapRegion(
                        child: _keypad(
                          colors,
                          keyHeight,
                          tight
                              ? 4
                              : compact
                              ? 5
                              : 6,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _amountField(double size) => SizedBox(
    height: (size * 1.25).ceilToDouble(),
    child: LayoutBuilder(
      builder: (ctx, box) {
        final colors = ctx.palette;
        final text = keypad.text.isEmpty ? '0.00' : keypad.text;
        final sample = TextPainter(
          text: TextSpan(text: text, style: colors.figure(size)),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(ctx),
        )..layout();
        final scale = math.min(
          1.0,
          (box.maxWidth - 4) / math.max(1.0, sample.width),
        );
        final current = math.max(16.0, size * scale);
        if (current != size) {
          sample.text = TextSpan(text: text, style: colors.figure(current));
          sample.layout();
        }
        final fieldWidth = math.max(box.maxWidth, sample.width + 4);
        sample.dispose();
        final field = TextField(
          key: const ValueKey('entry-amount'),
          controller: keypad,
          focusNode: amountFocus,
          // 金额区域可直接定位光标，复用下方数字键盘，避免弹出第二套系统键盘。
          keyboardType: TextInputType.none,
          // Flutter 单行模式会先删换行，导致两笔金额拼接。让 formatter 校验原文，
          // 外层按实际字宽横向滚动，长算式仍只占一行。
          minLines: 1,
          maxLines: null,
          autocorrect: false,
          enableSuggestions: false,
          inputFormatters: [Keypad.formatter],
          enabled: !busy,
          cursorColor: colors.accent,
          style: colors.figure(current),
          textAlignVertical: TextAlignVertical.center,
          decoration: InputDecoration(
            isCollapsed: true,
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            hintText: '0.00',
            hintStyle: colors.figure(current, colors.muted),
          ),
          onTapOutside: (_) => amountFocus.unfocus(),
        );
        return Semantics(
          label: '金额输入',
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: SizedBox(width: fieldWidth, child: field),
          ),
        );
      },
    ),
  );

  Widget _amount(
    LedgerPalette colors,
    bool compact, {
    required bool hidePrompt,
  }) {
    final c = selected;
    return Panel(
      radius: 26,
      hero: true,
      padding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: hidePrompt
            ? 3
            : compact
            ? 6
            : 13,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: amountFocus.requestFocus,
                      child: Text(
                        income ? '+¥' : '¥',
                        style: colors.figure(
                          23,
                          income ? colors.income : colors.expense,
                        ),
                      ),
                    ),
                    gap(6),
                    Expanded(
                      child: ListenableBuilder(
                        listenable: keypad,
                        builder: (_, _) => _amountField(compact ? 30 : 35),
                      ),
                    ),
                  ],
                ),
                if (!hidePrompt) ...[
                  gap(2),
                  Text(
                    prompts[c?.name] ??
                        (income ? '每一份收获都值得被好好记录 ✨' : '记下这一笔，把日子过得更清晰'),
                    style: colors.small,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          gap(8),
          if (c != null)
            Panel(
              radius: 20,
              padding: EdgeInsets.symmetric(
                horizontal: 10,
                vertical: hidePrompt
                    ? 2
                    : compact
                    ? 4
                    : 8,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CatIcon(c.icon, size: 30),
                  gap(6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 76),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          book.cat(c.parentId!).name,
                          style: colors.small,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          c.name,
                          style: colors.strong.copyWith(
                            color: colors.accent,
                            fontSize: 13,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _categories(LedgerPalette colors, bool compact) {
    final items = options;
    return Panel(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 5 : 12,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Strip([
                  if (!income)
                    Pill(
                      '常用 · ${common.length}',
                      key: group == null ? activeGroup : null,
                      active: group == null,
                      bg: group == null ? colors.action : colors.pale,
                      horizontal: 9,
                      onTap: busy ? null : () => setState(() => group = null),
                    ),
                  for (final p in book.groups(income))
                    Pill(
                      '${p.name} · ${book.children(p.id).length}',
                      key: group == p.id ? activeGroup : null,
                      active: group == p.id,
                      bg: group == p.id ? colors.action : colors.pale,
                      horizontal: 9,
                      onTap: busy ? null : () => setState(() => group = p.id),
                    ),
                ]),
              ),
              gap(6),
              Tooltip(
                message: '搜索分类',
                child: Pill(
                  '搜索',
                  icon: Icons.search_rounded,
                  fg: colors.accent,
                  bg: colors.mist,
                  horizontal: 7,
                  onTap: busy ? null : _search,
                ),
              ),
            ],
          ),
          Divider(height: compact ? 8 : 18),
          Expanded(
            child: items.isEmpty
                ? Center(child: Text('请先在分类管理中添加二级分类', style: colors.small))
                : LayoutBuilder(
                    builder: (context, box) {
                      final columns = box.maxWidth < 250 ? 3 : 4;
                      if (revealPending &&
                          MediaQuery.viewInsetsOf(context).bottom == 0) {
                        _scheduleReveal(columns);
                      }
                      final gutter = !compact
                          ? 8.0
                          : box.maxHeight >= 154
                          ? 6.0
                          : box.maxHeight >= 144
                          ? 5.0
                          : 4.0;
                      // 留足格间距与行高，只在极短屏缓步收紧，避免分类块压扁。
                      final cellHeight = ((box.maxHeight - 2 * gutter) / 3)
                          .clamp(42.0, 82.0);
                      return GridView.builder(
                        key: ValueKey(group),
                        controller: gridScroll,
                        padding: EdgeInsets.zero,
                        itemCount: items.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisExtent: cellHeight,
                          mainAxisSpacing: gutter,
                          crossAxisSpacing: gutter,
                        ),
                        itemBuilder: (ctx, index) =>
                            _category(ctx.palette, items[index], cellHeight),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _category(LedgerPalette colors, Category c, double height) {
    final active = c.id == selected?.id;
    final selectedFill = c.income ? colors.mist : colors.selectedTile;
    final selectedColor = c.income ? colors.accent : colors.selectedBorder;
    final iconSize = (height * .48).clamp(23.0, 34.0);
    final labelSize = (height * .22).clamp(11.0, 12.5);
    final radius = (height * .22).clamp(11.0, 14.0);
    final badgeSize = height < 56 ? 14.0 : 15.0;
    return Semantics(
      button: true,
      selected: active,
      child: Panel(
        radius: radius,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        color: active ? selectedFill : colors.canvas,
        border: active ? selectedColor : Colors.transparent,
        onTap: busy ? null : () => setState(() => selected = c),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (active)
              Positioned(
                top: 3,
                right: 0,
                child: Container(
                  width: badgeSize,
                  height: badgeSize,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selectedColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: selectedFill),
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    size: badgeSize - 5,
                    color: colors.onAccent,
                  ),
                ),
              ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CatIcon(c.icon, size: iconSize),
                gap(height < 56 ? 2 : 3),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 82),
                      child: Text(
                        c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: labelSize,
                          height: 1.15,
                          color: active ? selectedColor : colors.ink,
                          fontWeight: active
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editNote() async {
    var draft = note;
    final result = await ledgerDialog<String>(
      context,
      title: note.isEmpty ? '添加备注' : '编辑备注',
      icon: const BadgeIcon(Icons.edit_note_rounded, size: 34),
      body: (ctx) {
        final colors = ctx.palette;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const ValueKey('entry-note'),
              initialValue: note,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              maxLength: maxNoteLength,
              style: TextStyle(fontSize: 15, color: colors.ink, height: 1.45),
              cursorColor: colors.accent,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (value) => Navigator.pop(ctx, value.trim()),
              onChanged: (value) => draft = value,
              decoration: InputDecoration(
                hintText: '写下这笔账的备注…',
                hintStyle: colors.small.copyWith(fontSize: 14),
                counterStyle: colors.small,
                filled: true,
                fillColor: colors.canvas,
                contentPadding: const EdgeInsets.all(14),
                enabledBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: colors.line),
                  borderRadius: BorderRadius.circular(16),
                ),
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: colors.accent, width: 1.3),
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            gap(12),
            DialogActions(
              '完成',
              () => Navigator.pop(ctx, draft.trim()),
              secondary: note.isEmpty ? '取消' : '清空备注',
              onSecondary: note.isEmpty ? null : () => Navigator.pop(ctx, ''),
            ),
          ],
        );
      },
    );
    // 关闭、遮罩或返回只丢弃本次草稿，保留此前确认过的备注。
    if (mounted && result != null) setState(() => note = result);
  }

  Widget _details() => Panel(
    padding: const EdgeInsets.all(4),
    radius: 22,
    child: LayoutBuilder(
      builder: (ctx, box) {
        final colors = ctx.palette;
        final showIcons =
            box.maxWidth >= 300 && MediaQuery.textScalerOf(ctx).scale(12) < 15;
        Widget action(
          String label,
          VoidCallback onTap, {
          bool active = false,
          IconData? icon,
          Color? color,
          int flex = 3,
        }) {
          final foreground = active ? colors.onAction : color ?? colors.muted;
          return Expanded(
            flex: flex,
            child: Semantics(
              button: true,
              selected: active,
              child: Material(
                color: active
                    ? colors.action
                    : color != null
                    ? colors.mist
                    : colors.surface,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  child: SizedBox(
                    height: 34,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (showIcons && icon != null) ...[
                              Icon(icon, size: 16, color: foreground),
                              gap(3),
                            ],
                            Text(
                              label,
                              style: TextStyle(
                                color: foreground,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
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

        return Row(
          spacing: 2,
          children: [
            for (int i = 0; i < 3; i++)
              action(
                ['今天', '昨天', '前天'][i],
                () => setState(() => pickedDate = i == 0 ? null : daysAgo(i)),
                active: date == daysAgo(i),
              ),
            action(
              '${two(date.month)}/${two(date.day)}',
              () async {
                final v = await chooseDay(context, date);
                if (mounted && v != null) setState(() => pickedDate = v);
              },
              icon: Icons.calendar_month_outlined,
              color: colors.accent,
              flex: 5,
            ),
            SizedBox(
              height: 18,
              child: VerticalDivider(color: colors.divider, width: 8),
            ),
            action(
              note.isEmpty ? '备注' : '已备注',
              _editNote,
              icon: Icons.edit_note_rounded,
              color: note.isEmpty ? null : colors.accent,
              flex: 4,
            ),
          ],
        );
      },
    ),
  );

  Widget _keypad(LedgerPalette colors, double h, double gutter) {
    Widget button(
      String k, {
      Color? utilityColor,
      VoidCallback? action,
      double? height,
      double? radius,
      Color? bg,
      Color? fg,
    }) => Panel(
      onTap: busy ? null : action ?? () => press(k),
      radius: radius ?? 11,
      padding: EdgeInsets.zero,
      color: bg ?? utilityColor ?? colors.surface,
      border: bg ?? colors.line,
      child: SizedBox(
        height: height ?? h,
        child: Center(
          child: k == 'back'
              ? Icon(
                  Icons.backspace_outlined,
                  semanticLabel: '退格',
                  size: 20,
                  color: fg ?? colors.ink,
                )
              : Text(
                  k,
                  style:
                      (k.length == 1
                              ? colors.figure((h * .40).clamp(17.0, 20.0))
                              : colors.strong)
                          .copyWith(color: fg ?? colors.ink),
                ),
        ),
      ),
    );
    return AbsorbPointer(
      absorbing: busy,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: gutter,
        children: [
          for (final column in [
            ['1', '4', '7', '.'],
            ['2', '5', '8', '0'],
            ['3', '6', '9', 'back'],
          ])
            Expanded(
              child: Column(
                spacing: gutter,
                children: [
                  for (final k in column)
                    button(k, utilityColor: k == 'back' ? colors.pale : null),
                ],
              ),
            ),
          Expanded(
            child: Column(
              spacing: gutter,
              children: [
                editing == null
                    ? button('清零', utilityColor: colors.clearKey)
                    : button(
                        '取消',
                        utilityColor: colors.pale,
                        action: () => setState(clear),
                      ),
                Row(
                  spacing: 4,
                  children: [
                    Expanded(
                      child: button(
                        '+',
                        radius: 10,
                        utilityColor: colors.operatorKey,
                      ),
                    ),
                    Expanded(
                      child: button(
                        '−',
                        radius: 10,
                        utilityColor: colors.operatorKey,
                        action: () => press('-'),
                      ),
                    ),
                  ],
                ),
                ListenableBuilder(
                  listenable: keypad,
                  builder: (_, _) {
                    final pending = keypad.pending;
                    final ready = keypad.cents > 0;
                    return button(
                      pending
                          ? '='
                          : ready
                          ? '保存'
                          : '返回',
                      height: h * 2 + gutter + 2,
                      utilityColor: colors.pale,
                      action: save,
                      bg: pending
                          ? colors.accent
                          : ready
                          ? colors.entryAction
                          : null,
                      fg: pending
                          ? colors.onAccent
                          : ready
                          ? colors.onAction
                          : colors.ink,
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
