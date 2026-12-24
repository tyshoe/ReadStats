import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:read_stats/data/models/app_note.dart';

extension NoteKindIcon on NoteKind {
  IconData get icon => switch (this) {
    NoteKind.update => Icons.new_releases,
    NoteKind.holiday => Icons.celebration,
    NoteKind.thanks => Icons.favorite,
    NoteKind.survey => Icons.poll,
    NoteKind.note => Icons.campaign,
  };
}

/// The names a feature line in `news/news.json` can use for its icon.
/// `tool/publish_news.dart` reads them from this file to check a note.
const Map<String, IconData> noteIcons = {
  'accessibility': Icons.accessibility_new,
  'activity': Icons.history,
  'audiobook': Icons.headphones,
  'backup': Icons.backup,
  'book': Icons.menu_book,
  'calendar': Icons.calendar_month,
  'camera': Icons.photo_camera,
  'chart': Icons.bar_chart,
  'cover': Icons.image,
  'delete': Icons.auto_delete,
  'edition': Icons.library_books,
  'export': Icons.upload_file,
  'goal': Icons.flag,
  'import': Icons.download,
  'library': Icons.collections_bookmark,
  'lock_screen': Icons.screen_lock_portrait,
  'medal': Icons.military_tech,
  'money': Icons.payments,
  'notification': Icons.notifications,
  'planner': Icons.event_note,
  'profile': Icons.person,
  'recap': Icons.auto_awesome,
  'reread': Icons.replay,
  'scan': FluentIcons.barcode_scanner_24_regular,
  'search': Icons.search,
  'season': Icons.ac_unit,
  'series': Icons.format_list_numbered,
  'settings': Icons.settings,
  'share': Icons.ios_share,
  'star': Icons.star,
  'support': Icons.favorite,
  'tablet': Icons.tablet_mac,
  'timer': Icons.timer,
};
