import 'package:flutter/material.dart';

/// A tab with nothing in it yet: what fills it, and the way to start.
class EmptyTab extends StatelessWidget {
  final String text;
  final String buttonLabel;
  final IconData buttonIcon;
  final VoidCallback onPressed;

  const EmptyTab({
    super.key,
    required this.text,
    required this.buttonLabel,
    required this.buttonIcon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onPressed,
              icon: Icon(buttonIcon, size: 20),
              label: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}
