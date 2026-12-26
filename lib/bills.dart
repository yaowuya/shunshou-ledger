import 'package:flutter/material.dart';

import 'dates.dart';
import 'entry.dart';
import 'filter.dart';
import 'ledger.dart';
import 'store.dart';
import 'ui.dart';

class BillsPage extends StatefulWidget {
  const BillsPage({super.key, required this.store, required this.initial});
  final LedgerStore store;
  final BillsQuery initial;
  @override
  State<BillsPage> createState() => _BillsPageState();
}

class _BillsPageState extends State<BillsPage> {
  final search = TextEditingController();
  late bool? income = widget.initial.income;
  late DateSpan? custom = widget.initial.range;
  late int period = custom == null ? 0 : 4;
  DateSpan? get range => switch (period) {
    1 => DateSpan(daysAgo(0), daysAgo(0)),
    2 => DateSpan(daysAgo(6), daysAgo(0)),
    3 => monthToDate(daysAgo(0)),
    4 => custom,
    _ => null,
  };
  late Set<String>? parents = widget.initial.parents;
  late String? child = widget.initial.childId;
  late String? label = widget.initial.label;
  bool amount = false;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void resetCategory() {
    parents = null;
    child = null;
    label = null;
  }

  void reset() {
    setState(() {
      resetCategory();
      period = 0;
      custom = null;
      income = null;
      amount = false;
      search.clear();
    });
  }

  Future<void> pick(int index) async {
    if (index == 4) {
      final next = await chooseSpan(context, initial: range);
      if (!mounted || next == null) return;
      custom = next;
    }
    setState(() => period = index);
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.store.book;
    final filtered = BillsQuery(
      income: income,
      range: range,
      parents: parents,
      childId: child,
    ).apply(book, search: search.text, amount: amount);
    final groups = book.categories.where(
      (c) => c.primary && (income == null || c.income == income),
    );
    final expense = filtered.total(false), incoming = filtered.total(true);
    final today = daysAgo(0);
    final specific = label != null && (child != null || parents?.length != 1);
    return BillList(
      store: widget.store,
      rows: filtered,
      amount: amount,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(
            '账单明细',
            subtitle:
                '${today.year}年${today.month}月 · 全账本 ${book.rows.length} 笔',
            trailing: Segments(
              const ['全部', '支出', '收入'],
              income == null
                  ? 0
                  : income!
                  ? 2
                  : 1,
              (i) => setState(() {
                income = [null, false, true][i];
                resetCategory();
              }),
              horizontal: 10,
            ),
          ),
          gap(16),
          SearchBox(search, '搜索分类、备注或金额', (_) => setState(() {})),
          gap(10),
          Strip([
            for (final (i, text) in [
              '全部时间',
              '今天',
              '近7天',
              '本月',
              period == 4 ? range!.label : '自定义日期',
            ].indexed)
              Pill(
                text,
                height: 30,
                horizontal: 10,
                active: period == i,
                accent: true,
                onTap: () => pick(i),
              ),
          ]),
          gap(8),
          Strip([
            Pill(
              '全部分类',
              active: parents == null && child == null,
              onTap: () => setState(resetCategory),
            ),
            if (specific)
              Pill(label!, active: true, onTap: () => setState(resetCategory)),
            for (final g in groups)
              Pill(
                g.name,
                active: !specific && parents?.contains(g.id) == true,
                onTap: () => setState(() {
                  resetCategory();
                  parents = {g.id};
                }),
              ),
          ]),
          gap(12),
          Panel(
            color: pale,
            border: pale,
            radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '共 ${filtered.length} 笔${income == true ? '' : ' · 支出 ${money(expense)}'}${income == true || incoming > 0 ? ' · 收入 ${money(incoming, signed: true)}' : ''}',
                    style: small.copyWith(color: ink),
                  ),
                ),
                Pill(
                  amount ? '按金额 ↓' : '按时间 ↓',
                  horizontal: 6,
                  bg: pale,
                  fg: blue,
                  onTap: () => setState(() => amount = !amount),
                ),
              ],
            ),
          ),
          gap(16),
          if (filtered.isEmpty)
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 12),
              child: Column(
                children: [
                  const Icon(Icons.search_off_rounded, color: muted, size: 32),
                  gap(12),
                  const Text('翻遍账本也没找到这笔呢', style: strong),
                  gap(6),
                  const Text('换个关键词、分类或日期范围试试吧 🌿', style: small),
                  gap(14),
                  Pill('重置筛选', fg: blue, bg: mist, onTap: reset),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class BillList extends StatefulWidget {
  const BillList({
    super.key,
    required this.store,
    required this.rows,
    required this.header,
    this.amount = false,
    this.footer,
  });
  final LedgerStore store;
  final List<Tx> rows;
  final Widget header;
  final Widget? footer;
  final bool amount;
  @override
  State<BillList> createState() => _BillListState();
}

class _BillListState extends State<BillList> {
  String? open;
  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final dates = <DateTime, (int, int)>{};
    for (final t in rows) {
      final k = day(t.date);
      final (out, inc) = dates[k] ?? (0, 0);
      dates[k] = t.income ? (out, inc + t.cents) : (out + t.cents, inc);
    }
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: screenPadding,
      itemCount: rows.length + 2,
      itemBuilder: (context, i) {
        if (i == 0) return widget.header;
        if (i > rows.length) return widget.footer ?? const SizedBox.shrink();
        final tx = rows[i - 1];
        final d = day(tx.date);
        final first = i == 1 || !widget.amount && day(rows[i - 2].date) != d;
        final last =
            i == rows.length || !widget.amount && day(rows[i].date) != d;
        final (out, inc) = dates[d]!;
        const radius = Radius.circular(22);
        final shape = BorderRadius.vertical(
          top: first ? radius : Radius.zero,
          bottom: last ? radius : Radius.zero,
        );
        return Column(
          key: ValueKey(tx.id),
          children: [
            if (first && !widget.amount) ...[
              if (i > 1) gap(16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: fit(
                        '${d.year == DateTime.now().year ? '' : '${d.year}年'}${dayTitle(d)}',
                        strong,
                      ),
                    ),
                    gap(6),
                    Expanded(
                      flex: inc > 0 && out > 0 ? 3 : 2,
                      child: FittedBox(
                        alignment: Alignment.centerRight,
                        fit: BoxFit.scaleDown,
                        child: Row(
                          spacing: 5,
                          children: [
                            if (inc > 0)
                              Pill(
                                money(inc, signed: true),
                                bg: mint,
                                fg: green,
                                height: 24,
                                horizontal: 9,
                              ),
                            if (out > 0)
                              Pill(
                                money(out),
                                bg: peach,
                                fg: orange,
                                height: 24,
                                horizontal: 9,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              gap(9),
            ],
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: white,
                borderRadius: shape,
                border: Border(
                  left: const BorderSide(color: line),
                  right: const BorderSide(color: line),
                  top: const BorderSide(color: line),
                  bottom: last
                      ? const BorderSide(color: line)
                      : BorderSide.none,
                ),
              ),
              child: _SwipeBill(
                store: widget.store,
                tx: tx,
                showDate: widget.amount,
                isOpen: open == tx.id,
                onChange: (v) => setState(() => open = v ? tx.id : null),
              ),
            ),
          ],
        );
      },
    );
  }
}

Future<bool> _delete(BuildContext context, LedgerStore store, Tx tx) async {
  if (!await confirm(
    context,
    '确认删除这笔${tx.income ? '收入' : '支出'}？',
    '${store.book.cat(tx.categoryId).name} · ${money(tx.cents)}，删除后将无法恢复。',
  )) {
    return false;
  }
  try {
    await store.delete(tx.id);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, errorText(e));
    return false;
  }
}

class _SwipeBill extends StatelessWidget {
  const _SwipeBill({
    required this.store,
    required this.tx,
    required this.showDate,
    required this.isOpen,
    required this.onChange,
  });
  final LedgerStore store;
  final Tx tx;
  final bool showDate, isOpen;
  final ValueChanged<bool> onChange;
  @override
  Widget build(BuildContext context) {
    final c = store.book.cat(tx.categoryId);
    final line2 = [
      if (showDate) isoDay(tx.date),
      clock(tx.date),
      store.book.parent(tx).name,
      if (tx.note.isNotEmpty) tx.note,
    ].join(' · ');
    double distance = 0;
    return GestureDetector(
      onHorizontalDragStart: (_) => distance = 0,
      onHorizontalDragUpdate: (d) => distance += d.delta.dx,
      onHorizontalDragEnd: (d) {
        if (distance.abs() > 16 || d.velocity.pixelsPerSecond.dx.abs() > 180) {
          onChange(distance < 0);
        }
      },
      child: Stack(
        children: [
          if (isOpen)
            Positioned.fill(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  for (final edit in [true, false])
                    SizedBox(
                      width: 64,
                      height: double.infinity,
                      child: Material(
                        color: edit ? blue : orange,
                        child: InkWell(
                          onTap: () {
                            onChange(false);
                            if (edit) {
                              openEntry(context, store, edit: tx);
                            } else {
                              _delete(context, store, tx);
                            }
                          },
                          child: Center(
                            child: Text(
                              edit ? '编辑' : '删除',
                              style: strong.copyWith(color: white),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(isOpen ? -128 : 0, 0, 0),
            child: Material(
              color: white,
              child: InkWell(
                onTap: () {
                  if (isOpen) {
                    onChange(false);
                    return;
                  }
                  FocusManager.instance.primaryFocus?.unfocus();
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => DetailPage(store: store, id: tx.id),
                    ),
                  );
                },
                onLongPress: () => onChange(!isOpen),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 13,
                  ),
                  child: Row(
                    children: [
                      CatIcon(c.icon),
                      gap(11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.name,
                              style: strong,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            gap(3),
                            Text(
                              line2,
                              style: small,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      gap(8),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * .34,
                        ),
                        child: fit(
                          money(tx.cents, signed: tx.income),
                          figure(15, tx.income ? green : ink),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class DetailPage extends StatelessWidget {
  const DetailPage({super.key, required this.store, required this.id});
  final LedgerStore store;
  final String id;
  @override
  Widget build(BuildContext context) => PageFrame(
    child: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final tx = store.book.rows.where((r) => r.id == id).firstOrNull;
        if (tx == null) {
          return Column(
            children: [const RoundBack(), gap(28), const Text('这笔账单已删除')],
          );
        }
        final c = store.book.cat(tx.categoryId);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const RoundBack(),
                Text('账单详情', style: strong.copyWith(fontSize: 16)),
                Pill(
                  '再记一笔',
                  fg: ink,
                  onTap: () => openEntry(context, store, repeat: tx),
                ),
              ],
            ),
            gap(20),
            Panel(
              hero: true,
              radius: 26,
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  CatIcon(c.icon, size: 52),
                  gap(14),
                  Text(
                    '${store.book.parent(tx).name} / ${c.name}',
                    style: strong,
                    textAlign: TextAlign.center,
                  ),
                  gap(5),
                  fit(
                    money(tx.cents, signed: tx.income),
                    figure(32, tx.income ? green : ink),
                  ),
                  gap(18),
                  FittedBox(
                    child: Pill(
                      '每一笔记录，都是对生活的关照 🌿',
                      bg: tx.income ? mint : peach,
                      fg: tx.income ? green : orange,
                    ),
                  ),
                ],
              ),
            ),
            gap(16),
            Panel(
              child: Column(
                children: [
                  for (final (label, val) in [
                    ('记录时间', '${isoDay(tx.date)} ${clock(tx.date)}'),
                    ('所属账本', store.book.name),
                    ('备注说明', tx.note.isEmpty ? '无' : tx.note),
                  ]) ...[
                    if (label != '记录时间') const Divider(height: 28),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: small),
                        gap(14),
                        Expanded(
                          child: Text(
                            val,
                            style: strong.copyWith(fontSize: 13),
                            textAlign: TextAlign.right,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            gap(20),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Pill(
                    '删除账单',
                    height: 46,
                    size: 14,
                    fg: orange,
                    onTap: () async {
                      if (await _delete(context, store, tx) &&
                          context.mounted) {
                        Navigator.pop(context);
                      }
                    },
                  ),
                ),
                Expanded(
                  child: Pill(
                    '编辑这笔',
                    active: true,
                    height: 46,
                    size: 14,
                    onTap: () => openEntry(context, store, edit: tx),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}
