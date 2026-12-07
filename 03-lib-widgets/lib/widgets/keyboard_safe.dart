import 'package:flutter/material.dart';

/// Extra room below a focused field so the caret sits above the keyboard.
EdgeInsets keyboardScrollPadding(BuildContext context) {
  final inset = MediaQuery.viewInsetsOf(context).bottom;
  return EdgeInsets.fromLTRB(20, 24, 20, 96 + inset);
}

/// Scrolls [context] into the visible area after the keyboard opens.
void scrollFocusedFieldIntoView(BuildContext context) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
      alignment: 0.18,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
  });
  Future<void>.delayed(const Duration(milliseconds: 320), () {
    if (!context.mounted) return;
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      alignment: 0.18,
    );
  });
}
