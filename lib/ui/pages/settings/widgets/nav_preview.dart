import 'package:flutter/material.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/large_text.dart';
import 'package:read_stats/ui/widgets/nav_tabs.dart';
import 'package:stylish_bottom_bar/stylish_bottom_bar.dart';

/// Interactive preview of the app's bottom tab bar, shown in Settings.
///
/// It renders the real [StylishBottomBar] using the user's current style and
/// accent (kept in sync with `navigation_menu.dart`). The segmented control changes the
/// bar's *style*; tapping a tab in the bar sets the *startup tab*. Both
/// navigation settings are configured live, in place, rather than through two
/// separate text pickers — the user sees exactly what they're choosing.
class NavPreview extends StatelessWidget {
  final SettingsViewModel settingsViewModel;

  const NavPreview({super.key, required this.settingsViewModel});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return AnimatedBuilder(
      animation: Listenable.merge([
        settingsViewModel.navStyleNotifier,
        settingsViewModel.defaultTabNotifier,
        settingsViewModel.accentColorNotifier,
      ]),
      builder: (context, _) {
        final style = settingsViewModel.navStyleNotifier.value;
        final startupTab = settingsViewModel.defaultTabNotifier.value;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Style selector — drives the bar's look directly below it.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<IconStyle>(
                  direction: hasLargeText(context)
                      ? Axis.vertical
                      : Axis.horizontal,
                  segments: const [
                    ButtonSegment(
                        value: IconStyle.Default, label: Text('Standard')),
                    ButtonSegment(
                        value: IconStyle.simple, label: Text('Simple')),
                    ButtonSegment(
                        value: IconStyle.animated, label: Text('Animated')),
                  ],
                  selected: {style},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) =>
                      settingsViewModel.setNavStyle(selection.first),
                ),
              ),
            ),
            // Hint sits above the bar it refers to.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                'Tap a tab to choose where the app opens.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: 4),
            // The bar, flush with the card's rounded bottom edge.
            ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(12)),
              child: TabLabelSize(
                child: StylishBottomBar(
                items: navBarItems(Theme.of(context).colorScheme, style),
                currentIndex: startupTab,
                onTap: (index) => settingsViewModel.setDefaultTab(index),
                option: AnimatedBarOptions(
                  iconSize: 28,
                  iconStyle: style,
                  opacity: 0.3,
                ),
                // Lighter than the real bar, and flat, so the two aren't
                // mistaken for each other.
                backgroundColor: theme.brightness == Brightness.dark
                    ? colors.surfaceContainerHighest
                    : Colors.white,
                elevation: 0,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
