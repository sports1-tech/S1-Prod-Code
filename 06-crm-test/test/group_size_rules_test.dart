import 'package:flutter_test/flutter_test.dart';

import 'package:sportsone/utils/group_size_rules.dart';

void main() {
  test('groups of 4 reject a field of 6', () {
    expect(
      GroupSizeRules.incompleteGroupsError(groupSize: 4, count: 6),
      contains('multiple of 4'),
    );
    expect(
      GroupSizeRules.batchAddError(
        groupSize: 4,
        currentCount: 0,
        addingCount: 6,
      ),
      contains('Cannot add 6'),
    );
  });

  test('groups of 4 accept 4, 8, 12', () {
    for (final n in [4, 8, 12]) {
      expect(
        GroupSizeRules.incompleteGroupsError(groupSize: 4, count: n),
        isNull,
      );
      expect(
        GroupSizeRules.batchAddError(
          groupSize: 4,
          currentCount: 0,
          addingCount: n,
        ),
        isNull,
      );
    }
  });

  test('groups of 2 reject an odd total', () {
    expect(
      GroupSizeRules.incompleteGroupsError(groupSize: 2, count: 5),
      contains('multiple of 2'),
    );
    expect(
      GroupSizeRules.batchAddError(
        groupSize: 2,
        currentCount: 4,
        addingCount: 1,
      ),
      contains('Cannot add 1'),
    );
    expect(
      GroupSizeRules.batchAddError(
        groupSize: 2,
        currentCount: 4,
        addingCount: 2,
      ),
      isNull,
    );
  });

  test('single pool has no multiple rule', () {
    expect(
      GroupSizeRules.incompleteGroupsError(groupSize: 0, count: 6),
      isNull,
    );
    expect(
      GroupSizeRules.batchAddError(
        groupSize: 0,
        currentCount: 0,
        addingCount: 6,
      ),
      isNull,
    );
  });
}
