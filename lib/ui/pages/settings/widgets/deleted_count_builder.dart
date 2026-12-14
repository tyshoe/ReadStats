import 'package:flutter/material.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/repositories/book_repository.dart';

/// Builds with how many books Recently Deleted holds, kept current as books
/// are deleted, restored or purged.
class DeletedCountBuilder extends StatefulWidget {
  final Widget Function(BuildContext context, int count) builder;

  const DeletedCountBuilder({super.key, required this.builder});

  @override
  State<DeletedCountBuilder> createState() => _DeletedCountBuilderState();
}

class _DeletedCountBuilderState extends State<DeletedCountBuilder> {
  int _count = 0;

  @override
  void initState() {
    super.initState();
    DatabaseHelper.deletedBooksChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    DatabaseHelper.deletedBooksChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final count = await BookRepository().deletedBookCount();
    if (mounted && count != _count) setState(() => _count = count);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _count);
}
