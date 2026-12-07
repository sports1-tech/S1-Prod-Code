import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/download_file.dart';

const _categoryStar = Color(0xFFE8B31A);

/// Chips under "Participants by Category".
///
/// An empty [starred] set shows every category. Any star limits the row to
/// those categories, keeping [ordered].
List<LeaderboardCategory> participantCategoryChips({
  required List<LeaderboardCategory> ordered,
  required Iterable<LeaderboardCategory> starred,
}) {
  final pins = starred.toSet();
  final picked = <LeaderboardCategory>[
    for (final category in ordered)
      if (pins.contains(category)) category,
  ];
  if (picked.isEmpty) return List<LeaderboardCategory>.from(ordered);
  return picked;
}

/// Draws & fixtures participant desk: category cards, search, and a paged list.
class ParticipantCategoryGrid extends StatefulWidget {
  final Tournament tournament;
  final LeaderboardCategory selectedCategory;
  final ValueChanged<LeaderboardCategory> onCategorySelected;
  final void Function(LeaderboardCategory category) onAdd;
  final void Function(Registration registration) onEdit;
  final void Function(Registration registration) onRemove;

  const ParticipantCategoryGrid({
    super.key,
    required this.tournament,
    required this.selectedCategory,
    required this.onCategorySelected,
    required this.onAdd,
    required this.onEdit,
    required this.onRemove,
  });

  @override
  State<ParticipantCategoryGrid> createState() =>
      _ParticipantCategoryGridState();
}

class _ParticipantCategoryGridState extends State<ParticipantCategoryGrid> {
  static const _pageSize = 10;

  final _search = TextEditingController();
  String _query = '';
  int _page = 0;

  /// Null means every category card is shown.
  LeaderboardCategory? _filter;

  List<LeaderboardCategory> get _orderedCategories {
    final t = widget.tournament;
    final scheduled = t.publishedSchedule.map((s) => s.category).toList();
    final rest = [
      for (final c in t.categories)
        if (!scheduled.contains(c)) c,
    ];
    return [...scheduled, ...rest];
  }

  LeaderboardCategory get _selected {
    final cats = _orderedCategories;
    if (cats.isEmpty) return widget.selectedCategory;
    if (cats.contains(widget.selectedCategory)) return widget.selectedCategory;
    return cats.first;
  }

  @override
  void didUpdateWidget(covariant ParticipantCategoryGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedCategory != widget.selectedCategory) {
      _page = 0;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Registration r) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (r.displayName.toLowerCase().contains(q)) return true;
    if (r.playerName.toLowerCase().contains(q)) return true;
    if ((r.partnerName ?? '').toLowerCase().contains(q)) return true;
    return false;
  }

  void _select(LeaderboardCategory category) {
    setState(() => _page = 0);
    if (category == widget.selectedCategory) return;
    _search.clear();
    setState(() => _query = '');
    widget.onCategorySelected(category);
  }

  void _toggleStar(LeaderboardCategory category) {
    final tournament = widget.tournament;
    final starred = tournament.fixtureStarredCategories.toSet();
    if (!starred.remove(category)) starred.add(category);
    final saved = AppState.instance.setFixtureStarredCategories(
      tournament.id,
      starred,
    );
    if (!saved) {
      tournament.fixtureStarredCategories
        ..clear()
        ..addAll([
          for (final candidate in tournament.categories)
            if (starred.contains(candidate)) candidate,
        ]);
    }
    setState(() {});
  }

  void _export(List<Registration> rows, LeaderboardCategory category) {
    final lines = <String>[
      'No,Participant Name,Category',
      for (var i = 0; i < rows.length; i++)
        '${i + 1},${_csv(rows[i].displayName)},${_csv(category.label)}',
    ];
    final slug = category.shortLabel.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '');
    try {
      downloadBytes(
        filename: 'participants-$slug.csv',
        bytes: utf8.encode(lines.join('\n')),
        mimeType: 'text/csv',
      );
    } catch (error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not download the CSV. $error')),
      );
    }
  }

  String _csv(String value) {
    final clean = value.replaceAll('"', '""');
    return '"$clean"';
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final t = widget.tournament;
    final cats = _orderedCategories;
    final category = _selected;
    final starred = t.fixtureStarredCategories.toSet();
    final visibleCats = participantCategoryChips(
      ordered: cats,
      starred: starred,
    );
    final all = state.confirmedRegistrationsForCategory(t.id, category);
    final shown = all.where(_matches).toList()
      ..sort(
        (a, b) =>
            a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
      );
    final pages = shown.isEmpty ? 1 : ((shown.length - 1) ~/ _pageSize) + 1;
    final page = _page.clamp(0, pages - 1);
    final start = page * _pageSize;
    final slice = shown.skip(start).take(_pageSize).toList();
    final from = shown.isEmpty ? 0 : start + 1;
    final to = shown.isEmpty ? 0 : start + slice.length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 640;
              final title = Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.court.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.account_tree_outlined,
                      color: AppColors.court,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Draws & Fixtures',
                          style: TextStyle(
                            color: AppColors.court,
                            fontWeight: FontWeight.w800,
                            fontSize: 20,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Manage draws, fixtures and schedule for each category.',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              final add = FilledButton.icon(
                onPressed: () => widget.onAdd(category),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.court,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: Text('Add-${category.shortLabel}'),
              );
              if (stacked) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    title,
                    const SizedBox(height: 12),
                    Align(alignment: Alignment.centerRight, child: add),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 12),
                  add,
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.divider),
            ),
            child: Row(
              children: [
                const Text(
                  'Category',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _CategoryDropdown(
                    categories: cats,
                    value: cats.contains(_filter) ? _filter : null,
                    starred: starred,
                    onSelected: (c) {
                      setState(() {
                        _filter = c;
                        _page = 0;
                      });
                      if (c != null) _select(c);
                    },
                    onToggleStar: _toggleStar,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Participants by Category',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          if (visibleCats.isEmpty)
            Text(
              'No categories on this tournament yet.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final c in visibleCats)
                  _CategoryCard(
                    category: c,
                    count:
                        state.confirmedRegistrationsForCategory(t.id, c).length,
                    selected: c == category,
                    starred: starred.contains(c),
                    onTap: () => _select(c),
                    onToggleStar: () => _toggleStar(c),
                  ),
              ],
            ),
          const SizedBox(height: 18),
          Text(
            '${category.shortLabel} · ${category.label} (${all.length})',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 720;
              final search = TextField(
                controller: _search,
                onChanged: (v) => setState(() {
                  _query = v;
                  _page = 0;
                }),
                decoration: InputDecoration(
                  hintText: 'Search participants',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.divider),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.divider),
                  ),
                ),
              );
              final csv = OutlinedButton.icon(
                onPressed:
                    shown.isEmpty ? null : () => _export(shown, category),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.court,
                  side: const BorderSide(color: AppColors.divider),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text('Download CSV'),
              );
              if (stacked) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    search,
                    const SizedBox(height: 10),
                    Align(alignment: Alignment.centerRight, child: csv),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: search),
                  const SizedBox(width: 12),
                  csv,
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          _ParticipantTable(
            rows: slice,
            startIndex: start,
            query: _query,
            empty: all.isEmpty,
            onEdit: widget.onEdit,
            onRemove: widget.onRemove,
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final pager = _Pager(
                page: page,
                pages: pages,
                onPage: (p) => setState(() => _page = p),
              );
              final caption = Text(
                'Showing $from–$to of ${shown.length} participants',
                style: const TextStyle(
                  color: AppColors.court,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              );
              if (constraints.maxWidth < 640) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    caption,
                    const SizedBox(height: 8),
                    Align(alignment: Alignment.centerRight, child: pager),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: caption),
                  pager,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CategoryDropdown extends StatefulWidget {
  final List<LeaderboardCategory> categories;
  final LeaderboardCategory? value;
  final Set<LeaderboardCategory> starred;
  final ValueChanged<LeaderboardCategory?> onSelected;
  final ValueChanged<LeaderboardCategory> onToggleStar;

  const _CategoryDropdown({
    required this.categories,
    required this.value,
    required this.starred,
    required this.onSelected,
    required this.onToggleStar,
  });

  @override
  State<_CategoryDropdown> createState() => _CategoryDropdownState();
}

class _CategoryDropdownState extends State<_CategoryDropdown> {
  final _menu = MenuController();

  String get _label {
    final value = widget.value;
    if (value == null) return 'All Categories';
    return '${value.shortLabel} · ${value.label}';
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return MenuAnchor(
          controller: _menu,
          crossAxisUnconstrained: false,
          style: MenuStyle(
            backgroundColor: const WidgetStatePropertyAll(Colors.white),
            surfaceTintColor: const WidgetStatePropertyAll(Colors.white),
            elevation: const WidgetStatePropertyAll(8),
            minimumSize: WidgetStatePropertyAll(Size(width, 0)),
            maximumSize: WidgetStatePropertyAll(Size(width, 320)),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(vertical: 6),
            ),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: AppColors.divider),
              ),
            ),
          ),
          menuChildren: [
            _menuRow(
              label: 'All Categories',
              selected: widget.value == null,
              onTap: () {
                _menu.close();
                widget.onSelected(null);
              },
            ),
            for (final category in widget.categories)
              _menuRow(
                label: '${category.shortLabel} · ${category.label}',
                selected: widget.value == category,
                starred: widget.starred.contains(category),
                onTap: () {
                  _menu.close();
                  widget.onSelected(category);
                },
                onToggleStar: () => widget.onToggleStar(category),
              ),
          ],
          builder: (context, controller, child) {
            return Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  if (controller.isOpen) {
                    controller.close();
                  } else {
                    controller.open();
                  }
                },
                child: InputDecorator(
                  isFocused: controller.isOpen,
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.divider),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.divider),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.court),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _label,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      Icon(
                        controller.isOpen
                            ? Icons.arrow_drop_up
                            : Icons.arrow_drop_down,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _menuRow({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    bool starred = false,
    VoidCallback? onToggleStar,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: selected
                  ? AppColors.court.withValues(alpha: 0.08)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (onToggleStar != null)
            IconButton(
              tooltip: starred
                  ? 'Remove from Participants by Category'
                  : 'Show under Participants by Category',
              visualDensity: VisualDensity.compact,
              onPressed: onToggleStar,
              icon: Icon(
                starred ? Icons.star_rounded : Icons.star_border_rounded,
                size: 20,
                color: starred ? _categoryStar : AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  final LeaderboardCategory category;
  final int count;
  final bool selected;
  final bool starred;
  final VoidCallback onTap;
  final VoidCallback onToggleStar;

  const _CategoryCard({
    required this.category,
    required this.count,
    required this.selected,
    required this.starred,
    required this.onTap,
    required this.onToggleStar,
  });

  @override
  Widget build(BuildContext context) {
    final tone = selected ? AppColors.court : AppColors.textPrimary;
    return Material(
      color: selected ? AppColors.court.withValues(alpha: 0.1) : Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minWidth: 148),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.court : AppColors.divider,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: starred
                        ? 'Remove from Participants by Category'
                        : 'Show under Participants by Category',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    onPressed: onToggleStar,
                    icon: Icon(
                      starred ? Icons.star_rounded : Icons.star_border_rounded,
                      size: 18,
                      color: starred ? _categoryStar : AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    category.shortLabel,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: tone,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '$count participant${count == 1 ? '' : 's'}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? AppColors.court : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ParticipantTable extends StatelessWidget {
  final List<Registration> rows;
  final int startIndex;
  final String query;
  final bool empty;
  final void Function(Registration registration) onEdit;
  final void Function(Registration registration) onRemove;

  const _ParticipantTable({
    required this.rows,
    required this.startIndex,
    required this.query,
    required this.empty,
    required this.onEdit,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: const Color(0xFFF4F8FC),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: const Row(
              children: [
                SizedBox(
                  width: 48,
                  child: Text(
                    '#',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    'Participant Name',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                SizedBox(width: 84),
              ],
            ),
          ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
              child: Text(
                empty
                    ? 'No participants in this category yet.'
                    : 'No participant matches "${query.trim()}".',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13.5,
                ),
              ),
            )
          else
            for (var i = 0; i < rows.length; i++)
              Container(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: AppColors.divider),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 48,
                      child: Text(
                        '${startIndex + i + 1}',
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        rows[i].displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w500,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Edit',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onEdit(rows[i]),
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: AppColors.court,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onRemove(rows[i]),
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: AppColors.court,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _Pager extends StatelessWidget {
  final int page;
  final int pages;
  final ValueChanged<int> onPage;

  const _Pager({
    required this.page,
    required this.pages,
    required this.onPage,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PageChip(
          icon: Icons.chevron_left,
          enabled: page > 0,
          onTap: () => onPage(page - 1),
        ),
        for (var i = 0; i < pages; i++) ...[
          const SizedBox(width: 4),
          _PageChip(
            label: '${i + 1}',
            selected: i == page,
            onTap: () => onPage(i),
          ),
        ],
        const SizedBox(width: 4),
        _PageChip(
          icon: Icons.chevron_right,
          enabled: page < pages - 1,
          onTap: () => onPage(page + 1),
        ),
      ],
    );
  }
}

class _PageChip extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _PageChip({
    this.label,
    this.icon,
    this.selected = false,
    this.enabled = true,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = selected ? AppColors.court : const Color(0xFFF4F7FB);
    final fg = selected
        ? Colors.white
        : enabled
            ? AppColors.textPrimary
            : AppColors.textSecondary.withValues(alpha: 0.5);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: enabled && !selected ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 32,
          height: 32,
          child: Center(
            child: icon != null
                ? Icon(icon, size: 18, color: fg)
                : Text(
                    label!,
                    style: TextStyle(
                      color: fg,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
