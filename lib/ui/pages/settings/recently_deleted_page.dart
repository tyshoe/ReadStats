import 'package:flutter/material.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/data/models/deleted_book.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';
import 'package:read_stats/ui/widgets/large_text.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// Books deleted in the last 30 days, to restore or delete for good.
class RecentlyDeletedPage extends StatefulWidget {
  const RecentlyDeletedPage({super.key});

  @override
  State<RecentlyDeletedPage> createState() => _RecentlyDeletedPageState();
}

class _RecentlyDeletedPageState extends State<RecentlyDeletedPage> {
  static const double _coverWidth = 48;

  final _repository = BookRepository();
  List<DeletedBook>? _books;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('recently_deleted');
    _load();
  }

  Future<void> _load() async {
    final books = await _repository.getDeletedBooks();
    if (mounted) setState(() => _books = books);
  }

  Future<void> _restore(DeletedBook book) async {
    // Off the list at once, so it can't be tapped twice.
    setState(() => _books!.remove(book));
    try {
      if (await _repository.restoreDeletedBook(book.id)) {
        AnalyticsService.instance
            .booksRestored(source: 'recently_deleted', count: 1);
        AppSnackbar.show('${book.title} restored');
      }
    } catch (e) {
      AppSnackbar.show('Couldn’t restore ${book.title}');
      await _load();
    }
  }

  Future<void> _restoreAll() async {
    final ids = [for (final b in _books!) b.id];
    setState(() => _books = []);
    try {
      final restored = await _repository.restoreDeletedBooks(ids);
      if (restored == 0) return;
      AnalyticsService.instance
          .booksRestored(source: 'recently_deleted', count: restored);
      AppSnackbar.show(
          restored == 1 ? '1 book restored' : '$restored books restored');
    } catch (e) {
      AppSnackbar.show('Couldn’t restore every book');
      await _load();
    }
  }

  Future<bool> _confirmPermanent(String title, String message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Delete',
              style: TextStyle(color: Theme.of(ctx).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    return confirmed == true && mounted;
  }

  Future<void> _deletePermanently(DeletedBook book) async {
    if (!await _confirmPermanent('Delete Permanently?',
        '${book.title} and its sessions will be gone for good.')) {
      return;
    }
    setState(() => _books!.remove(book));
    await _repository.deletePermanently(book.id);
  }

  Future<void> _deleteAllPermanently() async {
    final count = _books!.length;
    if (!await _confirmPermanent(
        'Delete All Permanently?',
        count == 1
            ? 'This book and its sessions will be gone for good.'
            : 'These $count books and their sessions will be gone for good.')) {
      return;
    }
    setState(() => _books = []);
    await _repository.deleteAllPermanently();
  }

  @override
  Widget build(BuildContext context) {
    final books = _books;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: GutteredAppBar(
        child: AppBar(
        title: const Text('Recently Deleted'),
        actions: [
          if (books != null && books.isNotEmpty) ...[
            TextButton(
              onPressed: _restoreAll,
              child: const Text('Restore All'),
            ),
            IconButton(
              icon: const Icon(Icons.delete_forever),
              tooltip: 'Delete all permanently',
              onPressed: _deleteAllPermanently,
            ),
          ],
        ],
      ),
      ),
      body: PageFrame(
        child: books == null
          ? const Center(child: CircularProgressIndicator())
          : books.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_delete,
                            size: 64, color: colors.onSurfaceVariant),
                        const SizedBox(height: 16),
                        Text(
                          'Books you delete stay here for 30 days.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: EdgeInsets.only(
                      top: 8,
                      bottom: 8 + MediaQuery.paddingOf(context).bottom),
                  itemCount: books.length,
                  itemBuilder: (context, i) => _row(context, books[i]),
              ),
                ),
    );
  }

  Widget _row(BuildContext context, DeletedBook book) {
    final theme = Theme.of(context);
    final days = book.daysLeft(DateTime.now());
    final cover = book.coverPath;
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      child: Row(
        children: [
          SizedBox(
            width: _coverWidth,
            height: _coverWidth / CoverShape.aspectRatio(CoverShape.portrait),
            child: Center(
              child: cover == null
                  ? Icon(Icons.book,
                      color: theme.colorScheme.onSurfaceVariant)
                  : BookCover(
                      path: cover,
                      semanticLabel: null,
                      shape: book.coverShape,
                      width: _coverWidth,
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium),
                if (book.author.isNotEmpty)
                  Text(book.author,
                      maxLines: linesOf(context),
                      overflow: TextOverflow.ellipsis,
                      style: muted),
                Text('$days ${days == 1 ? 'day' : 'days'} left', style: muted),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _restore(book),
            child: const Text('Restore'),
          ),
          IconButton(
            icon: const Icon(Icons.delete_forever),
            tooltip: 'Delete permanently',
            onPressed: () => _deletePermanently(book),
          ),
        ],
      ),
    );
  }
}
