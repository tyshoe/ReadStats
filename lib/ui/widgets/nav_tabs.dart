import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:stylish_bottom_bar/stylish_bottom_bar.dart';

/// The four main tabs, in order: a tab's index is what the startup tab
/// setting stores. Read by the tab bar itself and by its pickers in Settings.
const List<(IconData, String)> navTabs = [
  (FluentIcons.library_16_filled, 'Library'),
  (FluentIcons.calendar_16_filled, 'Sessions'),
  (FluentIcons.data_pie_16_filled, 'Stats'),
  (FluentIcons.person_16_filled, 'Profile'),
];

/// Set to a tab's index to go to it from a page above the tabs, closing what
/// is open on the way.
final navTabRequest = ValueNotifier<int?>(null);

/// The tabs as [StylishBottomBar] takes them. It leaves a tab's title out in
/// the Simple style, and out of the unselected tabs in Animated, so there the
/// icon carries the name for screen readers.
List<BottomBarItem> navBarItems(ColorScheme colors, IconStyle style) => [
  for (final (icon, label) in navTabs)
    BottomBarItem(
      icon: Icon(
        icon,
        semanticLabel: style == IconStyle.Default ? null : label,
      ),
      selectedIcon: Icon(
        icon,
        color: colors.primary,
        semanticLabel: style == IconStyle.simple ? label : null,
      ),
      title: Text(label),
      unSelectedColor: colors.mutedText,
      selectedColor: colors.accentText,
    ),
];
