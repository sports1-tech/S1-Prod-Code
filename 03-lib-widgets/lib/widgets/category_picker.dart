import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../theme/app_theme.dart';

/// Multi-select tournament categories with an explicit Add category action.
class TournamentCategoryPicker extends StatelessWidget {
  final Set<LeaderboardCategory> selected;
  final VoidCallback onChanged;
  final int minSelected;

  const TournamentCategoryPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.minSelected = 1,
  });

  Future<void> _openAddCategory(BuildContext context) async {
    final available = LeaderboardCategory.values
        .where((c) => !selected.contains(c))
        .toList();
    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All categories are already added')),
      );
      return;
    }

    final picked = await showModalBottomSheet<LeaderboardCategory>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => _AddCategorySheet(available: available),
    );
    if (picked == null) return;
    selected.add(picked);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final ordered = [
      for (final c in LeaderboardCategory.values)
        if (selected.contains(c)) c,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Categories offered',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: AppColors.navy,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => _openAddCategory(context),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add category'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          ordered.isEmpty
              ? 'Add at least one category for this tournament.'
              : '${ordered.length} categor${ordered.length == 1 ? 'y' : 'ies'} selected.',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12.5,
          ),
        ),
        const SizedBox(height: 10),
        if (ordered.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.navy.withValues(alpha: 0.1)),
            ),
            child: Text(
              'No categories yet. Tap Add category to choose Open, Junior, or Veteran events.',
              style: TextStyle(
                color: AppColors.textSecondary,
                height: 1.35,
              ),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in ordered)
                InputChip(
                  label: Text(c.label),
                  selected: true,
                  onDeleted: ordered.length > minSelected
                      ? () {
                          selected.remove(c);
                          onChanged();
                        }
                      : null,
                  deleteIconColor: AppColors.navy.withValues(alpha: 0.55),
                  selectedColor: AppColors.court.withValues(alpha: 0.15),
                  checkmarkColor: AppColors.court,
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ActionChip(
                avatar: const Icon(Icons.add, size: 18),
                label: const Text('Add category'),
                onPressed: () => _openAddCategory(context),
              ),
            ],
          ),
        const SizedBox(height: 12),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 4),
            title: Text(
              'Browse all categories',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: AppColors.navy,
              ),
            ),
            subtitle: Text(
              'Quick-select Open / Junior / Veteran groups',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            children: [
              _FamilyBlock(
                title: 'OPEN CATEGORIES',
                initiallyExpanded: true,
                bands: const [CategoryAgeBand.open],
                selected: selected,
                minSelected: minSelected,
                onChanged: onChanged,
              ),
              _FamilyBlock(
                title: 'JUNIOR CATEGORIES',
                initiallyExpanded: false,
                bands: CategoryAgeBand.values
                    .where((b) => b.family == CategoryFamily.junior)
                    .toList(),
                selected: selected,
                minSelected: minSelected,
                onChanged: onChanged,
              ),
              _FamilyBlock(
                title: 'VETERAN / AGE CATEGORIES',
                initiallyExpanded: false,
                bands: CategoryAgeBand.values
                    .where((b) => b.family == CategoryFamily.veteran)
                    .toList(),
                selected: selected,
                minSelected: minSelected,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AddCategorySheet extends StatefulWidget {
  final List<LeaderboardCategory> available;

  const _AddCategorySheet({required this.available});

  @override
  State<_AddCategorySheet> createState() => _AddCategorySheetState();
}

class _AddCategorySheetState extends State<_AddCategorySheet> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.available
        : widget.available
            .where(
              (c) =>
                  c.label.toLowerCase().contains(q) ||
                  c.shortLabel.toLowerCase().contains(q),
            )
            .toList();

    final open = filtered
        .where((c) => c.band.family == CategoryFamily.open)
        .toList();
    final junior = filtered
        .where((c) => c.band.family == CategoryFamily.junior)
        .toList();
    final veteran = filtered
        .where((c) => c.band.family == CategoryFamily.veteran)
        .toList();

    final maxH = MediaQuery.sizeOf(context).height * 0.85;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Add category',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 18,
                color: AppColors.navy,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: TextField(
              controller: _query,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Search categories…',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'No matching categories',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                    children: [
                      if (open.isNotEmpty) ...[
                        const _SheetSectionTitle('Open'),
                        for (final c in open) _CategoryTile(category: c),
                      ],
                      if (junior.isNotEmpty) ...[
                        const _SheetSectionTitle('Junior'),
                        for (final c in junior) _CategoryTile(category: c),
                      ],
                      if (veteran.isNotEmpty) ...[
                        const _SheetSectionTitle('Veteran / age'),
                        for (final c in veteran) _CategoryTile(category: c),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _SheetSectionTitle extends StatelessWidget {
  final String text;

  const _SheetSectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 12,
          letterSpacing: 0.4,
          color: AppColors.navy,
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final LeaderboardCategory category;

  const _CategoryTile({required this.category});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(
        category.label,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(category.shortLabel),
      trailing: Icon(Icons.add_circle_outline, color: AppColors.court),
      onTap: () => Navigator.pop(context, category),
    );
  }
}

class _FamilyBlock extends StatelessWidget {
  final String title;
  final bool initiallyExpanded;
  final List<CategoryAgeBand> bands;
  final Set<LeaderboardCategory> selected;
  final int minSelected;
  final VoidCallback onChanged;

  const _FamilyBlock({
    required this.title,
    required this.initiallyExpanded,
    required this.bands,
    required this.selected,
    required this.minSelected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final familyItems = [
      for (final band in bands) ...LeaderboardCategory.forBand(band),
    ];
    final selectedInFamily = familyItems.where(selected.contains).length;

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        title: Text(
          '$title · $selectedInFamily selected',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 13,
            letterSpacing: 0.3,
            color: AppColors.navy,
          ),
        ),
        children: [
          for (final band in bands)
            _BandChips(
              band: band,
              showBandTitle: bands.length > 1,
              selected: selected,
              minSelected: minSelected,
              onChanged: onChanged,
            ),
        ],
      ),
    );
  }
}

class _BandChips extends StatelessWidget {
  final CategoryAgeBand band;
  final bool showBandTitle;
  final Set<LeaderboardCategory> selected;
  final int minSelected;
  final VoidCallback onChanged;

  const _BandChips({
    required this.band,
    required this.showBandTitle,
    required this.selected,
    required this.minSelected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final items = LeaderboardCategory.forBand(band);
    final allOn = items.every(selected.contains);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (showBandTitle)
                Expanded(
                  child: Text(
                    band.sectionTitle,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: AppColors.textPrimary,
                    ),
                  ),
                )
              else
                const Spacer(),
              TextButton(
                onPressed: () {
                  if (allOn) {
                    for (final c in items) {
                      if (selected.length > minSelected) selected.remove(c);
                    }
                  } else {
                    selected.addAll(items);
                  }
                  onChanged();
                },
                child: Text(allOn ? 'Clear' : 'Select all'),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in items)
                FilterChip(
                  label: Text(c.label),
                  selected: selected.contains(c),
                  onSelected: (on) {
                    if (on) {
                      selected.add(c);
                    } else if (selected.length > minSelected) {
                      selected.remove(c);
                    }
                    onChanged();
                  },
                  selectedColor: AppColors.court.withValues(alpha: 0.15),
                  checkmarkColor: AppColors.court,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
