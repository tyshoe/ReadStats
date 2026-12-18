import 'package:flutter/material.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/repositories/tag_repository.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/ui/pages/book/book_detail_page.dart';
import 'package:read_stats/ui/pages/book/book_form_page.dart';
import 'package:read_stats/ui/pages/series/widgets/next_in_series_sheet.dart';
import 'package:read_stats/ui/pages/sessions/session_form_page.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/delete_books_with_undo.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// Opens a book's page from anywhere outside Library that only has its id: a
/// stat, a cover in a recap. Editing, logging a session and deleting all work
/// from there; [onChanged] runs after any of them.
///
/// [context] must outlive the book's page, so pass the opening page's own.
Future<void> openBookById(
  BuildContext context,
  int bookId, {
  required SettingsViewModel settingsViewModel,
  VoidCallback? onChanged,
}) async {
  final repository = BookRepository();
  void changed() => onChanged?.call();

  final found = await repository.getBookById(bookId);
  if (found == null) return;
  final book = Map<String, dynamic>.from(found);
  final cover = book['cover_path'] as String?;
  if (cover != null && cover.isNotEmpty) {
    book['cover_path'] = await CoverService.resolveFullPath(cover);
  }
  if (!context.mounted) return;

  openBookDetail(
    context,
    book,
    tagRepository: TagRepository(),
    bookRepository: repository,
    settingsViewModel: settingsViewModel,
    refreshCallback: changed,
    navigateToEditBookPage: (Map<String, dynamic>? book) async {
      await Navigator.push(
        context,
        MaterialPageRoute(
          settings: FullWidthPage.settings,
          builder: (_) => BookFormPage(
            onSave: (_) async => changed(),
            settingsViewModel: settingsViewModel,
            book: book,
          ),
        ),
      );
    },
    navigateToAddSessionPage: (Map<String, dynamic> book) async {
      final books = await repository.getBooks();
      if (!context.mounted) return;
      final finishedBook = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(
          settings: FullWidthPage.settings,
          builder: (_) => SessionFormPage(
            availableBooks: books.map((b) => b.toMap()).toList(),
            book: book,
            onSave: changed,
            settingsViewModel: settingsViewModel,
            sessionRepository: SessionRepository(),
            bookRepository: repository,
          ),
        ),
      );
      if (finishedBook == null || !context.mounted) return;
      await afterFinishingBook(
        context: context,
        book: finishedBook,
        bookRepository: repository,
        settingsViewModel: settingsViewModel,
      );
      changed();
    },
    confirmDelete: (int id) => _confirmDelete(context, repository, id, changed),
  );
}

/// From the book's page, which closes with the dialog.
void _confirmDelete(
  BuildContext pageContext,
  BookRepository repository,
  int bookId,
  VoidCallback changed,
) {
  showDialog(
    context: pageContext,
    builder: (context) => AlertDialog(
      title: const Text('Delete Book'),
      content: const Text(
        'The book and its sessions can be recovered for 30 days from '
        'Settings → Data → Recently Deleted.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () async {
            await deleteBooksWithUndo(
              repository,
              [bookId],
              onRestored: changed,
            );
            if (context.mounted && pageContext.mounted) {
              Navigator.pop(context);
              Navigator.pop(pageContext);
            }
            changed();
          },
          child: const Text('Delete'),
        ),
      ],
    ),
  );
}
