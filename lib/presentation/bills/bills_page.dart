import 'package:flutter/material.dart';

import '../../application/ledger_store.dart';
import '../../domain/filter.dart';
import '../../domain/ledger.dart';
import '../entry/entry_page.dart';
import '../shared/dates.dart';
import '../shared/studio.dart';
import '../shared/ui.dart';
import 'studio_bills.dart';
import 'studio_detail.dart';

/// 从入口查询初始化明细。相对期间随本地日期更新，自定义日期保持不变。
class BillsPage extends StatefulWidget {
  const BillsPage({
    super.key,
    required this.store,
    required this.initial,
    this.clock = DateTime.now,
    this.onBack,
  });
  final DateTime Function() clock;
  final LedgerStore store;
  final BillsQuery initial;
  final VoidCallback? onBack;
  @override
  State<BillsPage> createState() => _BillsPageState();
}

enum _Period {
  all('全部时间', ''),
  today('今天', '仅今天'),
  yesterday('昨天', '仅昨天'),
  week('近7天', '近 7 天'),
  month('本月', '本月至今'),
  year('本年', '本年至今'),
  custom('自定义日期', '指定日期');

  const _Period(this.title, this.tag);
  final String title, tag;
}

class _BillsPageState extends State<BillsPage> {
  final search = TextEditingController();
  late bool? income = widget.initial.income;
  late DateSpan? custom = widget.initial.range;
  late _Period period = widget.initial.currentMonth
      ? _Period.month
      : custom == null
      ? _Period.all
      : _Period.custom;
  DateSpan? rangeFor(_Period option, DateTime today) {
    DateTime ago(int n) => DateTime(today.year, today.month, today.day - n);
    return switch (option) {
      _Period.all => null,
      _Period.today => DateSpan(today, today),
      _Period.yesterday => DateSpan(ago(1), ago(1)),
      _Period.week => DateSpan(ago(6), today),
      _Period.month => monthToDate(today),
      _Period.year => DateSpan(DateTime(today.year), today),
      _Period.custom => custom,
    };
  }

  String _rangeLabel(_Period option, DateSpan? dates, DateTime today) {
    if (dates == null) return '全部日期';
    if (option == _Period.month) return '${today.month} 月';
    if (option == _Period.year) return '${today.year} 年';
    return studioDateRange(dates, today);
  }

  Future<void> choosePeriod() async {
    FocusScope.of(context).unfocus();
    final today = widget.clock();
    final choice = await showDialog<_Period>(
      context: context,
      builder: (ctx) => StudioBillDialog(
        '选择范围',
        children: [
          for (final option in const [
            _Period.today,
            _Period.week,
            _Period.month,
            _Period.year,
            _Period.yesterday,
            _Period.all,
            _Period.custom,
          ])
            StudioRangeChoice(
              title: switch (option) {
                _Period.week => '近 7 天',
                _Period.all => '全部日期',
                _ => option.title,
              },
              subtitle: option == _Period.all || option == _Period.custom
                  ? ''
                  : _rangeLabel(option, rangeFor(option, today), today),
              selected: period == option,
              onTap: () => Navigator.pop(ctx, option),
            ),
        ],
      ),
    );
    if (mounted && choice != null) await pick(choice);
  }

  late Set<String>? parents = widget.initial.parents;
  late String? child = widget.initial.childId;
  late String? label = widget.initial.label;
  bool amount = false, filtersOpen = false;
  final _results = BillQueryCache();

  void toggleFilters() {
    if (filtersOpen) FocusScope.of(context).unfocus();
    setState(() => filtersOpen = !filtersOpen);
  }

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
      period = context.palette.isStudio ? _Period.month : _Period.all;
      custom = null;
      income = null;
      amount = false;
      search.clear();
    });
  }

  Future<void> pick(_Period option) async {
    if (option == _Period.custom) {
      final next = await chooseSpan(
        context,
        initial: rangeFor(period, widget.clock()),
      );
      if (!mounted || next == null) return;
      custom = next;
    }
    setState(() => period = option);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final book = widget.store.book;
    final today = widget.clock();
    final activeRange = rangeFor(period, today);
    final result = _results.resolve(
      book,
      BillsQuery(
        income: income,
        range: activeRange,
        parents: parents,
        childId: child,
      ),
      search: search.text,
      amount: amount,
    );
    final filtered = result.rows;
    final groups = book.categories.where(
      (c) => c.primary && (income == null || c.income == income),
    );
    final expense = result.expense, incoming = result.income;
    final rangeText = activeRange == null
        ? '全部时间'
        : activeRange.days == 1
        ? isoDay(activeRange.start)
        : activeRange.label;
    final groupId = child == null && parents?.length == 1
        ? parents!.single
        : null;
    final categoryId = child ?? groupId;
    final selectedCategory = categoryId != null
        ? book.cat(categoryId).name
        : parents == null
        ? null
        : label ?? '组合分类';
    final compact =
        MediaQuery.sizeOf(context).width < 360 &&
        activeRange != null &&
        income != null &&
        selectedCategory != null;
    final direction = income == null
        ? null
        : income!
        ? '仅收入'
        : '仅支出';
    final ambiguous =
        selectedCategory == period.tag || selectedCategory == direction;
    final narrowed =
        income != null || selectedCategory != null || search.text.isNotEmpty;
    final hasFilter = activeRange != null || narrowed;
    final blank = book.rows.isEmpty && !hasFilter;
    final directionIndex = income == null
        ? 0
        : income!
        ? 2
        : 1;

    void changeDirection(int i) => setState(() {
      income = [null, false, true][i];
      // 同向或切回“全部”时保留已有分类。反向分类才需要清除。
      if (income != null &&
          ((child != null && book.cat(child!).income != income) ||
              (parents != null &&
                  !parents!.any((id) => book.cat(id).income == income)))) {
        resetCategory();
      }
    });

    Widget tag(String text, String tooltip, VoidCallback onRemove) => Tooltip(
      message: tooltip,
      child: Pill(
        text,
        active: true,
        fg: colors.accent,
        bg: colors.mist,
        horizontal: compact ? 4 : 7,
        height: 36,
        icon: Icons.close_rounded,
        onTap: onRemove,
      ),
    );

    late final categories = Strip(
      [
        if (activeRange != null)
          tag(period.tag, '移除日期筛选', () => pick(_Period.all)),
        if (direction != null)
          tag(direction, '移除收支筛选', () => changeDirection(0)),
        if (selectedCategory != null)
          tag(
            ambiguous ? '分类 · $selectedCategory' : selectedCategory,
            '移除分类筛选',
            () => setState(resetCategory),
          ),
        Pill(
          '全部分类',
          active: selectedCategory == null,
          onTap: () => setState(resetCategory),
        ),
        for (final g in groups)
          if (g.id != groupId)
            Pill(
              g.name,
              onTap: () => setState(() {
                resetCategory();
                parents = {g.id};
              }),
            ),
      ],
      // 改选或收起时回到开头，横滑浏览也不会把当前条件留在屏外。
      key: ValueKey((filtersOpen, period, income, groupId, child, label)),
    );
    final sort = Pill(
      amount ? '按金额 ↓' : '按时间 ↓',
      horizontal: 6,
      bg: colors.isStudio ? colors.mist : colors.pale,
      fg: colors.accent,
      onTap: () => setState(() => amount = !amount),
    );

    if (colors.isStudio) {
      final fromMonthTotal =
          period == _Period.month &&
          widget.initial.currentMonth &&
          widget.initial.income == income &&
          income != null &&
          selectedCategory == null;
      // 仅默认的本月至今范围不应遮住新账本的首笔入口。
      final defaultRange = !narrowed && period == _Period.month;
      final firstEntry = blank || (book.rows.isEmpty && defaultRange);
      return BillList._studio(
        store: widget.store,
        result: result,
        today: today,
        showDailyTotals: filtersOpen,
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StudioHeader('账单明细', onBack: widget.onBack),
            StudioBillSearch(
              controller: search,
              onChanged: (_) => setState(() {}),
              expanded: filtersOpen,
              toggle: toggleFilters,
            ),
            StudioBillFilters(
              date: fromMonthTotal
                  ? (income! ? '本月收入' : '本月支出')
                  : _rangeLabel(period, activeRange, today),
              onDate: choosePeriod,
              direction: directionIndex,
              onDirection: changeDirection,
            ),
            if (filtersOpen) ...[
              categories,
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  sort,
                  if (filtered.isNotEmpty && (!defaultRange || amount))
                    TextButton(onPressed: reset, child: const Text('重置筛选')),
                ],
              ),
              gap(8),
            ] else if (selectedCategory != null || amount) ...[
              Strip([
                if (selectedCategory != null)
                  tag(
                    selectedCategory,
                    '移除分类筛选',
                    () => setState(resetCategory),
                  ),
                if (amount) sort,
              ]),
              gap(8),
            ],
            StudioBillSummary(result: result, income: income),
            if (filtered.isEmpty) ...[
              gap(12),
              StudioBillEmpty(
                emptyBook: firstEntry,
                action: firstEntry
                    ? '记录第一笔'
                    : defaultRange
                    ? '查看全部日期'
                    : '重置筛选',
                onTap: firstEntry
                    ? () => openEntry(context, widget.store)
                    : defaultRange
                    ? () => pick(_Period.all)
                    : reset,
              ),
            ],
          ],
        ),
      );
    }

    return BillList(
      store: widget.store,
      result: result,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(
            '账单明细',
            onBack: widget.onBack,
            trailing: Segments(
              const ['全部', '支出', '收入'],
              directionIndex,
              changeDirection,
              horizontal: 10,
            ),
          ),
          gap(10),
          // Android 上输入框不能把标题、统计和空结果一起并入自己的点击区域。
          Semantics(
            container: true,
            child: SearchBox(
              search,
              '搜索分类、金额或备注',
              (_) => setState(() {}),
              key: const ValueKey('bills-search'),
            ),
          ),
          gap(8),
          Row(
            children: [
              Expanded(child: categories),
              gap(6),
              Semantics(
                expanded: filtersOpen,
                child: Pill(
                  filtersOpen ? '收起' : '筛选',
                  icon: compact
                      ? null
                      : filtersOpen
                      ? Icons.keyboard_arrow_up
                      : Icons.tune_rounded,
                  horizontal: 7,
                  fg: colors.accent,
                  bg: colors.mist,
                  active: filtersOpen || hasFilter,
                  accent: true,
                  onTap: toggleFilters,
                ),
              ),
            ],
          ),
          if (filtersOpen) ...[
            gap(8),
            Strip([
              for (final option in _Period.values.where(
                (p) => p != _Period.year,
              ))
                Pill(
                  option.title,
                  height: 32,
                  horizontal: 7,
                  active: period == option,
                  accent: true,
                  onTap: () => pick(option),
                ),
            ]),
          ],
          if (hasFilter) ...[
            gap(5),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$rangeText · ${filtered.length} 笔',
                    style: colors.small,
                  ),
                ),
                if (filtered.isNotEmpty)
                  Semantics(
                    container: true,
                    button: true,
                    child: InkWell(
                      onTap: reset,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 7,
                        ),
                        child: Text(
                          '重置筛选',
                          style: colors.small.copyWith(color: colors.accent),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          gap(hasFilter ? 5 : 10),
          Panel(
            color: colors.pale,
            border: colors.pale,
            radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    container: true,
                    liveRegion: true,
                    child: Text(
                      '共 ${filtered.length} 笔${income == true ? '' : ' · 支出 ${money(expense)}'}${income == true || incoming > 0 ? ' · 收入 ${money(incoming, signed: true)}' : ''}',
                      style: colors.small.copyWith(color: colors.ink),
                    ),
                  ),
                ),
                sort,
              ],
            ),
          ),
          gap(16),
          if (blank)
            Panel(
              child: Column(
                children: [
                  gap(10),
                  const BadgeIcon(Icons.receipt_long_outlined),
                  gap(10),
                  Text('这个账本还没有记录', style: colors.strong),
                  gap(14),
                  Pill(
                    '记录第一笔',
                    fg: colors.accent,
                    bg: colors.mist,
                    onTap: () => openEntry(context, widget.store),
                  ),
                  gap(10),
                ],
              ),
            )
          else if (filtered.isEmpty)
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 12),
              child: Column(
                children: [
                  Icon(Icons.search_off_rounded, color: colors.muted, size: 32),
                  gap(12),
                  Text('没有符合条件的账单', style: colors.strong),
                  gap(6),
                  Text('试试其他关键词、分类或日期范围', style: colors.small),
                  gap(14),
                  Pill(
                    '重置筛选',
                    fg: colors.accent,
                    bg: colors.mist,
                    onTap: reset,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 按筛选结果延迟构建流水；时间排序按日分组，金额排序在行内标日期。
class BillList extends StatefulWidget {
  const BillList({
    super.key,
    required this.store,
    required this.result,
    required this.header,
    this.footer,
  }) : _today = null,
       _showDailyTotals = false;
  const BillList._studio({
    required this.store,
    required this.result,
    required this.header,
    required this._today,
    required this._showDailyTotals,
  }) : footer = null;
  final DateTime? _today;
  final bool _showDailyTotals;
  final LedgerStore store;
  final BillResult result;
  List<Tx> get rows => result.rows;
  bool get amount => result.amount;
  final Widget header;
  final Widget? footer;
  @override
  State<BillList> createState() => _BillListState();
}

class _BillListState extends State<BillList> {
  String? open;
  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final colors = context.palette;
    final inset = studioInset(context);
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: colors.isStudio
          ? EdgeInsets.fromLTRB(inset, 0, inset, 16)
          : screenPadding,
      itemCount: rows.length + 2,
      itemBuilder: (context, i) {
        if (i == 0) return widget.header;
        if (i > rows.length) return widget.footer ?? const SizedBox.shrink();
        final tx = rows[i - 1];
        final d = tx.date;
        final first =
            i == 1 || !widget.amount && dayKey(rows[i - 2].date) != dayKey(d);
        final last =
            i == rows.length ||
            !widget.amount && dayKey(rows[i].date) != dayKey(d);
        final bill = StudioBillRow(
          store: widget.store,
          tx: tx,
          showDate: widget.amount,
          isOpen: open == tx.id,
          onChange: (v) => setState(() => open = v ? tx.id : null),
        );
        final radius = Radius.circular(
          colors.isStudio ? colors.cardRadius : 22,
        );
        final shape = BorderRadius.vertical(
          top: first ? radius : Radius.zero,
          bottom: last ? radius : Radius.zero,
        );
        if (colors.isStudio) {
          final inset = colors == midnightBeat ? 3.0 : 15.0;
          return Column(
            key: ValueKey(tx.id),
            children: [
              if (first && !widget.amount) ...[
                StudioBillDay(date: d, today: widget._today ?? DateTime.now()),
                if (widget._showDailyTotals) ...[
                  StudioBillTotals.daily(widget.result.totalsOn(d)),
                  gap(8),
                ],
              ],
              if (first && widget.amount) gap(12),
              ClipRRect(
                borderRadius: shape,
                child: ColoredBox(
                  color: colors == midnightBeat
                      ? Colors.transparent
                      : colors.surface,
                  child: Column(
                    children: [
                      if (!first)
                        Divider(
                          height: 1,
                          indent: inset,
                          endIndent: inset,
                          color: colors.line,
                        ),
                      bill,
                    ],
                  ),
                ),
              ),
            ],
          );
        }
        final (out, inc) = widget.result.totalsOn(d);
        final edge = BorderSide(color: colors.line);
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
                        colors.strong,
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
                                bg: colors.mint,
                                fg: colors.income,
                                height: 24,
                                horizontal: 9,
                              ),
                            if (out > 0)
                              Pill(
                                money(out),
                                bg: colors.peach,
                                fg: colors.expense,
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
                color: colors.surface,
                borderRadius: shape,
                border: Border(
                  left: edge,
                  right: edge,
                  top: first ? edge : BorderSide.none,
                  bottom: last ? edge : BorderSide.none,
                ),
              ),
              // 圆角边框各边必须同色，行间分隔线在外框内单独绘制。
              child: Container(
                decoration: first
                    ? null
                    : BoxDecoration(
                        border: Border(top: BorderSide(color: colors.divider)),
                      ),
                child: bill,
              ),
            ),
          ],
        );
      },
    );
  }
}

Future<bool> _delete(BuildContext context, LedgerStore store, Tx tx) async {
  final book = store.book;
  final studio = context.palette.isStudio;
  final confirmed = studio
      ? await confirmStudioBillDelete(context, book, tx)
      : await confirmDeleteBill(context, book, tx);
  if (!confirmed) return false;
  try {
    await store.delete(tx.id, bookId: book.id, expected: studio ? tx : null);
    if (studio && context.mounted) toast(context, '账单已删除');
    return true;
  } catch (e) {
    if (context.mounted) toast(context, errorText(e));
    return false;
  }
}

/// 概览和明细共用左滑、长按及详情操作，分组与圆角由列表负责。
class StudioBillRow extends StatelessWidget {
  const StudioBillRow({
    super.key,
    required this.store,
    required this.tx,
    this.showDate = false,
    required this.isOpen,
    required this.onChange,
  });
  final LedgerStore store;
  final Tx tx;
  final bool showDate, isOpen;
  final ValueChanged<bool> onChange;
  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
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
                        color: edit ? colors.accent : colors.danger,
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
                              style: colors.strong.copyWith(
                                color: edit ? colors.onAccent : colors.onDanger,
                              ),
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
              color: colors == midnightBeat
                  ? Colors.transparent
                  : colors.surface,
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
                child: colors.isStudio
                    ? Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: colors == midnightBeat ? 3 : 15,
                        ),
                        child: StudioTransaction(
                          book: store.book,
                          tx: tx,
                          showDate: showDate,
                        ),
                      )
                    : _originalRow(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _originalRow(BuildContext context) {
    final colors = context.palette;
    final c = store.book.cat(tx.categoryId);
    final line2 = [
      if (showDate) isoDay(tx.date),
      clock(tx.date),
      store.book.parent(tx).name,
      if (!showDate && tx.note.isNotEmpty) tx.note,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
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
                  style: colors.strong,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                gap(3),
                Text(
                  line2,
                  style: colors.small,
                  maxLines: showDate || tx.note.isNotEmpty ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (showDate && tx.note.isNotEmpty)
                  Text(
                    tx.note,
                    style: colors.small,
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
              colors.figure(15, tx.income ? colors.income : colors.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// 按流水编号展示最新内容。删除完成前锁定当前页，避免异步返回关闭其他路由。
class DetailPage extends StatefulWidget {
  const DetailPage({super.key, required this.store, required this.id});
  final LedgerStore store;
  final String id;

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  bool deleting = false;
  LedgerStore get store => widget.store;

  Future<void> _remove(Tx tx) async {
    if (deleting) return;
    setState(() => deleting = true);
    try {
      final deleted = await _delete(context, store, tx);
      if (deleted && mounted && ModalRoute.isCurrentOf(context) == true) {
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !deleting,
    child: AbsorbPointer(absorbing: deleting, child: _detail(context)),
  );

  Widget _detail(BuildContext context) => PageFrame(
    child: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final tx = store.book.rows.where((r) => r.id == widget.id).firstOrNull;
        if (tx == null) {
          return Column(
            children: [const RoundBack(), gap(28), const Text('这笔账单已删除')],
          );
        }
        final colors = context.palette;
        final c = store.book.cat(tx.categoryId);
        void remove() => _remove(tx);
        void edit() {
          if (!deleting) openEntry(context, store, edit: tx);
        }

        void repeat() {
          if (!deleting) openEntry(context, store, repeat: tx);
        }

        if (colors.isStudio) {
          return StudioBillDetail(
            book: store.book,
            tx: tx,
            onEdit: edit,
            onRepeat: repeat,
            onDelete: remove,
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const RoundBack(),
                Text('账单详情', style: colors.strong.copyWith(fontSize: 16)),
                Pill('再记一笔', fg: colors.ink, onTap: repeat),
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
                    style: colors.strong,
                    textAlign: TextAlign.center,
                  ),
                  gap(5),
                  fit(
                    money(tx.cents, signed: tx.income),
                    colors.figure(32, tx.income ? colors.income : colors.ink),
                  ),
                  gap(18),
                  FittedBox(
                    child: Pill(
                      '每一笔记录，都是对生活的关照 🌿',
                      bg: tx.income ? colors.mint : colors.peach,
                      fg: tx.income ? colors.income : colors.expense,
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
                    if (label != '记录时间')
                      Divider(height: 28, color: colors.divider),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: colors.small),
                        gap(14),
                        Expanded(
                          child: Text(
                            val,
                            style: colors.strong.copyWith(fontSize: 13),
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
                    fg: colors.expense,
                    onTap: remove,
                  ),
                ),
                Expanded(
                  child: Pill(
                    '编辑这笔',
                    active: true,
                    height: 46,
                    size: 14,
                    onTap: edit,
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
