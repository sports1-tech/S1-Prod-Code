import 'package:flutter/material.dart';

import 'keyboard_safe.dart';

/// Search box shown after a draw exists, to jump to a player's fixture.
class PlayerMatchSearchField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hint;
  final String label;

  const PlayerMatchSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.hint = 'Type a player name',
    this.label = "Find a player's match",
  });

  @override
  Widget build(BuildContext context) {
    final hasQuery = controller.text.trim().isNotEmpty;
    return TextField(
      controller: controller,
      textInputAction: TextInputAction.search,
      onTap: () => scrollFocusedFieldIntoView(context),
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
        prefixIcon: const Icon(Icons.search),
        suffixIcon: hasQuery
            ? IconButton(
                tooltip: 'Clear',
                onPressed: () {
                  controller.clear();
                  onChanged('');
                },
                icon: const Icon(Icons.clear),
              )
            : null,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
    );
  }
}
