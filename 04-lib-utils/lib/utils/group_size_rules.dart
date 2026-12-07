/// Group-stage events must fill complete pools (no leftover 6 in groups of 4).
abstract final class GroupSizeRules {
  /// [groupSize] `<= 0` means a single pool (no multiple required).
  static String? incompleteGroupsError({
    required int groupSize,
    required int count,
    bool allowEmpty = true,
  }) {
    if (groupSize <= 0) return null;
    if (count == 0) {
      if (allowEmpty) return null;
      return 'Groups of $groupSize need at least $groupSize participants.';
    }
    if (count % groupSize == 0) return null;
    final extra = count % groupSize;
    final need = groupSize - extra;
    return 'Groups of $groupSize need a multiple of $groupSize participants '
        '(for example ${_examples(groupSize)}). '
        'You have $count — add $need more, or remove $extra.';
  }

  /// Organizer add / import: the resulting total must be a complete set of groups.
  static String? batchAddError({
    required int groupSize,
    required int currentCount,
    required int addingCount,
  }) {
    if (groupSize <= 0) return null;
    if (addingCount <= 0) {
      return 'Add at least $groupSize participants for groups of $groupSize.';
    }
    final next = currentCount + addingCount;
    if (next >= groupSize && next % groupSize == 0) return null;
    return 'Cannot add $addingCount participant${addingCount == 1 ? '' : 's'} '
        'to groups of $groupSize '
        '(would be $next). Totals must be a multiple of $groupSize '
        '(for example ${_examples(groupSize)}).';
  }

  static String hint(int groupSize) {
    if (groupSize <= 0) return '';
    return 'Add participants in multiples of $groupSize only '
        '(groups of $groupSize — for example ${_examples(groupSize)}).';
  }

  static String _examples(int groupSize) =>
      '$groupSize, ${groupSize * 2}, ${groupSize * 3}';
}
