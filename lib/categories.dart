import 'package:flutter/material.dart';

import 'ledger.dart';
import 'store.dart';
import 'ui.dart';

class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key, required this.store});
  final LedgerStore store;
  @override
  State<CategoriesPage> createState() => _CategoriesState();
}

class _CategoriesState extends State<CategoriesPage> {
  final search = TextEditingController();
  bool income = false;
  Book get book => widget.store.book;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> edit({Category? category, String? parentId}) async {
    final parent = category?.parentId ?? parentId;
    await sheet<void>(
      context,
      '${category == null ? '新增' : '编辑'}${parent == null ? '一级' : '二级'}分类',
      _Editor(
        store: widget.store,
        category: category,
        parent: parent,
        income: income,
      ),
    );
  }

  Future<void> move(Category source, Category target) async {
    final order = [...book.categories];
    final i = order.indexOf(source), j = order.indexOf(target);
    if (i < 0 || j < 0 || i == j || source.parentId != target.parentId) return;
    order.insert(j, order.removeAt(i));
    try {
      await widget.store.setCategories(order);
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    }
  }

  Widget draggable(Category c, Widget child) {
    if (search.text.trim().isNotEmpty) return child;
    return DragTarget<Category>(
      onWillAcceptWithDetails: (d) =>
          d.data.parentId == c.parentId && d.data != c,
      onAcceptWithDetails: (d) => move(d.data, c),
      builder: (context, candidates, _) => LongPressDraggable<Category>(
        data: c,
        feedback: Material(
          color: Colors.transparent,
          child: Pill(c.name, active: true, accent: true),
        ),
        childWhenDragging: Opacity(opacity: .35, child: child),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: candidates.isEmpty
                ? null
                : Border.all(color: blue, width: 2),
          ),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PageFrame(
    child: ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final groups = book.groups(income);
        final q = search.text.toLowerCase().trim();
        bool matches(Category c) => c.name.toLowerCase().contains(q);
        final visible = groups
            .where((p) => matches(p) || book.children(p.id).any(matches))
            .toList();
        final usage = <String, int>{};
        for (final r in book.rows) {
          if (r.income == income) {
            usage.update(book.parent(r).id, (n) => n + 1, ifAbsent: () => 1);
          }
        }
        Widget tool(String tip, IconData icon, VoidCallback action) =>
            IconButton(
              tooltip: tip,
              onPressed: action,
              style: IconButton.styleFrom(
                backgroundColor: pale,
                foregroundColor: muted,
                fixedSize: const Size.square(32),
                minimumSize: const Size.square(32),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: Icon(icon, size: 19),
            );
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Heading(
                    '分类管理',
                    subtitle:
                        '${groups.length} 个大类 · ${book.leaves.where((c) => c.income == income).length} 个子类',
                    onBack: () => Navigator.maybePop(context),
                    trailing: Segments(
                      const ['支出', '收入'],
                      income ? 1 : 0,
                      (i) => setState(() {
                        income = i == 1;
                        search.clear();
                      }),
                    ),
                  ),
                  gap(15),
                  Row(
                    children: [
                      Expanded(
                        child: SearchBox(
                          search,
                          '搜索一级或二级分类',
                          (_) => setState(() {}),
                        ),
                      ),
                      gap(8),
                      Pill(
                        '新增大类',
                        icon: Icons.add,
                        active: true,
                        height: 40,
                        onTap: () => edit(),
                      ),
                    ],
                  ),
                  gap(12),
                  Text(
                    q.isEmpty
                        ? '长按卡片或子类标签拖动排序，点击可编辑图标'
                        : '共找到 ${visible.length} 个大类，清空搜索可排序',
                    style: small,
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                key: ValueKey(income),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: visible.isEmpty ? 1 : visible.length,
                separatorBuilder: (_, _) => gap(12),
                itemBuilder: (ctx, i) {
                  if (visible.isEmpty) {
                    return const Panel(
                      child: Text('没有找到相关分类，可以换个关键词或新增分类', style: small),
                    );
                  }
                  final p = visible[i];
                  final all = book.children(p.id);
                  final count = usage[p.id] ?? 0;
                  return KeyedSubtree(
                    key: ValueKey(p.id),
                    child: draggable(
                      p,
                      Panel(
                        radius: 24,
                        padding: const EdgeInsets.all(13),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              spacing: 4,
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: () => edit(category: p),
                                    child: Row(
                                      children: [
                                        if (q.isEmpty)
                                          const Icon(
                                            Icons.drag_indicator_rounded,
                                            color: muted,
                                            size: 17,
                                          ),
                                        CatIcon(p.icon, size: 34),
                                        gap(7),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                p.name,
                                                style: strong.copyWith(
                                                  fontSize: 15,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              fit(
                                                '${all.length} 项 · ${count == 0 ? '未使用' : '已用 $count 笔'}',
                                                small,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (q.isEmpty && i > 0)
                                  tool(
                                    '上移大类',
                                    Icons.arrow_upward_rounded,
                                    () => move(p, groups[i - 1]),
                                  ),
                                if (q.isEmpty && i < groups.length - 1)
                                  tool(
                                    '下移大类',
                                    Icons.arrow_downward_rounded,
                                    () => move(p, groups[i + 1]),
                                  ),
                                tool(
                                  '新增子类',
                                  Icons.add,
                                  () => edit(parentId: p.id),
                                ),
                              ],
                            ),
                            if (all.isNotEmpty) ...[
                              gap(12),
                              Wrap(
                                spacing: 7,
                                runSpacing: 8,
                                children: [
                                  for (final c in all.where(
                                    (c) => matches(p) || matches(c),
                                  ))
                                    draggable(
                                      c,
                                      Material(
                                        color: pale,
                                        shape: const StadiumBorder(),
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                          onTap: () => edit(category: c),
                                          child: Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              6,
                                              5,
                                              10,
                                              5,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                CatIcon(c.icon, size: 23),
                                                gap(5),
                                                Flexible(
                                                  child: Text(
                                                    c.name,
                                                    style: small.copyWith(
                                                      color: ink,
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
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
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.store,
    required this.category,
    required this.parent,
    required this.income,
  });
  final LedgerStore store;
  final Category? category;
  final String? parent;
  final bool income;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final text = TextEditingController(text: widget.category?.name);
  late String? parent = widget.parent;
  late String icon =
      widget.category?.icon ??
      (parent != null
          ? widget.store.book.cat(parent!).icon
          : Catalog.icons.keys.first);
  String? error;
  bool saving = false;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> save({bool delete = false}) async {
    if (saving) return;
    final before = widget.category;
    final list = [...widget.store.book.categories];
    if (delete) {
      if (!await confirm(
            context,
            '确认删除「${before!.name}」？',
            before.primary ? '大类下未使用的子类也会删除。' : '删除后将无法恢复。',
          ) ||
          !mounted) {
        return;
      }
      list.removeWhere((c) => c == before || c.parentId == before.id);
    } else {
      if (text.text.trim().isEmpty) {
        setState(() => error = '请输入分类名称');
        return;
      }
      final c = Category(
        id: before?.id ?? uid(),
        name: text.text.trim(),
        income: widget.income,
        icon: icon,
        parentId: parent,
      );
      if (before == null) {
        list.add(c);
      } else {
        list[list.indexOf(before)] = c;
      }
    }
    setState(() => saving = true);
    try {
      await widget.store.setCategories(list);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = errorText(e);
          saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final icons = Catalog.icons.keys.toList();
    final b = widget.store.book;
    final c = widget.category;
    final usage = c == null
        ? 0
        : b.rows
              .where(
                (t) =>
                    c.primary ? b.parent(t).id == c.id : t.categoryId == c.id,
              )
              .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: text,
          maxLength: 40,
          decoration: InputDecoration(
            labelText: '分类名称',
            prefixIcon: Padding(
              padding: const EdgeInsets.all(9),
              child: CatIcon(icon, size: 28),
            ),
            errorText: error,
            counterText: '',
          ),
        ),
        gap(14),
        if (parent != null) ...[
          DropdownButtonFormField<String>(
            initialValue: parent,
            isExpanded: true,
            decoration: const InputDecoration(labelText: '所属一级分类'),
            items: [
              for (final p in b.groups(widget.income))
                DropdownMenuItem(
                  value: p.id,
                  child: Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => setState(() => parent = v),
          ),
          gap(14),
        ],
        const Text('选择分类图标', style: strong),
        gap(8),
        SizedBox(
          height: 175,
          child: GridView.builder(
            itemCount: icons.length,
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 58,
              mainAxisExtent: 50,
              crossAxisSpacing: 5,
              mainAxisSpacing: 5,
            ),
            itemBuilder: (_, i) {
              final id = icons[i];
              return Tooltip(
                message: Catalog.icons[id]!.name,
                child: Panel(
                  radius: 14,
                  padding: EdgeInsets.zero,
                  border: id == icon ? blue : line,
                  color: id == icon ? mist : white,
                  onTap: () => setState(() => icon = id),
                  child: Center(child: CatIcon(id, size: 34)),
                ),
              );
            },
          ),
        ),
        gap(8),
        if (c != null)
          if (usage > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('已有 $usage 笔记录使用该分类，无法删除', style: small),
            )
          else
            TextButton(
              onPressed: saving ? null : () => save(delete: true),
              child: const Text('删除分类', style: TextStyle(color: orange)),
            ),
        gap(10),
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: Pill(
                '取消',
                height: 44,
                bg: pale,
                onTap: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: Pill(
                '保存',
                height: 44,
                active: true,
                onTap: saving ? null : save,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
