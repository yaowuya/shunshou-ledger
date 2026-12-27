import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../shared/dates.dart';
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
  final queueScroll = ScrollController();
  final keypad = Keypad();
  late final amountFocus = FocusNode(onKeyEvent: _amountKey);
  late final String bookId = widget.store.book.id;
  Book get book => widget.store.books.firstWhere((b) => b.id == bookId);
  DateTime? pickedDate;
  DateTime get date => pickedDate ?? daysAgo(0);
  bool income = false, busy = false;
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
    } else {
      final meal = book.mealAt(DateTime.now());
      // 常用已排满时只替换末格，不打乱前面常点的分类。
      if (meal != null && !common.contains(meal)) common.last = meal;
      selected = meal ?? common.firstOrNull;
    }
  }

  @override
  void dispose() {
    amountFocus.dispose();
    keypad.dispose();
    queueScroll.dispose();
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

  void clear() {
    editing = null;
    keypad.clear();
    note = '';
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
    try {
      keypad.press(k);
    } on FormatException catch (e) {
      toast(context, e.message);
    }
  }

  Future<void> save() async {
    if (busy) return;
    if (keypad.pending) {
      press('=');
      return;
    }
    if (keypad.cents == 0) {
      await Navigator.maybePop(context);
      return;
    }
    final c = selected;
    if (c == null) {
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
    setState(() => busy = true);
    try {
      await widget.store.save(tx, bookId: bookId);
      if (!mounted) return;
      setState(() {
        queue.removeWhere((e) => e.id == tx.id);
        queue.insert(0, tx);
        clear();
      });
      if (queueScroll.hasClients) queueScroll.jumpTo(0);
      toast(
        context,
        '$action「${c.name} ${money(tx.cents, signed: tx.income)}」',
      );
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> remove(Tx tx) async {
    if (!await confirmDeleteBill(context, book, tx) || !mounted) {
      return;
    }
    try {
      await widget.store.delete(tx.id, bookId: bookId);
      if (mounted) {
        setState(() {
          queue.removeWhere((e) => e.id == tx.id);
          if (editing?.id == tx.id) clear();
        });
      }
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final changedNote =
        note.isNotEmpty && note != (editing ?? widget.repeat)?.note;
    return PopScope(
      canPop: !changedNote || busy,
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
          final compact = box.maxHeight < 710;
          final showQueue = queue.isNotEmpty && !keyboard;
          final spacing = compact ? 6.0 : 10.0;
          final minH = keyboard ? 300.0 : (showQueue ? 554.0 : 520.0);
          final h = math.max(box.maxHeight, minH);
          return SingleChildScrollView(
            child: SizedBox(
              height: h,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  compact ? 6 : 12,
                  16,
                  compact ? 7 : 12,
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
                            if (income != (i == 1)) {
                              setState(() => changeType(i == 1));
                            }
                          },
                          horizontal: 20,
                          height: 32,
                        ),
                        const SizedBox(width: 38),
                      ],
                    ),
                    _amount(colors, compact, hidePrompt: compact && showQueue),
                    if (showQueue) _queue(),
                    Expanded(child: _categories(colors, compact)),
                    _details(),
                    if (!keyboard)
                      TextFieldTapRegion(
                        child: _keypad(
                          colors,
                          compact ? 36 : 41,
                          compact ? 5 : 6,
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
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: compact ? 6 : 13),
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
                vertical: compact ? 4 : 8,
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

  Widget _queue() => SizedBox(
    height: 34,
    child: ListView.separated(
      controller: queueScroll,
      scrollDirection: Axis.horizontal,
      itemCount: queue.length + 1,
      separatorBuilder: (_, _) => gap(6),
      itemBuilder: (ctx, i) {
        final colors = ctx.palette;
        if (i == 0) {
          return Pill('已记 ${queue.length} 笔', bg: colors.pale, horizontal: 9);
        }
        final tx = queue[i - 1];
        final active = tx.id == editing?.id;
        return Panel(
          radius: 24,
          color: active ? colors.mist : colors.surface,
          border: active ? colors.accent : colors.line,
          padding: const EdgeInsets.only(left: 10),
          onTap: () => setState(() {
            if (active) {
              clear();
            } else {
              load(tx);
            }
          }),
          child: Row(
            children: [
              Text(
                '${day(tx.date) == daysAgo(0) ? '' : '${tx.date.month}/${tx.date.day}·'}${book.cat(tx.categoryId).name}',
                style: colors.small.copyWith(color: colors.ink),
              ),
              gap(4),
              Text(
                money(tx.cents, signed: tx.income),
                style: colors.mono(tx.income ? colors.income : colors.expense),
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                iconSize: 16,
                onPressed: () => remove(tx),
                tooltip: '删除${book.cat(tx.categoryId).name}',
                icon: Icon(Icons.close, color: colors.muted),
              ),
            ],
          ),
        );
      },
    ),
  );
  Widget _categories(LedgerPalette colors, bool compact) {
    final items = options;
    return Panel(
      padding: EdgeInsets.all(compact ? 8 : 12),
      child: Column(
        children: [
          Strip([
            if (!income)
              Pill(
                '常用 · ${common.length}',
                active: group == null,
                bg: group == null ? colors.action : colors.pale,
                onTap: () => setState(() => changeType(false)),
              ),
            for (final p in book.groups(income))
              Pill(
                '${p.name} · ${book.children(p.id).length}',
                active: group == p.id,
                bg: group == p.id ? colors.action : colors.pale,
                onTap: () => setState(() {
                  group = p.id;
                  selected = options.firstOrNull;
                }),
              ),
          ]),
          Divider(height: compact ? 12 : 18),
          Expanded(
            child: items.isEmpty
                ? Center(child: Text('请先在分类管理中添加二级分类', style: colors.small))
                : LayoutBuilder(
                    builder: (context, box) {
                      final gutter = compact ? 6.0 : 8.0;
                      final columns = box.maxWidth < 250 ? 3 : 4;
                      // 先给常用的三行分配可用高度。更短的设备和更长的分类列表可纵向滑动。
                      final cellHeight = ((box.maxHeight - 2 * gutter) / 3)
                          .clamp(48.0, 88.0);
                      return GridView.builder(
                        key: ValueKey(group),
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
    final iconSize = (height * .46).clamp(22.0, 36.0);
    return Semantics(
      button: true,
      selected: active,
      child: Panel(
        radius: 15,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        color: active ? selectedFill : colors.canvas,
        border: active ? selectedColor : Colors.transparent,
        onTap: () => setState(() => selected = c),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CatIcon(c.icon, size: iconSize),
            gap(height < 56 ? 2 : 4),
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
                      fontSize: 13,
                      height: 1.24,
                      color: active ? selectedColor : colors.ink,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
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
      Color? bg,
      Color? fg,
    }) => Panel(
      onTap: busy ? null : action ?? () => press(k),
      radius: 13,
      padding: EdgeInsets.zero,
      color: bg ?? utilityColor ?? colors.surface,
      border: bg ?? colors.line,
      child: SizedBox(
        height: height ?? h,
        child: Center(
          child: k == 'back'
              ? const Icon(
                  Icons.backspace_outlined,
                  semanticLabel: '退格',
                  size: 20,
                )
              : Text(
                  k,
                  style: (k.length == 1 ? colors.figure(17) : colors.strong)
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
                      child: button('+', utilityColor: colors.operatorKey),
                    ),
                    Expanded(
                      child: button(
                        '−',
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
                      action: save,
                      bg: pending
                          ? colors.accent
                          : ready
                          ? colors.action
                          : colors.pale,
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
