import 'package:flutter/material.dart';

import '../../domain/ledger.dart';
import '../shared/studio.dart';
import '../shared/ui.dart';

/// 搜索用独立的输入连接，关闭面板时保留页面的金额和选区。
Future<Category?> searchCategory(
  BuildContext context,
  Book book, {
  required bool income,
  required String? selectedId,
}) => showModalBottomSheet<Category>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _CategorySearch(book, income, selectedId),
);

class _CategorySearch extends StatefulWidget {
  const _CategorySearch(this.book, this.income, this.selectedId);
  final Book book;
  final bool income;
  final String? selectedId;

  @override
  State<_CategorySearch> createState() => _CategorySearchState();
}

class _CategorySearchState extends State<_CategorySearch> {
  final search = TextEditingController();
  late final choices = [
    for (final group in widget.book.groups(widget.income))
      ...widget.book.children(group.id),
  ];

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  List<Category> _matches(String text) {
    final query = text.trim().toLowerCase();
    return choices.where((c) {
      final parent = widget.book.cat(c.parentId!);
      return c.name.toLowerCase().contains(query) ||
          parent.name.toLowerCase().contains(query);
    }).toList();
  }

  void _choose(Category c) {
    if (ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context, c);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final direction = widget.income ? '收入' : '支出';
    final results = _matches(search.text);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .75,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('搜索$direction分类', style: colors.strong),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                TextField(
                  key: const ValueKey('entry-category-search'),
                  autofocus: true,
                  controller: search,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.search,
                  onSubmitted: (text) {
                    // 输入法可以在下一帧重建前连续提交最终文字和搜索动作。
                    final matches = _matches(text);
                    if (matches.length == 1) _choose(matches.single);
                  },
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: colors.canvas,
                    hintText: '搜索 ${choices.length} 个$direction分类',
                    suffixIcon: search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '清空搜索',
                            icon: const Icon(Icons.cancel_outlined),
                            onPressed: () => setState(search.clear),
                          ),
                  ),
                ),
                gap(6),
                Expanded(
                  child: results.isEmpty
                      ? Center(child: Text('没有匹配的分类', style: colors.small))
                      : ListView.builder(
                          key: ValueKey(search.text),
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          itemCount: results.length,
                          itemBuilder: (ctx, index) {
                            final c = results[index];
                            final active = c.id == widget.selectedId;
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              leading: colors.isStudio
                                  ? StudioCategoryIcon(c.icon)
                                  : CatIcon(c.icon, size: 34),
                              title: Text(c.name, style: colors.strong),
                              subtitle: Text(
                                widget.book.cat(c.parentId!).name,
                                style: colors.small,
                              ),
                              selected: active,
                              trailing: active
                                  ? Icon(
                                      Icons.check_rounded,
                                      color: colors.accent,
                                    )
                                  : null,
                              onTap: () => _choose(c),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
