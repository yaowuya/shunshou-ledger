import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'dates.dart';
import 'keypad.dart';
import 'ledger.dart';
import 'store.dart';
import 'ui.dart';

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
  final note = TextEditingController();
  final queue = <Tx>[];
  final queueScroll = ScrollController();
  Keypad keypad = Keypad();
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
  List<Category> get common {
    final result = <Category>[];
    final leaves = book.leaves.where((c) => !c.income).toList();
    for (final name in ['早餐', '中餐', '晚餐', '日常用品', '买菜', '打车', '零食', '医疗']) {
      final c = leaves.where((e) => e.name == name).firstOrNull;
      if (c != null) result.add(c);
    }
    for (final c in leaves) {
      if (result.length >= 8) break;
      if (!result.contains(c)) result.add(c);
    }
    return result;
  }

  List<Category> get options => group == null ? common : book.children(group!);
  @override
  void initState() {
    super.initState();
    final tx = widget.edit ?? widget.repeat;
    if (tx != null) {
      load(tx, repeat: widget.repeat != null);
    } else {
      changeType(false);
    }
  }

  @override
  void dispose() {
    note.dispose();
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
    keypad = Keypad(tx.cents);
    note.text = tx.note;
  }

  void clear() {
    editing = null;
    keypad = Keypad();
    note.clear();
  }

  void press(String k) {
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      setState(() {
        keypad.press(k);
      });
    } on FormatException catch (e) {
      toast(context, e.message);
    }
  }

  Future<void> inputAmount() async {
    var input = keypad.value;
    String? error;
    final result = await sheet<Keypad>(
      context,
      '输入金额',
      StatefulBuilder(
        builder: (ctx, update) {
          void accept() {
            final text = input.trim().replaceAll('−', '-');
            if (!RegExp(
              r'^\d{1,9}(?:\.\d{0,2})?(?:[+-]\d{1,9}(?:\.\d{0,2})?)?$',
            ).hasMatch(text)) {
              update(() => error = '请输入金额或加减算式，最多两位小数');
              return;
            }
            final next = Keypad();
            for (final key in text.split('')) {
              next.press(key);
            }
            Navigator.pop(ctx, next);
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                initialValue: keypad.value,
                onChanged: (v) => input = v,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onFieldSubmitted: (_) => accept(),
                decoration: InputDecoration(
                  prefixText: '¥ ',
                  errorText: error,
                  hintText: '0.00',
                ),
              ),
              gap(16),
              FilledButton(onPressed: accept, child: const Text('确定')),
            ],
          );
        },
      ),
    );
    if (mounted && result != null) setState(() => keypad = result);
  }

  Future<void> save() async {
    if (busy) return;
    if (keypad.pending) {
      press('=');
      return;
    }
    if (keypad.cents == 0) {
      Navigator.pop(context);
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
      note: note.text.trim(),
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
    if (!await confirm(
          context,
          '确认删除这笔${tx.income ? '收入' : '支出'}？',
          '删除后将无法恢复',
        ) ||
        !mounted) {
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
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PageFrame(
      child: LayoutBuilder(
        builder: (context, box) {
          final compact = box.maxHeight < 710;
          final spacing = compact ? 8.0 : 12.0;
          final minH =
              (keyboard
                  ? 345.0
                  : compact
                  ? 555.0
                  : 635.0) +
              (queue.isEmpty ? 0 : 42);
          final h = math.max(box.maxHeight, minH);
          return SingleChildScrollView(
            child: SizedBox(
              height: h,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  compact ? 8 : 16,
                  16,
                  compact ? 8 : 14,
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
                          (i) => setState(() => changeType(i == 1)),
                          horizontal: 20,
                          height: 32,
                        ),
                        const SizedBox(width: 38),
                      ],
                    ),
                    _amount(compact),
                    if (queue.isNotEmpty && !keyboard) _queue(),
                    Expanded(child: _categories(compact)),
                    _details(compact),
                    if (!keyboard) _keypad(compact ? 43 : 50),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _amount(bool compact) {
    final c = selected;
    return Panel(
      radius: 26,
      hero: true,
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: compact ? 9 : 15),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  label: '金额输入',
                  child: GestureDetector(
                    onTap: inputAmount,
                    child: Row(
                      children: [
                        Text(
                          income ? '+¥' : '¥',
                          style: figure(23, income ? green : orange),
                        ),
                        gap(6),
                        Expanded(
                          child: fit(
                            keypad.value.isEmpty ? '0.00' : keypad.value,
                            figure(35, keypad.value.isEmpty ? muted : ink),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                gap(4),
                Text(
                  prompts[c?.name] ??
                      (income ? '每一份收获都值得被好好记录 ✨' : '记下这一笔，把日子过得更清晰'),
                  style: small,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          gap(8),
          if (c != null)
            Panel(
              radius: 20,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
                          style: small,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          c.name,
                          style: strong.copyWith(color: blue, fontSize: 13),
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
      itemBuilder: (_, i) {
        if (i == 0) {
          return Pill('已记 ${queue.length} 笔', bg: pale, horizontal: 9);
        }
        final tx = queue[i - 1];
        final active = tx.id == editing?.id;
        return Panel(
          radius: 24,
          color: active ? mist : white,
          border: active ? blue : line,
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
                style: small.copyWith(color: ink),
              ),
              gap(4),
              Text(
                money(tx.cents, signed: tx.income),
                style: mono(tx.income ? green : orange),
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
                icon: const Icon(Icons.close, color: muted),
              ),
            ],
          ),
        );
      },
    ),
  );
  Widget _categories(bool compact) {
    final items = options;
    return Panel(
      padding: EdgeInsets.all(compact ? 9 : 13),
      child: Column(
        children: [
          Strip([
            if (!income)
              Pill(
                '常用 · ${common.length}',
                active: group == null,
                bg: group == null ? ink : pale,
                onTap: () => setState(() => changeType(false)),
              ),
            for (final p in book.groups(income))
              Pill(
                '${p.name} · ${book.children(p.id).length}',
                active: group == p.id,
                bg: group == p.id ? ink : pale,
                onTap: () => setState(() {
                  group = p.id;
                  selected = options.firstOrNull;
                }),
              ),
          ]),
          Divider(height: compact ? 12 : 20),
          Expanded(
            child: items.isEmpty
                ? const Center(child: Text('请先在分类管理中添加二级分类', style: small))
                : GridView.builder(
                    key: ValueKey(group),
                    padding: EdgeInsets.zero,
                    itemCount: items.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: MediaQuery.sizeOf(context).width < 350
                          ? 2
                          : 3,
                      mainAxisExtent: compact ? 39 : 45,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                    ),
                    itemBuilder: (_, i) {
                      final c = items[i];
                      final active = c.id == selected?.id;
                      return Semantics(
                        selected: active,
                        child: Panel(
                          radius: 15,
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          color: active ? mist : pale,
                          border: active ? blue : Colors.transparent,
                          onTap: () => setState(() => selected = c),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              CatIcon(c.icon, size: 24),
                              gap(4),
                              Flexible(
                                child: Text(
                                  c.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: small.copyWith(
                                    color: active ? blue : ink,
                                    fontWeight: active
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _details(bool compact) => Panel(
    padding: EdgeInsets.symmetric(horizontal: 12, vertical: compact ? 5 : 10),
    child: Column(
      children: [
        Row(
          children: [
            const BadgeIcon(
              Icons.edit_note_rounded,
              color: muted,
              bg: pale,
              size: 28,
            ),
            gap(8),
            Expanded(
              child: TextField(
                controller: note,
                style: const TextStyle(fontSize: 13),
                textInputAction: TextInputAction.done,
                maxLength: 2000,
                onTapOutside: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 8),
                  hintText: '写句备注，留住这笔开销的小故事...',
                  counterText: '',
                ),
              ),
            ),
          ],
        ),
        Divider(height: compact ? 10 : 16),
        Row(
          children: [
            for (int i = 0; i < 3; i++) ...[
              Pill(
                ['今天', '昨天', '前天'][i],
                active: date == daysAgo(i),
                bg: date == daysAgo(i) ? ink : pale,
                height: 30,
                horizontal: compact ? 8 : 11,
                onTap: () =>
                    setState(() => pickedDate = i == 0 ? null : daysAgo(i)),
              ),
              gap(5),
            ],
            const Spacer(),
            Pill(
              '${two(date.month)}/${two(date.day)}',
              icon: Icons.calendar_month_outlined,
              horizontal: 9,
              bg: mist,
              fg: blue,
              height: 30,
              onTap: () async {
                final v = await chooseDay(context, date);
                if (mounted && v != null) setState(() => pickedDate = v);
              },
            ),
          ],
        ),
      ],
    ),
  );
  Widget _keypad(double h) {
    final ready = keypad.cents > 0 || keypad.pending;
    Widget button(
      String k, {
      bool utility = false,
      VoidCallback? action,
      double? height,
      Color? bg,
      Color? fg,
    }) => Panel(
      onTap: busy ? null : action ?? () => press(k),
      radius: 15,
      padding: EdgeInsets.zero,
      color: bg ?? (utility ? pale : white),
      border: bg ?? line,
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
                  style: (k.length == 1 ? figure(19) : strong).copyWith(
                    color: fg ?? ink,
                  ),
                ),
        ),
      ),
    );
    return AbsorbPointer(
      absorbing: busy,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          for (final column in [
            ['1', '4', '7', '.'],
            ['2', '5', '8', '0'],
            ['3', '6', '9', 'back'],
          ])
            Expanded(
              child: Column(
                spacing: 8,
                children: [
                  for (final k in column) button(k, utility: k == 'back'),
                ],
              ),
            ),
          Expanded(
            child: Column(
              spacing: 8,
              children: [
                editing == null
                    ? button('清零', utility: true)
                    : button(
                        '取消',
                        utility: true,
                        action: () => setState(clear),
                      ),
                Row(
                  spacing: 4,
                  children: [
                    Expanded(child: button('+', utility: true)),
                    Expanded(
                      child: button(
                        '−',
                        utility: true,
                        action: () => press('-'),
                      ),
                    ),
                  ],
                ),
                button(
                  keypad.pending
                      ? '='
                      : ready
                      ? '保存'
                      : '返回',
                  height: h * 2 + 8,
                  action: save,
                  bg: keypad.pending
                      ? blue
                      : ready
                      ? ink
                      : pale,
                  fg: ready ? white : ink,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
