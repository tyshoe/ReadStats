import 'package:flutter/material.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/ui/pages/book/open_book.dart';
import 'package:read_stats/ui/pages/book_search/book_search_sheet.dart';
import 'package:read_stats/ui/pages/profile/milestone_celebration_page.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// Adds a book to a library that has none, on the search page with its first
/// time guide, then opens it: a first save that led back to the search would
/// leave a new reader wondering whether it worked. A batch of scans has no one
/// book to open, and ends in the Library.
///
/// A celebration set off on the way (a goal met, a batch of finished books)
/// waits until this is over. [context] must outlive the pages opened: pass a
/// tab's own.
Future<void> addFirstBook(
  BuildContext context, {
  required SettingsViewModel settingsViewModel,
  required VoidCallback onChanged,
}) => CelebrationHold.during(() async {
  await Navigator.push(
    context,
    MaterialPageRoute<void>(
      settings: FullWidthPage.settings,
      builder: (_) => BookSearchSheet(
        settingsViewModel: settingsViewModel,
        onSave: (_) => onChanged(),
        firstBook: true,
      ),
    ),
  );
  final books = await BookRepository().getBooks();
  final id = books.length == 1 ? books.single.id : null;
  if (id == null || !context.mounted) return;
  await openBookById(
    context,
    id,
    settingsViewModel: settingsViewModel,
    onChanged: onChanged,
  );
});
