import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/filter.dart';
import '../../domain/ledger.dart';
import '../../domain/report.dart';
import '../shared/dates.dart';
import '../shared/studio.dart';
import '../shared/ui.dart';
import 'analytics_charts.dart';

/// 默认打开本月至今的支出结构；来自概览的明确期间和视角优先。
class AnalyticsPage extends StatefulWidget {
  const AnalyticsPage({
    super.key,
    required this.book,
    required this.onBills,
    this.initialLens = 0,
    this.initialPeriod = 0,
    this.onBack,
  });

  final VoidCallback? onBack;
  final Book book;
  final ValueChanged<BillsQuery> onBills;
  final int initialLens, initialPeriod;

  @override
  State<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends State<AnalyticsPage> {
  late int _lens = widget.initialLens;
  late int _period = widget.initialPeriod;
  DateSpan? _custom;
  AnalyticsReport? _report;
  bool _secondary = false;
  bool _excludeBig = false;
  Set<String>? _expanded;
  String? _parent;

  void _open(
    AnalyticsReport data, {
    bool? income,
    SpendingNature? nature,
    Category? category,
    DateSpan? range,
    int? minExpenseCents,
    int? maxExpenseCents,
    Set<int>? weekdays,
  }) {
    final effectiveIncome = category?.income ?? income;
    final effectiveMax = effectiveIncome == true
        ? null
        : maxExpenseCents == null
        ? (_excludeBig ? largeExpenseThresholdCents : null)
        : (_excludeBig
              ? math.min(maxExpenseCents, largeExpenseThresholdCents)
              : maxExpenseCents);
    widget.onBills(
      BillsQuery(
        income: effectiveIncome,
        range: range ?? data.range,
        parents: nature != null
            ? {
                for (final group in data.book.groups(false))
                  if (SpendingNature.of(group.id) == nature) group.id,
              }
            : category == null
            ? null
            : {category.parentId ?? category.id},
        childId: category != null && !category.primary ? category.id : null,
        minExpenseCents: effectiveIncome == true ? null : minExpenseCents,
        maxExpenseCents: effectiveMax,
        weekdays: weekdays,
        label: nature?.label ?? category?.name,
      ),
    );
  }

  void _resetPeriod(int index) {
    _period = index;
    _expanded = null;
    _parent = null;
    _report = null;
  }

  @override
  void didUpdateWidget(AnalyticsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final switched = oldWidget.book.id != widget.book.id;
    if (switched) _excludeBig = false;
    if (switched || oldWidget.initialLens != widget.initialLens) {
      _lens = widget.initialLens;
    }
    if (switched || oldWidget.initialPeriod != widget.initialPeriod) {
      _custom = null;
      _secondary = false;
      _resetPeriod(widget.initialPeriod);
    }
  }

  Future<void> _choosePeriod(int index) async {
    if (index == ReportPeriod.custom.index) {
      final id = widget.book.id;
      final range = await chooseSpan(context, initial: _custom, months: true);
      if (!mounted || range == null || id != widget.book.id) return;
      _custom = range;
    } else if (index == _period) {
      return;
    }
    setState(() => _resetPeriod(index));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final period = _period >= 0 && _period < ReportPeriod.values.length
        ? ReportPeriod.values[_period]
        : ReportPeriod.year;
    final range = period.rangeFor(widget.book, daysAgo(0), custom: _custom);
    final maxExpense = _excludeBig ? largeExpenseThresholdCents : null;
    // 四个视角复用统计结果。即使账本编号不变，快照更新、跨日或切换大额过滤都要重算。
    if (_report?.book != widget.book ||
        _report?.range.start != range.start ||
        _report?.range.end != range.end ||
        _report?.maxExpenseCents != maxExpense) {
      _report = AnalyticsReport(
        widget.book,
        range,
        maxExpenseCents: maxExpense,
      );
    }
    final data = _report!;
    final showExcludeToggle = data.hasLargeExpense || _excludeBig;
    final empty = switch (_lens) {
      1 => data.rows.isEmpty ? '收支记录' : null,
      2 => data.income == 0 ? '收入' : null,
      _ => data.expense == 0 ? '支出' : null,
    };
    final excludedAllExpenses =
        _excludeBig &&
        _lens != 2 &&
        empty != null &&
        data.allRows.any((r) => !r.income);
    return ListView(
      key: ValueKey(widget.book.id),
      padding: screenPadding,
      children: [
        if (colors.isStudio) ...[
          StudioHeader('详细统计', onBack: widget.onBack),
          Text(
            context.amountsHidden
                ? '${range.label} · ${data.allRows.length} 笔'
                : '${range.label} · ${data.rows.length} 笔',
            style: colors.small,
          ),
        ] else
          Heading('统计分析', subtitle: '${range.label} · ${data.rows.length} 笔'),
        gap(16),
        _tabs(
          colors,
          const ['支出结构', '收支结余', '收入来源', '消费洞察'],
          _lens,
          (index) => setState(() => _lens = index),
        ),
        gap(10),
        _tabs(
          colors,
          const ['本月', '季度', '本年', '历年', '自定义'],
          _period,
          _choosePeriod,
        ),
        if (showExcludeToggle && !context.amountsHidden) ...[
          gap(10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Pill(
                '排除≥¥1,000',
                active: _excludeBig,
                accent: true,
                height: 30,
                onTap: () => setState(() {
                  _excludeBig = !_excludeBig;
                  _expanded = null;
                  _parent = null;
                }),
              ),
              if (_excludeBig)
                Text(
                  '已排除 ${data.excludedExpenseCount} 笔大额支出',
                  style: colors.small,
                ),
            ],
          ),
        ],
        gap(16),
        if (context.amountsHidden)
          Center(
            child: TextButton(
              onPressed: context.toggleAmounts,
              child: const Text('显示金额和图表'),
            ),
          )
        else if (empty != null)
          Panel(
            hero: true,
            radius: 26,
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 12),
            child: Column(
              children: [
                const BadgeIcon(Icons.bar_chart_rounded, size: 46),
                gap(12),
                Text(
                  excludedAllExpenses
                      ? '排除单笔 ≥ ¥1,000 后暂无$empty'
                      : '这段时间还没有$empty',
                  style: colors.strong,
                  textAlign: TextAlign.center,
                ),
                gap(6),
                if (excludedAllExpenses)
                  TextButton(
                    onPressed: () => setState(() {
                      _excludeBig = false;
                      _expanded = null;
                      _parent = null;
                    }),
                    child: const Text('恢复全部支出'),
                  )
                else
                  Text(
                    '换个时间范围，或记一笔再来看看。',
                    style: colors.small,
                    textAlign: TextAlign.center,
                  ),
              ],
            ),
          )
        else if (_lens == 1)
          ..._cashFlow(data)
        else if (_lens == 2)
          ..._income(data)
        else if (_lens == 3)
          ..._habits(data)
        else ...[
          _structure(data),
          ..._categories(data),
          if (data.budgetPace != null && (_period == 0 || _period == 4)) ...[
            gap(16),
            BudgetPaceCard(
              pace: data.budgetPace!,
              monthLabel: '${data.range.start.month}月',
              excludeBig: _excludeBig,
            ),
          ],
        ],
      ],
    );
  }

  List<Widget> _habits(AnalyticsReport data) {
    final colors = context.palette;
    final peak = data.peak;
    return [
      Panel(
        child: Column(
          children: [
            Row(
              spacing: 8,
              children: [
                Expanded(child: Text('高频消费排行', style: colors.strong)),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Pill(
                      '按笔数 · 前 ${data.frequent.length} 名',
                      bg: colors.peach,
                      fg: colors.expense,
                      height: 26,
                    ),
                  ),
                ),
              ],
            ),
            gap(4),
            ...ListTile.divideTiles(
              color: colors.divider,
              tiles: [
                for (final item in data.frequent)
                  _detail(
                    colors,
                    '${data.book.cat(item.category.parentId!).name} · ${item.category.name}',
                    '${item.count} 笔 · 笔均 ${money(item.average)}',
                    money(item.cents),
                    () => _open(data, category: item.category),
                  ),
              ],
            ),
          ],
        ),
      ),
      gap(16),
      Panel(
        hero: true,
        radius: 22,
        onTap: () => _open(data, range: peak.range, income: false),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            _section(
              colors,
              '单月支出峰值',
              ReportScale.month.title(peak.range.start),
            ),
            fit(money(peak.expense), colors.figure(25)),
            Row(
              spacing: 6,
              children: [
                Expanded(
                  child: Text(
                    '占本期支出的 ${_share(peak.expense, data.expense)}',
                    style: colors.small,
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: colors.accent,
                  size: 18,
                ),
              ],
            ),
          ],
        ),
      ),
      gap(18),
      _section(colors, '大额支出', '按单笔金额排序'),
      gap(10),
      _list(colors, [
        for (final tx in data.largest)
          _detail(
            colors,
            data.book.cat(tx.categoryId).name,
            '${isoDay(tx.date)}  ${clock(tx.date)}',
            money(tx.cents),
            () => _open(
              data,
              category: data.book.cat(tx.categoryId),
              range: DateSpan(tx.date, tx.date),
            ),
          ),
      ]),
      gap(8),
      Text('点一笔支出，查看当天的同类明细。', style: colors.small),
      gap(16),
      DailyHeatmapCard(
        report: data,
        onOpenDay: (d) => _open(data, income: false, range: DateSpan(d, d)),
      ),
      gap(16),
      WeekdayChartCard(
        report: data,
        onOpenWeekday: (w) => _open(data, income: false, weekdays: {w}),
      ),
      gap(16),
      AmountBucketsCard(
        report: data,
        onOpenBucket: (b) => _open(
          data,
          income: false,
          minExpenseCents: b.minCents == 0 ? null : b.minCents,
          maxExpenseCents: b.maxCents,
        ),
      ),
      if (data.pareto.isNotEmpty) ...[
        gap(16),
        ParetoCard(
          report: data,
          onOpenCategory: (c) => _open(data, category: c),
        ),
      ],
    ];
  }

  List<Widget> _income(AnalyticsReport data) {
    final colors = context.palette;
    final first = data.sources.first;
    return [
      Panel(
        radius: 26,
        padding: EdgeInsets.zero,
        onTap: () => _open(data, income: true),
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [colors.surface, colors.surface, colors.mint],
            ),
          ),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Row(
                children: [
                  Expanded(child: Text('期间总收入', style: colors.small)),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Pill(
                        '${data.incomeCount} 笔收入',
                        bg: colors.mint,
                        fg: colors.income,
                        height: 26,
                      ),
                    ),
                  ),
                ],
              ),
              fit(
                money(data.income, signed: true),
                colors.figure(30, colors.income),
              ),
              Text(
                data.sources.length == 1
                    ? '收入全部来自「${first.category.name}」。'
                    : '主要来源是「${first.category.name}」，占本期收入的 ${_share(first.cents, data.income)}。',
                style: colors.small,
              ),
            ],
          ),
        ),
      ),
      gap(18),
      _section(colors, '收入构成', '${data.sources.length} 个来源'),
      gap(10),
      _list(colors, [
        for (final source in data.sources)
          _categoryRow(
            data,
            source,
            onTap: () => _open(data, category: source.category),
          ),
      ]),
      gap(18),
      _section(colors, '年度收入记录', '所选范围内'),
      gap(10),
      _list(colors, [
        for (final year in data.incomeHistory)
          _detail(
            colors,
            '${year.range.start.year}年',
            '${year.incomeCount} 笔收入',
            money(year.income, signed: true),
            () => _open(data, range: year.range, income: true),
            color: colors.income,
          ),
      ]),
    ];
  }

  List<Widget> _cashFlow(AnalyticsReport data) {
    final colors = context.palette;
    final fixed = data.byNature[SpendingNature.fixed]!;
    final deficit = data.net < 0;
    final saved = data.savingsPerHundred;
    final note = saved == null
        ? '这段时间没有收入，暂时无法计算储蓄率。'
        : deficit
        ? '这段时间支出比收入多 ${money(-data.net)}。'
        : data.net == 0
        ? '这段时间收支相抵。'
        : '这段时间每收入 100 元，能存下 ${money(saved)}。';
    return [
      Panel(
        hero: true,
        radius: 26,
        child: Column(
          spacing: 14,
          children: [
            InkWell(
              onTap: () => _open(data),
              child: Row(
                spacing: 6,
                children: [
                  Expanded(
                    flex: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          deficit ? '收支缺口' : '净结余（收入减支出）',
                          style: colors.small,
                        ),
                        gap(5),
                        fit(
                          money(data.net, signed: data.net > 0),
                          colors.figure(
                            28,
                            deficit ? colors.expense : colors.income,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    flex: 4,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Pill(
                        '储蓄率 ${_share(data.net, data.income)}',
                        bg: colors.pale,
                        fg: colors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: _stat(
                    colors,
                    '期间总支出',
                    money(data.expense),
                    onTap: () => _open(data, income: false),
                  ),
                ),
                Expanded(
                  child: _stat(
                    colors,
                    '期间总收入',
                    money(data.income, signed: data.income > 0),
                    color: colors.income,
                    onTap: () => _open(data, income: true),
                  ),
                ),
              ],
            ),
            _CashChart(
              key: ObjectKey(data),
              data: data,
              open: (range, income) =>
                  _open(data, range: range, income: income),
            ),
          ],
        ),
      ),
      gap(14),
      Row(
        spacing: 7,
        children: [
          Expanded(
            child: _stat(
              colors,
              '日均支出',
              money(data.daily),
              onTap: () => _open(data, income: false),
            ),
          ),
          Expanded(
            child: _stat(
              colors,
              '餐饮占比',
              _share(data.meals, data.expense),
              onTap: data.meals == 0
                  ? null
                  : () => _open(data, category: data.book.cat('group0')),
            ),
          ),
          Expanded(
            child: _stat(
              colors,
              '刚性占比',
              _share(fixed, data.expense),
              onTap: fixed == 0
                  ? null
                  : () => _open(
                      data,
                      income: false,
                      nature: SpendingNature.fixed,
                    ),
            ),
          ),
        ],
      ),
      gap(14),
      Panel(
        color: colors.mist,
        radius: 16,
        padding: const EdgeInsets.all(13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Icon(
              Icons.lightbulb_outline_rounded,
              color: colors.accent,
              size: 18,
            ),
            Expanded(
              child: Text(
                '$note\n日均支出按 ${data.range.days} 天计算，餐饮占比按一日三餐估算。',
                style: colors.small.copyWith(color: colors.ink),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _categories(AnalyticsReport data) {
    final colors = context.palette;
    final ids = data.parents.map((g) => g.category.id).toSet();
    final expanded = _expanded ?? {ids.first};
    final all = expanded.containsAll(ids);
    final parent = ids.contains(_parent) ? _parent : null;
    final children = data.children
        .where((g) => parent == null || g.category.parentId == parent)
        .toList();
    return [
      gap(16),
      Row(
        spacing: 6,
        children: [
          Expanded(
            flex: 7,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Segments(
                  const ['一级分类统计', '二级分类统计'],
                  _secondary ? 1 : 0,
                  (value) => setState(() => _secondary = value == 1),
                  horizontal: 10,
                ),
              ),
            ),
          ),
          Flexible(
            flex: 3,
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _secondary
                    ? Text('共 ${children.length} 个子类', style: colors.small)
                    : Pill(
                        all ? '全部收起' : '全部展开',
                        fg: colors.accent,
                        onTap: () =>
                            setState(() => _expanded = all ? <String>{} : ids),
                      ),
              ),
            ),
          ),
        ],
      ),
      gap(10),
      if (_secondary) ...[
        Strip([
          Pill(
            '全部二级',
            accent: true,
            active: parent == null,
            onTap: () => setState(() => _parent = null),
          ),
          for (final g in data.parents)
            Pill(
              g.category.name,
              accent: true,
              active: parent == g.category.id,
              onTap: () => setState(() => _parent = g.category.id),
            ),
        ]),
        gap(10),
        SecondaryBarChart(
          items: children,
          totalExpense: data.expense,
          parentName: parent == null ? null : data.book.cat(parent).name,
          barColor: parent == null
              ? colors.chart[0]
              : SpendingNature.of(parent).color(colors),
          onOpenCategory: (c) => _open(data, category: c),
        ),
        if (parent != null) ...[
          gap(4),
          Align(
            alignment: Alignment.centerRight,
            child: _link(
              colors,
              '看大类全部明细',
              () => _open(data, category: data.book.cat(parent)),
            ),
          ),
        ],
        gap(10),
        _list(colors, [
          for (final g in children)
            _categoryRow(
              data,
              g,
              onTap: () => _open(data, category: g.category),
            ),
        ]),
      ] else
        _list(colors, [
          for (final g in data.parents)
            _categoryRow(
              data,
              g,
              expanded: expanded.contains(g.category.id),
              onTap: () {
                final id = g.category.id;
                setState(() {
                  if (!expanded.remove(id)) expanded.add(id);
                  _expanded = expanded;
                });
              },
            ),
        ]),
    ];
  }

  Widget _categoryRow(
    AnalyticsReport data,
    ReportGroup g, {
    required VoidCallback onTap,
    bool? expanded,
  }) {
    final colors = context.palette;
    final category = g.category;
    final nature = SpendingNature.of(category.parentId ?? category.id);
    final tag = category.primary
        ? nature.label
        : data.book.cat(category.parentId!).name;
    final total = category.income ? data.income : data.expense;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              spacing: 9,
              children: [
                Row(
                  spacing: 5,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(category.name, style: colors.strong),
                          Text('$tag · ${g.count} 笔', style: colors.small),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 4,
                      child: fit(
                        money(g.cents, signed: category.income),
                        colors.figure(
                          15,
                          category.income ? colors.income : colors.ink,
                        ),
                        alignment: Alignment.centerRight,
                      ),
                    ),
                    Icon(
                      switch (expanded) {
                        true => Icons.keyboard_arrow_up_rounded,
                        false => Icons.keyboard_arrow_down_rounded,
                        null => Icons.chevron_right_rounded,
                      },
                      size: 18,
                      color: colors.muted,
                    ),
                  ],
                ),
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: LinearProgressIndicator(
                        value: g.cents / total,
                        minHeight: 9,
                        borderRadius: BorderRadius.circular(6),
                        backgroundColor: colors.pale,
                        color: category.income
                            ? colors._incomeMark
                            : nature.color(colors),
                      ),
                    ),
                    SizedBox(
                      width: 48,
                      child: fit(
                        _share(g.cents, total),
                        colors.mono(colors.ink),
                        alignment: Alignment.centerRight,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (expanded == true) ...[
          Row(
            spacing: 6,
            children: [
              Expanded(child: fit('占比前三二级分类', colors.small)),
              Flexible(
                child: _link(
                  colors,
                  '看二级分析',
                  () => setState(() {
                    _secondary = true;
                    _parent = category.id;
                  }),
                ),
              ),
            ],
          ),
          gap(4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final item
                  in data.children
                      .where((s) => s.category.parentId == category.id)
                      .take(3))
                Material(
                  color: colors.pale,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _open(data, category: item.category),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 5,
                        children: [
                          Flexible(
                            child: Text(
                              item.category.name,
                              style: colors.small.copyWith(color: colors.ink),
                            ),
                          ),
                          Flexible(
                            child: fit(money(item.cents), colors.mono()),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: colors.accent,
                            size: 14,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          gap(14),
        ],
      ],
    );
  }

  Widget _structure(AnalyticsReport data) {
    final colors = context.palette;
    void expenses() => _open(data, income: false);
    return Panel(
      hero: true,
      radius: 26,
      child: Column(
        spacing: 14,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(
                flex: 3,
                child: InkWell(
                  onTap: expenses,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('期间总支出', style: colors.small),
                      gap(4),
                      fit(money(data.expense), colors.figure(28)),
                    ],
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: _stat(
                  colors,
                  '日均支出',
                  money(data.daily),
                  onTap: expenses,
                ),
              ),
            ],
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 9,
              child: Row(
                spacing: 2,
                children: [
                  for (final part in data.byNature.entries)
                    if (part.value > 0)
                      Expanded(
                        flex: part.value,
                        child: ColoredBox(
                          color: part.key.color(colors),
                          child: const SizedBox.expand(),
                        ),
                      ),
                ],
              ),
            ),
          ),
          Row(
            spacing: 6,
            children: [
              for (final part in data.byNature.entries)
                Expanded(
                  child: _stat(
                    colors,
                    part.key.label,
                    _share(part.value, data.expense),
                    dot: part.key.color(colors),
                    onTap: part.value == 0
                        ? null
                        : () => _open(data, income: false, nature: part.key),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

extension on SpendingNature {
  String get label => switch (this) {
    SpendingNature.fixed => '刚性必要',
    SpendingNature.special => '阶段专项',
    SpendingNature.flexible => '弹性可调',
  };

  Color color(LedgerPalette colors) => switch (this) {
    SpendingNature.fixed => colors.chart[0],
    SpendingNature.special => colors.chart[1],
    SpendingNature.flexible => colors.chart[3],
  };
}

extension on ReportScale {
  String get label => switch (this) {
    ReportScale.day => '每日',
    ReportScale.month => '月度',
    ReportScale.year => '年度',
  };

  String tick(DateTime date) => switch (this) {
    ReportScale.day => '${date.day}日',
    ReportScale.month => '${date.month}月',
    ReportScale.year => '${date.year}年',
  };

  String title(DateTime date) => switch (this) {
    ReportScale.day => '${date.month}月${date.day}日',
    ReportScale.month => '${date.year}年${date.month}月',
    ReportScale.year => '${date.year}年',
  };
}

// 临近零或百分之百时用不等号，避免四舍五入掩盖小额收支。
String _share(int amount, int total) {
  if (total == 0) return '—';
  final percent = amount * 100 / total;
  if (percent > 0 && percent < .1) return '<0.1%';
  if (amount < total && percent > 99.9) return '>99.9%';
  if (percent < 0 && percent > -.1) return '>-0.1%';
  return '${percent.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}%';
}

extension on LedgerPalette {
  Color get _expenseMark => chart[0];
  Color get _incomeMark => chart[3];
}

class _CashChart extends StatefulWidget {
  const _CashChart({super.key, required this.data, required this.open});
  final AnalyticsReport data;
  final void Function(DateSpan, bool?) open;

  @override
  State<_CashChart> createState() => _CashChartState();
}

class _CashChartState extends State<_CashChart> {
  late final bars = widget.data.bars;
  late final scale = widget.data.scale;
  late final peak = bars.map((b) => b.largest).reduce((a, b) => a > b ? a : b);
  late ReportFlow selected = bars.last;
  bool table = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    return Panel(
      radius: 16,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: fit('${scale.label}收支对比', colors.strong)),
              IconButton(
                tooltip: table ? '查看柱状图' : '查看收支表',
                onPressed: () => setState(() => table = !table),
                icon: Icon(
                  table ? Icons.bar_chart_rounded : Icons.table_rows_outlined,
                  color: colors.accent,
                  size: 18,
                ),
              ),
            ],
          ),
          if (table) ...[
            _tableRow(colors, '时间', '支出', '收入'),
            for (final bar in bars.reversed)
              InkWell(
                onTap: () => widget.open(bar.range, null),
                child: _tableRow(
                  colors,
                  scale.title(bar.range.start),
                  money(bar.expense),
                  money(bar.income, signed: bar.income > 0),
                ),
              ),
          ] else ...[
            Row(
              spacing: 6,
              children: [
                Expanded(
                  child: fit(
                    scale.title(selected.range.start),
                    colors.mono(colors.ink),
                  ),
                ),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _link(
                      colors,
                      '查看明细',
                      () => widget.open(selected.range, null),
                    ),
                  ),
                ),
              ],
            ),
            gap(4),
            LayoutBuilder(
              builder: (ctx, constraints) {
                final chartColors = ctx.palette;
                final minWidth = scale == ReportScale.year ? 48.0 : 35.0;
                final width = (constraints.maxWidth / bars.length).clamp(
                  minWidth,
                  constraints.maxWidth,
                );
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: Row(
                    children: [
                      for (final bar in bars) _pair(chartColors, bar, width),
                    ],
                  ),
                );
              },
            ),
            Divider(height: 18, color: colors.divider),
            Row(
              spacing: 10,
              children: [
                for (final income in [false, true])
                  Expanded(
                    child: InkWell(
                      onTap: () => widget.open(selected.range, income),
                      child: Column(
                        spacing: 3,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 5,
                              children: [
                                _dot(
                                  income
                                      ? colors._incomeMark
                                      : colors._expenseMark,
                                ),
                                Text(
                                  '${scale.label}${income ? '收入' : '支出'}',
                                  style: colors.small,
                                ),
                              ],
                            ),
                          ),
                          fit(
                            income
                                ? money(
                                    selected.income,
                                    signed: selected.income > 0,
                                  )
                                : money(selected.expense),
                            colors.figure(13),
                            alignment: Alignment.center,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _tableRow(
    LedgerPalette colors,
    String period,
    String expense,
    String income,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      spacing: 6,
      children: [
        Expanded(child: fit(period, colors.small)),
        Expanded(
          child: fit(
            expense,
            colors.mono(colors.ink),
            alignment: Alignment.centerRight,
          ),
        ),
        Expanded(
          child: fit(
            income,
            colors.mono(colors.ink),
            alignment: Alignment.centerRight,
          ),
        ),
      ],
    ),
  );

  Widget _pair(LedgerPalette colors, ReportFlow bar, double width) {
    final isSelected = bar == selected;
    void select() {
      if (bar != selected) setState(() => selected = bar);
    }

    return Semantics(
      label:
          '${scale.title(bar.range.start)}，支出${money(bar.expense)}，收入${money(bar.income)}',
      selected: isSelected,
      button: true,
      onTap: select,
      excludeSemantics: true,
      child: InkWell(
        onTap: select,
        onHover: (hover) {
          if (hover) select();
        },
        onFocusChange: (focused) {
          if (focused) select();
        },
        child: SizedBox(
          width: width,
          child: Column(
            spacing: 4,
            children: [
              Container(
                height: 94,
                decoration: BoxDecoration(
                  color: isSelected ? colors.mist : null,
                  border: Border(bottom: BorderSide(color: colors.divider)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 3,
                  children: [
                    _column(bar.expense, colors._expenseMark),
                    _column(bar.income, colors._incomeMark),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: fit(
                  scale.tick(bar.range.start),
                  colors.mono(isSelected ? colors.accent : colors.muted, 11),
                  alignment: Alignment.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _column(int cents, Color color) => Container(
    width: 8,
    height: peak == 0 ? 0 : 86 * cents / peak,
    decoration: BoxDecoration(
      color: color,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
    ),
  );
}

Widget _tabs(
  LedgerPalette colors,
  List<String> labels,
  int selected,
  ValueChanged<int> choose,
) => Row(
  spacing: 6,
  children: [
    for (final (i, label) in labels.indexed)
      Expanded(
        flex: label == '自定义' ? 4 : 3,
        child: Semantics(
          button: true,
          selected: i == selected,
          child: Material(
            color: i == selected ? colors.action : colors.surface,
            clipBehavior: Clip.antiAlias,
            animationDuration: const Duration(milliseconds: 100),
            shape: StadiumBorder(
              side: BorderSide(
                color: i == selected ? colors.action : colors.line,
              ),
            ),
            child: InkWell(
              onTap: () => choose(i),
              child: SizedBox(
                height: 36,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label,
                            style: colors.small.copyWith(
                              color: i == selected
                                  ? colors.onAction
                                  : colors.muted,
                              fontWeight: i == selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                          if (label == '自定义')
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 14,
                              color: i == selected
                                  ? colors.onAction
                                  : colors.muted,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
  ],
);

Widget _section(LedgerPalette colors, String title, String hint) => Row(
  spacing: 8,
  children: [
    Expanded(child: Text(title, style: colors.strong)),
    Flexible(
      child: Text(hint, style: colors.small, textAlign: TextAlign.right),
    ),
  ],
);

Widget _detail(
  LedgerPalette colors,
  String title,
  String subtitle,
  String value,
  VoidCallback onTap, {
  Color? color,
}) => InkWell(
  onTap: onTap,
  child: Padding(
    padding: const EdgeInsets.symmetric(vertical: 13),
    child: Row(
      spacing: 6,
      children: [
        Expanded(
          flex: 6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Text(title, style: colors.strong),
              Text(subtitle, style: colors.small),
            ],
          ),
        ),
        Expanded(
          flex: 4,
          child: fit(
            value,
            colors.figure(15, color),
            alignment: Alignment.centerRight,
          ),
        ),
        Icon(Icons.chevron_right_rounded, size: 17, color: colors.muted),
      ],
    ),
  ),
);

Widget _list(LedgerPalette colors, List<Widget> rows) => Panel(
  padding: const EdgeInsets.symmetric(horizontal: 15),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: ListTile.divideTiles(tiles: rows, color: colors.divider).toList(),
  ),
);

Widget _link(LedgerPalette colors, String label, VoidCallback onTap) => InkWell(
  onTap: onTap,
  borderRadius: BorderRadius.circular(12),
  child: Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: colors.small.copyWith(
              color: colors.accent,
              fontWeight: FontWeight.w600,
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 16, color: colors.accent),
        ],
      ),
    ),
  ),
);

Widget _dot(Color color) => DecoratedBox(
  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  child: const SizedBox.square(dimension: 7),
);

Widget _stat(
  LedgerPalette colors,
  String label,
  String value, {
  Color? dot,
  Color? color,
  VoidCallback? onTap,
}) => Panel(
  radius: 16,
  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 9),
  onTap: onTap,
  child: Column(
    spacing: 3,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            if (dot != null) _dot(dot),
            Text(label, style: colors.small),
          ],
        ),
      ),
      fit(value, colors.figure(15, color), alignment: Alignment.center),
    ],
  ),
);
