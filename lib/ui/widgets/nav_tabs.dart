import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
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

List<BottomBarItem> navBarItems(Color accent) => [
  for (final (icon, label) in navTabs)
    BottomBarItem(
      icon: Icon(icon),
      selectedIcon: Icon(icon, color: accent),
      title: Text(label),
      unSelectedColor: Colors.grey,
      selectedColor: accent,
    ),
];
