import 'package:flutter/material.dart';

import 'dates.dart';
import 'filter.dart';
import 'ledger.dart';
import 'ui.dart';

part 'metrics.dart';

class AnalyticsPage extends StatefulWidget {
  const AnalyticsPage({
    super.key,
    required this.book,
    required this.onBills,
    this.initialLens = 0,
    this.initialPeriod = 2,
  });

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
  _Report? _report;
  bool _secondary = false;
  Set<String>? _expanded;
  String? _parent;

  void _open(
    _Report data, {
    bool? income,
    _Nature? nature,
    Category? category,
    DateSpan? range,
  }) {
    widget.onBills(
      BillsQuery(
        income: category?.income ?? income,
        range: range ?? data.range,
        parents: nature != null
            ? {
                for (final group in data.book.groups(false))
                  if (_Nature.of(group.id) == nature) group.id,
              }
            : category == null
            ? null
            : {category.parentId ?? category.id},
        childId: category != null && !category.primary ? category.id : null,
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
    if (index == 4) {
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
    final range = _rangeFor(widget.book, _period, daysAgo(0), _custom);
    if (_report?.book != widget.book ||
        _report?.range.start != range.start ||
        _report?.range.end != range.end) {
      _report = _Report(widget.book, range);
    }
    final data = _report!;
    final empty = switch (_lens) {
      1 => data.rows.isEmpty ? '收支记录' : null,
      2 => data.income == 0 ? '收入' : null,
      _ => data.expense == 0 ? '支出' : null,
    };
    return ListView(
      key: ValueKey(widget.book.id),
      padding: screenPadding,
      children: [
        Heading('统计分析', subtitle: '${range.label} · ${data.rows.length} 笔'),
        gap(16),
        _tabs(
          const ['支出结构', '收支结余', '收入来源', '消费洞察'],
          _lens,
          (index) => setState(() => _lens = index),
        ),
        gap(10),
        _tabs(const ['本月', '季度', '本年', '历年', '自定义'], _period, _choosePeriod),
        gap(16),
        if (empty != null)
          Panel(
            hero: true,
            radius: 26,
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 12),
            child: Column(
              children: [
                const BadgeIcon(Icons.bar_chart_rounded, size: 46),
                gap(12),
                Text('这段时间还没有$empty', style: strong),
                gap(6),
                const Text(
                  '换个时间范围，或记一笔再来看看。',
                  style: small,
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
        ],
      ],
    );
  }

  List<Widget> _habits(_Report data) {
    final peak = data.peak;
    return [
      Panel(
        child: Column(
          children: [
            Row(
              spacing: 8,
              children: [
                const Expanded(child: Text('高频消费排行', style: strong)),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Pill(
                      '按笔数 · 前 ${data.frequent.length} 名',
                      bg: peach,
                      fg: orange,
                      height: 26,
                    ),
                  ),
                ),
              ],
            ),
            gap(4),
            ...ListTile.divideTiles(
              color: line,
              tiles: [
                for (final item in data.frequent)
                  _detail(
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
            _section('单月支出峰值', _Scale.month.title(peak.range.start)),
            fit(money(peak.expense), figure(25)),
            Row(
              spacing: 6,
              children: [
                Expanded(
                  child: Text(
                    '占本期支出的 ${_share(peak.expense, data.expense)}',
                    style: small,
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: blue, size: 18),
              ],
            ),
          ],
        ),
      ),
      gap(18),
      _section('大额支出', '按单笔金额排序'),
      gap(10),
      _list([
        for (final tx in data.largest)
          _detail(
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
      const Text('点一笔支出，查看当天的同类明细。', style: small),
    ];
  }

  List<Widget> _income(_Report data) {
    final first = data.sources.first;
    final count = data.sources.fold<int>(0, (sum, g) => sum + g.count);
    return [
      Panel(
        radius: 26,
        padding: EdgeInsets.zero,
        onTap: () => _open(data, income: true),
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [white, white, mint],
            ),
          ),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('期间总收入', style: small)),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Pill(
                        '$count 笔收入',
                        bg: mint,
                        fg: green,
                        height: 26,
                      ),
                    ),
                  ),
                ],
              ),
              fit(money(data.income, signed: true), figure(30, green)),
              Text(
                data.sources.length == 1
                    ? '收入全部来自「${first.category.name}」。'
                    : '主要来源是「${first.category.name}」，占本期收入的 ${_share(first.cents, data.income)}。',
                style: small,
              ),
            ],
          ),
        ),
      ),
      gap(18),
      _section('收入构成', '${data.sources.length} 个来源'),
      gap(10),
      _list([
        for (final source in data.sources)
          _categoryRow(
            data,
            source,
            onTap: () => _open(data, category: source.category),
          ),
      ]),
      gap(18),
      _section('年度收入记录', '所选范围内'),
      gap(10),
      _list([
        for (final year in data.incomeHistory)
          _detail(
            '${year.range.start.year}年',
            '${year.incomeCount} 笔收入',
            money(year.income, signed: true),
            () => _open(data, range: year.range, income: true),
            color: green,
          ),
      ]),
    ];
  }

  List<Widget> _cashFlow(_Report data) {
    final fixed = data.byNature[_Nature.fixed]!;
    final deficit = data.net < 0;
    final note = data.income == 0
        ? '这段时间没有收入，暂时无法计算储蓄率。'
        : deficit
        ? '这段时间支出比收入多 ${money(-data.net)}。'
        : data.net == 0
        ? '这段时间收支相抵。'
        : '这段时间每收入 100 元，能存下 ${money((data.net / data.income * 10000).round())}。';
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
                        Text(deficit ? '收支缺口' : '净结余（收入减支出）', style: small),
                        gap(5),
                        fit(
                          money(data.net, signed: data.net > 0),
                          figure(28, deficit ? orange : green),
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
                        bg: pale,
                        fg: ink,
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
                    '期间总支出',
                    money(data.expense),
                    onTap: () => _open(data, income: false),
                  ),
                ),
                Expanded(
                  child: _stat(
                    '期间总收入',
                    money(data.income, signed: data.income > 0),
                    color: green,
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
              '日均支出',
              money(data.daily),
              onTap: () => _open(data, income: false),
            ),
          ),
          Expanded(
            child: _stat(
              '餐饮占比',
              _share(data.meals, data.expense),
              onTap: data.meals == 0
                  ? null
                  : () => _open(data, category: data.book.cat('group0')),
            ),
          ),
          Expanded(
            child: _stat(
              '刚性占比',
              _share(fixed, data.expense),
              onTap: fixed == 0
                  ? null
                  : () => _open(data, income: false, nature: _Nature.fixed),
            ),
          ),
        ],
      ),
      gap(14),
      Panel(
        color: mist,
        radius: 16,
        padding: const EdgeInsets.all(13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            const Icon(Icons.lightbulb_outline_rounded, color: blue, size: 18),
            Expanded(
              child: Text(
                '$note\n日均支出按 ${data.range.days} 天计算，餐饮占比按一日三餐估算。',
                style: small.copyWith(color: ink),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _categories(_Report data) {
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
                    ? Text('共 ${children.length} 个子类', style: small)
                    : Pill(
                        all ? '全部收起' : '全部展开',
                        fg: blue,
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
        _list([
          for (final g in children)
            _categoryRow(
              data,
              g,
              onTap: () => _open(data, category: g.category),
            ),
        ]),
      ] else
        _list([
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
    _Report data,
    _Group g, {
    required VoidCallback onTap,
    bool? expanded,
  }) {
    final category = g.category;
    final nature = _Nature.of(category.parentId ?? category.id);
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
                          Text(category.name, style: strong),
                          Text('$tag · ${g.count} 笔', style: small),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 4,
                      child: fit(
                        money(g.cents, signed: category.income),
                        figure(15, category.income ? green : ink),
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
                      color: muted,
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
                        backgroundColor: pale,
                        color: category.income ? green : nature.color,
                      ),
                    ),
                    SizedBox(
                      width: 48,
                      child: fit(
                        _share(g.cents, total),
                        mono(ink),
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
              Expanded(child: fit('占比前三二级分类', small)),
              Flexible(
                child: _link('看大类明细', () => _open(data, category: category)),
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
                  color: pale,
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
                              style: small.copyWith(color: ink),
                            ),
                          ),
                          Flexible(child: fit(money(item.cents), mono())),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: blue,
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

  Widget _structure(_Report data) {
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
                      const Text('期间总支出', style: small),
                      gap(4),
                      fit(money(data.expense), figure(28)),
                    ],
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: _stat('日均支出', money(data.daily), onTap: expenses),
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
                          color: part.key.color,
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
                    part.key.label,
                    _share(part.value, data.expense),
                    dot: part.key.color,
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

class _CashChart extends StatefulWidget {
  const _CashChart({super.key, required this.data, required this.open});
  final _Report data;
  final void Function(DateSpan, bool?) open;

  @override
  State<_CashChart> createState() => _CashChartState();
}

class _CashChartState extends State<_CashChart> {
  late final bars = widget.data.bars;
  late final scale = widget.data.scale;
  late final peak = bars.map((b) => b.largest).reduce((a, b) => a > b ? a : b);
  late _Flow selected = bars.last;
  bool table = false;

  @override
  Widget build(BuildContext context) {
    return Panel(
      radius: 16,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: fit('${scale.label}收支对比', strong)),
              IconButton(
                tooltip: table ? '查看柱状图' : '查看收支表',
                onPressed: () => setState(() => table = !table),
                icon: Icon(
                  table ? Icons.bar_chart_rounded : Icons.table_rows_outlined,
                  color: blue,
                  size: 18,
                ),
              ),
            ],
          ),
          if (table) ...[
            _tableRow('时间', '支出', '收入'),
            for (final bar in bars.reversed)
              InkWell(
                onTap: () => widget.open(bar.range, null),
                child: _tableRow(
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
                  child: fit(scale.title(selected.range.start), mono(ink)),
                ),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _link(
                      '查看明细',
                      () => widget.open(selected.range, null),
                    ),
                  ),
                ),
              ],
            ),
            gap(4),
            LayoutBuilder(
              builder: (context, constraints) {
                final minWidth = scale == _Scale.year ? 48.0 : 35.0;
                final width = (constraints.maxWidth / bars.length).clamp(
                  minWidth,
                  constraints.maxWidth,
                );
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: Row(
                    children: [for (final bar in bars) _pair(bar, width)],
                  ),
                );
              },
            ),
            const Divider(height: 18, color: line),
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
                                _dot(income ? green : blue),
                                Text(
                                  '${scale.label}${income ? '收入' : '支出'}',
                                  style: small,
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
                            figure(13),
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

  Widget _tableRow(String period, String expense, String income) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      spacing: 6,
      children: [
        Expanded(child: fit(period, small)),
        Expanded(
          child: fit(expense, mono(ink), alignment: Alignment.centerRight),
        ),
        Expanded(
          child: fit(income, mono(ink), alignment: Alignment.centerRight),
        ),
      ],
    ),
  );

  Widget _pair(_Flow bar, double width) {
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
                  color: isSelected ? mist : null,
                  border: const Border(bottom: BorderSide(color: line)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 3,
                  children: [
                    _column(bar.expense, blue),
                    _column(bar.income, green),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: fit(
                  scale.tick(bar.range.start),
                  mono(isSelected ? blue : muted, 11),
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

Widget _tabs(List<String> labels, int selected, ValueChanged<int> choose) =>
    Row(
      spacing: 6,
      children: [
        for (final (i, label) in labels.indexed)
          Expanded(
            flex: label == '自定义' ? 4 : 3,
            child: Semantics(
              button: true,
              selected: i == selected,
              child: Material(
                color: i == selected ? ink : white,
                clipBehavior: Clip.antiAlias,
                animationDuration: const Duration(milliseconds: 100),
                shape: StadiumBorder(
                  side: BorderSide(color: i == selected ? ink : line),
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
                                style: small.copyWith(
                                  color: i == selected ? white : muted,
                                  fontWeight: i == selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                              if (label == '自定义')
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 14,
                                  color: i == selected ? white : muted,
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

Widget _section(String title, String hint) => Row(
  spacing: 8,
  children: [
    Expanded(child: Text(title, style: strong)),
    Flexible(
      child: Text(hint, style: small, textAlign: TextAlign.right),
    ),
  ],
);

Widget _detail(
  String title,
  String subtitle,
  String value,
  VoidCallback onTap, {
  Color color = ink,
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
              Text(title, style: strong),
              Text(subtitle, style: small),
            ],
          ),
        ),
        Expanded(
          flex: 4,
          child: fit(
            value,
            figure(15, color),
            alignment: Alignment.centerRight,
          ),
        ),
        const Icon(Icons.chevron_right_rounded, size: 17, color: muted),
      ],
    ),
  ),
);

Widget _list(List<Widget> rows) => Panel(
  padding: const EdgeInsets.symmetric(horizontal: 15),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: ListTile.divideTiles(tiles: rows, color: line).toList(),
  ),
);

Widget _link(String label, VoidCallback onTap) => InkWell(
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
            style: small.copyWith(color: blue, fontWeight: FontWeight.w600),
          ),
          const Icon(Icons.chevron_right_rounded, size: 16, color: blue),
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
  String label,
  String value, {
  Color? dot,
  Color color = ink,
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
            Text(label, style: small),
          ],
        ),
      ),
      fit(value, figure(15, color), alignment: Alignment.center),
    ],
  ),
);
