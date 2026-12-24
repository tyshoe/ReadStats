import 'package:flutter/material.dart';

/// One button at the foot of the share page: a round icon with its label under
/// it, swapping to a spinner while the capture runs and to a green tick once a
/// save or copy has landed.
///
/// Laid out by `ShareActionsRow`.
class ShareAction extends StatelessWidget {
  final Widget icon;

  /// Whether [icon] is an app's own round icon, which takes the place of the
  /// grey circle instead of sitting on it.
  final bool fullIcon;
  final String label;

  /// Replaces [label] while [isSuccess], for the buttons that show a tick.
  final String doneLabel;
  final ThemeData theme;

  /// Null disables the button, which is also how the row greys the rest out
  /// while one of them is working.
  final VoidCallback? onTap;

  final bool isLoading;
  final bool isSuccess;

  const ShareAction({
    super.key,
    required this.icon,
    required this.label,
    required this.theme,
    required this.onTap,
    this.fullIcon = false,
    this.doneLabel = '',
    this.isLoading = false,
    this.isSuccess = false,
  });

  /// Across the circle.
  static const double size = 52;

  static const Color _successColor = Color(0xFF34C759);

  @override
  Widget build(BuildContext context) {
    // One item to a screen reader, named by the text under the circle. Live,
    // so the spinner and the tick are heard as they come.
    return Semantics(
      container: true,
      button: true,
      enabled: onTap != null,
      liveRegion: isLoading || isSuccess,
      label: isSuccess
          ? doneLabel
          : isLoading
          ? '$label, working'
          : label,
      onTap: isSuccess ? null : onTap,
      excludeSemantics: true,
      child: _content(),
    );
  }

  Widget _content() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: isSuccess
                ? _successColor
                : theme.colorScheme.onSurface.withValues(alpha: 0.15),
            shape: BoxShape.circle,
          ),
          child: isLoading
              ? Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                )
              : isSuccess
              ? const Icon(Icons.check_rounded, color: Colors.white, size: 24)
              : IconButton(
                  icon: fullIcon
                      ? Opacity(opacity: onTap != null ? 1 : 0.3, child: icon)
                      : icon,
                  iconSize: fullIcon ? size : 24,
                  padding: fullIcon ? EdgeInsets.zero : null,
                  color: onTap != null
                      ? theme.colorScheme.onSurface
                      : theme.colorScheme.onSurface.withValues(alpha: 0.3),
                  onPressed: onTap,
                ),
        ),
        const SizedBox(height: 6),
        Text(
          isSuccess ? doneLabel : label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            color: isSuccess
                ? _successColor
                : theme.colorScheme.onSurface.withValues(
                    alpha: onTap != null ? 0.82 : 0.3,
                  ),
          ),
        ),
      ],
    );
  }
}
