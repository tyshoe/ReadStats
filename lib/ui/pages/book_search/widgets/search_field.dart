import 'package:flutter/material.dart';
import 'package:read_stats/ui/widgets/field_decoration.dart';

/// The box a book search page is typed into, on the page under its title so
/// the title is free to say which step this is.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.hint,
    this.focusNode,
    this.icon = Icons.search,
    this.onChanged,
    this.onSubmitted,
    required this.onClear,
    this.trailing,
  });

  final TextEditingController controller;
  final String hint;
  final FocusNode? focusNode;
  final IconData icon;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback onClear;

  /// Another button at the end of the box, after the one that clears it.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        textInputAction: TextInputAction.search,
        textAlignVertical: TextAlignVertical.center,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        decoration: filledFieldDecoration(theme).copyWith(
          hintText: hint,
          hintStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          prefixIcon: Icon(icon),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (controller.text.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Clear',
                  onPressed: onClear,
                ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}
