import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path/path.dart' as p;
import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/series_repository.dart';
import 'package:read_stats/data/repositories/tag_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/data/services/open_library_update_service.dart';
import 'package:read_stats/data/utils/money.dart';
import 'package:read_stats/data/utils/series_title.dart';
import 'package:read_stats/ui/pages/book/book_tag_editor_page.dart';
import 'package:read_stats/ui/pages/book/open_library_update_page.dart';
import 'package:read_stats/ui/pages/book/widgets/added_date_line.dart';
import 'package:read_stats/ui/pages/book/widgets/audiobook_fields.dart';
import 'package:read_stats/ui/pages/book/widgets/book_cover_controller.dart';
import 'package:read_stats/ui/pages/book/widgets/book_cover_picker.dart';
import 'package:read_stats/ui/pages/book/widgets/book_form_fields.dart';
import 'package:read_stats/ui/pages/book/widgets/book_tags_field.dart';
import 'package:read_stats/ui/pages/book/widgets/duplicate_book_dialog.dart';
import 'package:read_stats/ui/pages/book/widgets/edition_row.dart';
import 'package:read_stats/ui/pages/book/widgets/field_fill_notes.dart';
import 'package:read_stats/ui/pages/book/widgets/first_published_field.dart';
import 'package:read_stats/ui/pages/book/widgets/form_date_field.dart';
import 'package:read_stats/ui/pages/book/widgets/isbn_field.dart';
import 'package:read_stats/ui/pages/book/widgets/price_paid_fields.dart';
import 'package:read_stats/ui/pages/book/widgets/print_length_fields.dart';
import 'package:read_stats/ui/pages/book/widgets/rating_favorite_row.dart';
import 'package:read_stats/ui/pages/book/widgets/series_fields.dart';
import 'package:read_stats/ui/pages/book/widgets/title_case_field.dart';
import 'package:read_stats/ui/pages/book_search/edition_picker_page.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/app_theme.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

class BookFormPage extends StatefulWidget {
  final Map<String, dynamic>? book;
  final BookSearchResult? searchResult;
  final Function(Map<String, dynamic>) onSave;
  final SettingsViewModel settingsViewModel;
  final bool isEditing;

  // ── Return-only mode (used by batch scan) ──────────────────────────────────
  // When [onSubmitData] is set, the form persists nothing: Save assembles the
  // book data and hands it back (with any chosen cover file and tag ids) so the
  // caller can save it later. [initialData]/[initialTagIds] prefill the fields.
  final Map<String, dynamic>? initialData;
  final Set<int>? initialTagIds;
  final void Function(
    Map<String, dynamic> data,
    File? coverFile,
    List<int> tagIds,
  )?
  onSubmitData;

  /// With [coverSettled], the cover the form opens with: the caller already
  /// holds the book's cover (or knows it has none), so [searchResult]'s is
  /// not downloaded over it. Batch scan re-opens the form for a queued book
  /// this way, so a cover chosen there survives a second visit.
  final File? initialCover;
  final bool coverSettled;

  /// Prefills the series fields of a new book — adding one for a series gap.
  final String? initialSeriesName;
  final double? initialSeriesPosition;

  /// Prefills the ISBN of a new book — one the scanner read but Open
  /// Library doesn't have.
  final String? initialIsbn;

  /// How a new book counts in analytics: `form`, or `scan` when the scanner
  /// opened this form.
  final String addMethod;

  const BookFormPage({
    super.key,
    this.book,
    this.searchResult,
    required this.onSave,
    required this.settingsViewModel,
    this.initialData,
    this.initialTagIds,
    this.onSubmitData,
    this.initialCover,
    this.coverSettled = false,
    this.initialSeriesName,
    this.initialSeriesPosition,
    this.initialIsbn,
    this.addMethod = 'form',
  }) : isEditing = book != null;

  bool get isReturnMode => onSubmitData != null;

  @override
  State<BookFormPage> createState() => _BookFormPageState();
}

class _BookFormPageState extends State<BookFormPage> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _authorController = TextEditingController();
  final TextEditingController _wordCountController = TextEditingController();
  final TextEditingController _pageCountController = TextEditingController();
  final TextEditingController _ratingController = TextEditingController();
  final TextEditingController _isbnController = TextEditingController();
  final TextEditingController _userReviewController = TextEditingController();
  final TextEditingController _durationHoursController =
      TextEditingController();
  final TextEditingController _durationMinutesController =
      TextEditingController();
  final TextEditingController _narratorController = TextEditingController();
  final TextEditingController _pricePaidController = TextEditingController();
  final TextEditingController _seriesController = TextEditingController();
  final TextEditingController _seriesPositionController =
      TextEditingController();
  final TextEditingController _firstPublishedController =
      TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  /// The edition's language, a MARC code ("eng"); null when not known.
  String? _language;

  /// The language before an edition set it, so its note can undo.
  ({String? before, String filled})? _languageFill;

  /// Counts description lookups, so a slow one can't land over a newer one.
  int _descriptionRequest = 0;
  final FocusNode _seriesFocus = FocusNode();
  List<String> _seriesNames = const [];
  final DateTime _dateToday = DateTime.now();
  double? _rating;
  bool _isFavorite = false;
  int _shelfId = Shelf.wantToRead;
  List<Map<String, dynamic>> _shelves = [];
  int _selectedBookType = 0;
  DateTime? _dateStarted;
  DateTime? _datePurchased;
  DateTime? _dateFinished;
  late bool _useStarRating;
  Set<int> _selectedTagIds = {};
  bool _titleTitleCaseEnabled = true;
  bool _authorTitleCaseEnabled = true;
  /// The cover: what will be saved, and getting a new one.
  late final BookCoverController _cover = BookCoverController(
    bookId: widget.isEditing ? widget.book!['id'] as int? : null,
    isSaving: () => _isSaving,
  )..addListener(_onCoverChanged);
  bool _isSaving = false;

  /// What picking an edition added or replaced, for the notes under fields.
  final _fills = FieldFills();

  /// The format an edition replaced (form indexes), while it's still the
  /// edition's: the dropdown's note and Undo.
  ({int before, int filled})? _formatFill;

  // Counts author lookups, so only the latest edition's answer lands.
  int _authorRequest = 0;

  /// The Open Library work this book is, which is what lists its editions.
  String? _workKey;

  /// The edition the book is: picked, found by its ISBN, or saved before
  /// (then known only by its key and ISBN). Its key is saved with the book;
  /// typing another ISBN clears it, since that's another edition.
  BookEdition? _edition;

  /// The edition before the first pick in this visit, which undoing the
  /// ISBN goes back to along with it.
  BookEdition? _editionBeforePick;
  // What Open Library last put in the series fields, so a later lookup may
  // replace it but never what the reader typed; and a count so a slow
  // lookup can't land over a newer one.
  String? _filledSeriesName;
  String? _filledSeriesPosition;
  int _seriesRequest = 0;

  late final _yearFill = FirstPublishedFiller(_firstPublishedController);

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen(widget.isEditing ? 'book_edit' : 'book_add');
    _useStarRating =
        widget.settingsViewModel.defaultRatingStyleNotifier.value == 0;
    _selectedBookType =
        widget.settingsViewModel.defaultBookTypeNotifier.value - 1;
    _loadShelves();
    SeriesRepository().names().then((names) {
      if (mounted) setState(() => _seriesNames = names);
    });

    _workKey = widget.isEditing
        ? widget.book!['open_library_key'] as String?
        : widget.searchResult?.workKey;
    if (widget.searchResult != null) {
      _prefillFromSearchResult(widget.searchResult!);
    }
    if (widget.coverSettled) _cover.file = widget.initialCover;
    if (widget.initialIsbn != null && !widget.isEditing) {
      _isbnController.text = widget.initialIsbn!;
    }

    if (widget.initialSeriesName != null) {
      _seriesController.text = widget.initialSeriesName!;
      _seriesPositionController.text =
          _formatSeriesPosition(widget.initialSeriesPosition);
    }

    if (widget.isReturnMode && widget.initialData != null) {
      // Override the search-result prefill with the queued item's current
      // values so edits round-trip.
      final d = widget.initialData!;
      _titleController.text = d['title'] ?? _titleController.text;
      _authorController.text = d['author'] ?? _authorController.text;
      if (d['page_count'] != null) {
        _pageCountController.text = d['page_count'].toString();
      }
      _isbnController.text = d['isbn'] ?? _isbnController.text;
      _rating = (d['rating'] as num?)?.toDouble();
      _ratingController.text = _rating?.toStringAsFixed(2) ?? '';
      _shelfId = (d['shelf_id'] as int?) ?? Shelf.wantToRead;
      _isFavorite = d['is_favorite'] == 1;
      _selectedBookType = ((d['book_type_id'] as int?) ?? 1) - 1;
      _narratorController.text = d['narrator'] ?? _narratorController.text;
      _pricePaidController.text = Money.forField(d['price_paid'] as num?);
      _datePurchased =
          DateTime.tryParse(d['date_purchased']?.toString() ?? '');
      _seriesController.text = d['series_name'] ?? '';
      _seriesPositionController.text = _formatSeriesPosition(d['series_position']);
      if (d['first_published'] case final int year) {
        _firstPublishedController.text = '$year';
      }
      if (d['description'] case final String text) {
        _descriptionController.text = text;
      }
      if (d['language'] case final String code) _language = code;
      _selectedTagIds = {...?widget.initialTagIds};
      final shape = d['cover_shape'] as int?;
      if (shape != null) {
        _cover.shape = shape;
        _cover.shapeChosen = true;
      }
      // The edition an earlier edit chose, else the lookup's — but only
      // while the ISBN is still that edition's, or the two would disagree.
      _edition = _keptEdition(d) ?? _edition;
      if (_edition?.isbns.isNotEmpty == true &&
          !_edition!.hasIsbn(_isbnController.text.trim())) {
        _edition = null;
      }
    }

    if (widget.isEditing) {
      _titleController.text = widget.book!['title'];
      _authorController.text = widget.book!['author'];
      _edition = _keptEdition(widget.book!);
      final editWordCount = widget.book!['word_count'] as int?;
      final editPageCount = widget.book!['page_count'] as int?;
      if (editWordCount != null && editWordCount > 0) {
        _wordCountController.text = editWordCount.toString();
      }
      if (editPageCount != null && editPageCount > 0) {
        _pageCountController.text = editPageCount.toString();
      }
      _rating = widget.book!['rating']?.toDouble();
      _ratingController.text = _rating?.toStringAsFixed(2) ?? '';
      _shelfId = (widget.book!['shelf_id'] as int?) ?? 1;
      _isFavorite = widget.book!['is_favorite'] == 1;
      _selectedBookType = widget.book!['book_type_id'] - 1;
      final editDuration = widget.book!['duration_minutes'] as int?;
      if (editDuration != null && editDuration > 0) {
        _durationHoursController.text = (editDuration ~/ 60).toString();
        _durationMinutesController.text = (editDuration % 60).toString();
      }
      _narratorController.text = widget.book!['narrator'] ?? '';
      _pricePaidController.text =
          Money.forField(widget.book!['price_paid'] as num?);
      _datePurchased = DateTime.tryParse(
          widget.book!['date_purchased']?.toString() ?? '');
      _seriesController.text = widget.book!['series_name'] ?? '';
      _seriesPositionController.text =
          _formatSeriesPosition(widget.book!['series_position']);
      _firstPublishedController.text =
          widget.book!['first_published']?.toString() ?? '';
      _descriptionController.text = widget.book!['description'] ?? '';
      _language = widget.book!['language'] as String?;
      _isbnController.text = widget.book!['isbn'] ?? '';
      _userReviewController.text = widget.book!['user_review'] ?? '';
      _dateStarted = widget.book!['date_started'] != null
          ? DateTime.parse(widget.book!['date_started'])
          : null;
      _dateFinished = widget.book!['date_finished'] != null
          ? DateTime.parse(widget.book!['date_finished'])
          : null;
      _loadExistingTags();
      if (widget.book!['cover_path'] != null) {
        _cover.file = File(widget.book!['cover_path'] as String);
      }
      _cover.shape = (widget.book!['cover_shape'] as int?) ??
          CoverShape.portrait;
    }
    _shapeFollowsFormat();
  }

  /// Gives a new book the cover shape its format usually has; see
  /// [BookCoverController.followFormat].
  void _shapeFollowsFormat() =>
      _cover.followFormat(_selectedBookType + 1, editing: widget.isEditing);

  void _onCoverChanged() {
    if (mounted) setState(() {});
  }

  /// What the online cover search starts from: the title and author.
  String get _coverQuery => [
    _titleController.text.trim(),
    _authorController.text.trim(),
  ].where((s) => s.isNotEmpty).join(' ');

  Future<void> _loadShelves() async {
    final shelves = await BookRepository().getShelves();
    if (mounted) {
      setState(() {
        _shelves = shelves;
        // Guard: if current shelfId isn't in the loaded list, fall back to first
        if (_shelves.isNotEmpty && !_shelves.any((s) => s['id'] == _shelfId)) {
          _shelfId = Shelf.wantToRead;
        }
      });
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    _wordCountController.dispose();
    _pageCountController.dispose();
    _ratingController.dispose();
    _isbnController.dispose();
    _userReviewController.dispose();
    _durationHoursController.dispose();
    _durationMinutesController.dispose();
    _narratorController.dispose();
    _pricePaidController.dispose();
    _seriesController.dispose();
    _seriesPositionController.dispose();
    _yearFill.reset(); // A lookup still out lands nowhere.
    _firstPublishedController.dispose();
    _descriptionController.dispose();
    _seriesFocus.dispose();
    _cover.dispose();
    super.dispose();
  }

  /// The edition saved in book data [d], from what was kept of it — enough
  /// for the Edition row's summary. Null when none was.
  static BookEdition? _keptEdition(Map<String, dynamic> d) {
    final key = d['open_library_edition_key'] as String?;
    if (key == null || key.isEmpty) return null;
    final isbn = (d['isbn'] as String? ?? '').trim();
    final year = d['edition_year'] as int?;
    return BookEdition(
      key: key,
      title: '',
      publisher: d['edition_publisher'] as String?,
      publishDate: year?.toString(),
      isbns: [if (isbn.isNotEmpty) isbn],
    );
  }

  static String _formatSeriesPosition(dynamic value) {
    final position = (value as num?)?.toDouble();
    return position == null ? '' : SeriesTitle.formatPosition(position);
  }

  void _saveBook() async {
    // Saving awaits cover downloads/file writes, so a quick second tap would
    // run a second save and pop the route twice — leaving a black screen.
    if (_isSaving) return;
    _isSaving = true;

    String title = _titleController.text.trim();
    String author = _authorController.text.trim();
    final bool savingAsAudiobook = _selectedBookType == 3;
    final int? wordCount = savingAsAudiobook
        ? null
        : int.tryParse(_wordCountController.text);
    final int? pageCount = savingAsAudiobook
        ? null
        : int.tryParse(_pageCountController.text);

    if (title.isEmpty || author.isEmpty) {
      _isSaving = false;
      return;
    }

    final bookRepository = BookRepository();
    // Return mode never touches the DB, so skip the duplicate lookup/dialog —
    // the batch review list handles duplicate flagging itself.
    final bookExists = widget.isReturnMode
        ? false
        : await bookRepository.doesBookExist(
            title,
            author,
            excludeId: widget.isEditing ? widget.book!['id'] : null,
          );

    if (!mounted) return;
    if (bookExists && !widget.isEditing && !await confirmDuplicateBook(context)) {
      _isSaving = false;
      return;
    }

    // A number without a series means nothing, so it goes with the name.
    final seriesName = _seriesController.text.trim();
    final int? seriesId = seriesName.isEmpty
        ? null
        : await SeriesRepository().idFor(seriesName);
    final double? seriesPosition = seriesName.isEmpty
        ? null
        : double.tryParse(_seriesPositionController.text.trim());

    final bookData = {
      if (widget.isEditing && widget.book!['id'] != null)
        "id": widget.book!['id'],
      "series_id": seriesId,
      "series_position": seriesPosition,
      // Its place in the story is the Series page's to set; it stays while
      // the book stays in the same series.
      "series_timeline":
          widget.isEditing && seriesId == widget.book!['series_id']
              ? widget.book!['series_timeline']
              : null,
      "first_published": FirstPublishedField.yearOf(_firstPublishedController),
      // Carried for return mode (batch scan), which re-opens the form from
      // this map; the database ignores it.
      if (widget.isReturnMode && seriesName.isNotEmpty)
        "series_name": seriesName,
      "title": title,
      "author": author,
      "word_count": wordCount,
      "page_count": pageCount,
      "rating": _rating?.toDouble(),
      "is_favorite": _isFavorite ? 1 : 0,
      "shelf_id": _shelfId,
      "book_type_id": _selectedBookType + 1,
      "date_started": _dateStarted?.toIso8601String(),
      // Only ever what the reader entered. Shelving a book as Finished used to
      // stamp today's date when the field was empty, which guessed at a date
      // the reader may not know and made clearing the field impossible — it
      // came back as today on the next save.
      "date_finished": _dateFinished?.toIso8601String(),
      "date_added": widget.isEditing
          ? widget.book!['date_added']
          : DateTime.now().toIso8601String(),
      "isbn": _isbnController.text.trim().isEmpty
          ? null
          : _isbnController.text.replaceAll(RegExp(r'[\s-]'), ''),
      "duration_minutes": () {
        if (!savingAsAudiobook) return null;
        final h = int.tryParse(_durationHoursController.text) ?? 0;
        final m = int.tryParse(_durationMinutesController.text) ?? 0;
        final total = h * 60 + m;
        return total > 0 ? total : null;
      }(),
      // Written whatever the format. The field is only shown for audiobooks,
      // but a narrator already entered survives a switch to another format —
      // switching back shouldn't mean typing the name again.
      "narrator": _narratorController.text.trim().isEmpty
          ? null
          : _narratorController.text.trim(),
      // Written whether or not the field is showing, like the narrator:
      // turning spending off hides it, and a save made meanwhile must not
      // wipe what was entered.
      "price_paid": Money.parse(_pricePaidController.text),
      "date_purchased": _datePurchased?.toIso8601String(),
      "user_review": _userReviewController.text.trim().isEmpty
          ? null
          : _userReviewController.text.trim(),
      // Filename only. The form receives a resolved absolute path for display;
      // writing that back would break after an iOS app update changes the
      // sandbox UUID.
      "cover_path": widget.isEditing && widget.book!['cover_path'] != null
          ? p.basename(widget.book!['cover_path'] as String)
          : null,
      "cover_shape": _cover.shape,
      "open_library_key": _workKey,
      // The edition is kept whenever it's known; its publisher and year only
      // where Open Library has them.
      "open_library_edition_key": _edition?.key,
      "edition_publisher": _edition?.publisher,
      "edition_year": _edition?.year,
      "description": _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      "language": _language,
    };

    // A cover picked from search or a URL may still be downloading — wait for
    // it here rather than silently saving the book without its image. If it
    // never arrives the book keeps the cover on screen, and the reader is
    // told the new one was lost.
    final coverLoad = _cover.pendingLoad;
    final lostCover = coverLoad != null && !await coverLoad;
    final File? coverFile = _cover.file;

    // Return mode: hand the assembled data back and let the caller persist.
    if (widget.isReturnMode) {
      widget.onSubmitData!(bookData, coverFile, _selectedTagIds.toList());
      if (lostCover) {
        AppSnackbar.show("The cover couldn't be downloaded", isError: true);
      }
      if (mounted) Navigator.pop(context);
      return;
    }

    try {
      if (widget.isEditing && widget.book!['id'] != null) {
        final bookId = widget.book!['id'] as int;
        await bookRepository.updateBook(Book.fromMap(bookData));

        final tagRepo = TagRepository();
        final currentTags = await tagRepo.getTagsForBook(bookId);
        final currentTagIds = currentTags.map((t) => t.id!).toSet();

        for (final tagId in _selectedTagIds) {
          if (!currentTagIds.contains(tagId)) {
            await tagRepo.addTagToBook(bookId, tagId);
          }
        }

        for (final tagId in currentTagIds) {
          if (!_selectedTagIds.contains(tagId)) {
            await tagRepo.removeTagFromBook(bookId, tagId);
          }
        }

        if (_cover.changed) {
          if (coverFile != null) {
            // The original first: re-cropping a cover that had none uses
            // the saved cover itself as the original, and saving the new
            // crop overwrites that file.
            await _cover.persistOriginal(bookId);
            final newPath = await CoverService.saveFromPath(
              bookId,
              coverFile.path,
            );
            await bookRepository.updateCoverPath(bookId, newPath);
          } else if (_cover.removed) {
            await CoverService.deleteByPath(
              widget.book!['cover_path'] as String?,
            );
            await CoverService.delete(bookId);
            await bookRepository.updateCoverPath(bookId, null);
          }
          // Otherwise a replacement failed to download — keep the old cover.
        }
      } else {
        final newBookId = await bookRepository.addBook(Book.fromMap(bookData));

        if (_selectedTagIds.isNotEmpty) {
          final tagRepo = TagRepository();
          for (final tagId in _selectedTagIds) {
            await tagRepo.addTagToBook(newBookId, tagId);
          }
        }

        if (coverFile != null) {
          await _cover.persistOriginal(newBookId);
          final newPath = await CoverService.saveFromPath(
            newBookId,
            coverFile.path,
          );
          await bookRepository.updateCoverPath(newBookId, newPath);
        }
      }

      final wasFinished =
          widget.isEditing && widget.book!['shelf_id'] == Shelf.finished;
      // A new book, including a duplicate (which opens prefilled, so
      // isEditing, but without an id).
      if (widget.book?['id'] == null) {
        AnalyticsService.instance
            .bookAdded(method: widget.addMethod, bookTypeId: _selectedBookType + 1);
      }
      if (_shelfId == Shelf.finished && !wasFinished) {
        AnalyticsService.instance.bookFinished(bookTypeId: _selectedBookType + 1);
      }

      widget.onSave(bookData);
      _handleSaveSuccess(lostCover: lostCover);

      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      debugPrint('Error saving book: $e');
      _isSaving = false;
    }
  }

  Future<void> _loadExistingTags() async {
    try {
      if (widget.book!['id'] != null) {
        final tags = await TagRepository().getTagsForBook(widget.book!['id']);
        setState(() {
          _selectedTagIds = tags.map((tag) => tag.id!).toSet();
        });
      }
    } catch (e) {
      debugPrint('Error loading tags: $e');
    }
  }

  void _handleSaveSuccess({bool lostCover = false}) {
    if (lostCover) {
      AppSnackbar.show(
        widget.isEditing
            ? "Book updated, but the new cover couldn't be downloaded"
            : "Book added, but its cover couldn't be downloaded",
        isError: true,
      );
    } else {
      AppSnackbar.show(
        widget.isEditing
            ? 'Book updated successfully!'
            : 'Book added successfully!',
      );
    }
    if (!widget.isEditing) {
      _clearFormInputs();
    }
  }

  void _clearFormInputs() {
    _titleController.clear();
    _authorController.clear();
    _ratingController.clear();
    _wordCountController.clear();
    _pageCountController.clear();
    _isbnController.clear();
    _userReviewController.clear();
    _narratorController.clear();
    _pricePaidController.clear();
    _seriesController.clear();
    _seriesPositionController.clear();
    _firstPublishedController.clear();
    _seriesRequest++;
    _descriptionController.clear();
    _descriptionRequest++;
    _language = null;
    _languageFill = null;
    _yearFill.reset();
    _authorRequest++;
    _filledSeriesName = null;
    _filledSeriesPosition = null;
    _fills.clear();
    _formatFill = null;
    _cover.replacedFrom = null;
    setState(() {
      _datePurchased = null;
      // No rating, not a rating of 0 stars — the next book hasn't been
      // rated yet.
      _rating = null;
      _isFavorite = false;
      _shelfId = Shelf.wantToRead;
      _durationHoursController.clear();
      _durationMinutesController.clear();
      _selectedBookType =
          widget.settingsViewModel.defaultBookTypeNotifier.value - 1;
      _dateStarted = null;
      _dateFinished = null;
    });
  }

  void _prefillFromSearchResult(BookSearchResult result) {
    _titleController.text = result.title;
    _authorController.text = result.author;
    if (result.pageCount != null) {
      _pageCountController.text = result.pageCount.toString();
    }
    if (result.isbn != null) _isbnController.text = result.isbn!;
    _yearFill.guess(result.firstPublishYear);
    _edition = result.edition;
    final type = result.edition?.bookTypeId;
    if (type != null) _selectedBookType = type - 1;
    _fillAudio(result.edition);
    _fillLanguage(result.edition?.language);
    _fillSeries(result.edition, result.workKey);
    _fillDescription(result.edition, result.workKey);
    _yearFill.fetch(result.workKey);
    final cover = result.coverUrl ?? result.thumbnailUrl;
    if (cover != null && !widget.coverSettled) _cover.loadFromUrl(cover);
  }

  /// Fills in the series and number where Open Library knows them, spelled
  /// the way the reader already has that series so it joins theirs rather
  /// than starting a second one. Never replaces what the reader typed — only
  /// what an earlier lookup filled in, as when another edition is picked.
  /// With [track], the fields note what changed (see [_put]).
  Future<void> _fillSeries(
    BookEdition? edition,
    String? workKey, {
    bool track = false,
  }) async {
    final request = ++_seriesRequest;
    final found =
        await BookSearchService.seriesFor(edition: edition, workKey: workKey);
    if (found == null || !mounted || request != _seriesRequest) return;
    final name =
        await SeriesRepository().existingName(found.name) ??
            found.name;
    if (!mounted || request != _seriesRequest) return;

    final typedName = _seriesController.text.trim();
    final ownName = typedName.isNotEmpty && typedName != _filledSeriesName;
    // The reader named a different series: theirs stands, number and all.
    if (ownName &&
        SeriesTitle.matchKey(typedName) != SeriesTitle.matchKey(name)) {
      return;
    }
    final typedPosition = _seriesPositionController.text.trim();
    final ownPosition =
        typedPosition.isNotEmpty && typedPosition != _filledSeriesPosition;
    final position = found.position == null
        ? ''
        : SeriesTitle.formatPosition(found.position!);

    setState(() {
      if (!ownName) {
        _put('Series', _seriesController, name, track);
        _filledSeriesName = name;
      }
      if (!ownPosition) {
        _put('Number', _seriesPositionController, position, track);
        _filledSeriesPosition = position;
      }
    });
  }

  /// Fills in an audiobook's length and narrator from its edition, where
  /// Open Library has them. The fields only show for an audiobook.
  void _fillAudio(BookEdition? edition, {bool track = false}) {
    final minutes = edition?.durationMinutes;
    if (minutes != null) {
      final values = ['${minutes ~/ 60}', '${minutes % 60}'];
      if (track) {
        _fillLength(minutes);
      } else {
        _durationHoursController.text = values[0];
        _durationMinutesController.text = values[1];
      }
    }
    final narrator = edition?.narrator;
    if (narrator != null) _put('Narrator', _narratorController, narrator, track);
  }

  /// Fills in what the book is about once Open Library says (see
  /// [BookSearchService.descriptionFor]). With [track] — an edition the
  /// reader picked — it replaces what's there and notes it, undoably, like
  /// the other fields; otherwise it only fills an empty field.
  Future<void> _fillDescription(
    BookEdition? edition,
    String? workKey, {
    bool track = false,
  }) async {
    final request = ++_descriptionRequest;
    final text = await BookSearchService.descriptionFor(
      edition: edition,
      workKey: workKey,
    );
    if (text == null || !mounted || request != _descriptionRequest) return;
    setState(() {
      if (track) {
        _fillDescriptionText(text);
      } else if (_descriptionController.text.trim().isEmpty) {
        _descriptionController.text = text;
      }
    });
  }

  /// Puts [text] in the description, noting what it replaced.
  void _fillDescriptionText(String text) => _fills.fill(
    'Description',
    [_descriptionController],
    [text],
    // The whole old text would bury the note.
    show: (v) {
      final old = v.first.trim().replaceAll(RegExp(r'\s+'), ' ');
      return old.length <= 40 ? old : '${old.substring(0, 40)}…';
    },
  );

  /// Puts an audiobook's length in its two fields, noting what it replaced.
  void _fillLength(int minutes) => _fills.fill(
    'Length',
    [_durationHoursController, _durationMinutesController],
    ['${minutes ~/ 60}', '${minutes % 60}'],
    show: (v) => [
      if (v[0].trim().isNotEmpty) '${v[0].trim()} h',
      if (v[1].trim().isNotEmpty) '${v[1].trim()} min',
    ].join(' '),
  );

  /// Sets the language to an edition's. With [track] it replaces the
  /// reader's and remembers theirs from before the first edition, so Undo
  /// can put it back (like [_fillFormat]); otherwise it only fills a gap.
  void _fillLanguage(String? code, {bool track = false}) {
    if (code == null || code == _language) return;
    if (!track) {
      _language ??= code;
      return;
    }
    final fill = _languageFill;
    final before =
        fill != null && fill.filled == _language ? fill.before : _language;
    _language = code;
    _languageFill = before == code ? null : (before: before, filled: code);
  }

  /// Sets a field from Open Library. With [track] — an edition the reader
  /// picked — the field notes whether it was added or replaced, and a
  /// replaced value can be put back.
  void _put(String label, TextEditingController c, String value, bool track) {
    if (track) {
      _fills.fill(label, [c], [value]);
    } else {
      c.text = value;
    }
  }

  /// Fills in the author of the picked edition's work, once Open Library
  /// says who it is. A later pick supersedes an answer still on its way.
  Future<void> _fillAuthor(String? workKey) async {
    final request = ++_authorRequest;
    final author = await BookSearchService.authorFor(workKey);
    if (author == null || !mounted || request != _authorRequest) return;
    setState(() => _put('Author', _authorController, author, true));
  }

  /// Sets the format to an edition's (a form index), remembering the
  /// reader's own from before the first edition so Undo can put it back.
  void _fillFormat(int index) {
    final fill = _formatFill;
    final before = fill != null && fill.filled == _selectedBookType
        ? fill.before
        : _selectedBookType;
    _selectedBookType = index;
    _formatFill = before == index ? null : (before: before, filled: index);
  }

  /// The note under a field an edition changed.
  Widget _note(TextEditingController c, {VoidCallback? onUndo}) => FillNote(
    fills: _fills,
    controller: c,
    onUndo: () => setState(() => onUndo?.call()),
  );

  Future<void> _chooseEdition() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final choice = await Navigator.of(context).push<EditionChoice>(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => EditionPickerPage(
          workKey: _workKey,
          isbn: _isbnController.text,
          title: _titleController.text,
          author: _authorController.text,
        ),
      ),
    );
    final edition = choice?.edition;
    if (edition == null || !mounted) return;
    _applyEdition(edition, choice!.workKey);
  }

  /// The form's fields in a book row's shape, for the update page to set
  /// against Open Library.
  Map<String, dynamic> get _fieldsAsRow {
    final hours = int.tryParse(_durationHoursController.text.trim()) ?? 0;
    final minutes = int.tryParse(_durationMinutesController.text.trim()) ?? 0;
    final length = hours * 60 + minutes;
    return {
      'title': _titleController.text,
      'author': _authorController.text,
      'series_name': _seriesController.text,
      'series_position': double.tryParse(_seriesPositionController.text.trim()),
      'first_published': FirstPublishedField.yearOf(_firstPublishedController),
      'description': _descriptionController.text,
      'book_type_id': _selectedBookType + 1,
      'page_count': int.tryParse(_pageCountController.text.trim()),
      'duration_minutes': length > 0 ? length : null,
      'narrator': _narratorController.text,
      'isbn': _isbnController.text,
      'language': _language,
      'edition_publisher': _edition?.publisher,
      'edition_year': _edition?.year,
      'open_library_key': _workKey,
      'open_library_edition_key': _edition?.key,
    };
  }

  /// Opens the "Update from Open Library" page and fills the form with what
  /// the reader chooses there.
  Future<void> _updateFromOpenLibrary() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final choice = await openOpenLibraryUpdate(
      context: context,
      book: _fieldsAsRow,
      coverPath: _cover.file?.path,
      coverShape: _cover.shape,
    );
    if (choice == null || choice.chosen.isEmpty || !mounted) return;
    _applyUpdate(choice);
    AnalyticsService.instance.openLibraryUpdated(
      source: 'edit_form',
      changes: choice.chosen.length,
    );
  }

  /// Puts the changes the reader chose into the form, each field noting
  /// what it replaced with Undo, as picking an edition does. Nothing is kept
  /// until Save.
  void _applyUpdate(OpenLibraryUpdateChoice choice) {
    final update = choice.update;
    final chosen = {for (final c in choice.chosen) c.detail: c};
    // Lookups still out from an earlier pick would land over these.
    _seriesRequest++;
    _descriptionRequest++;
    _authorRequest++;
    _yearFill.reset();
    setState(() {
      _workKey = update.workKey ?? _workKey;
      if (update.edition case final found?) {
        if (_fills.of(_isbnController) == null) _editionBeforePick = _edition;
        // Linked to the edition looked up, keeping the reader's publisher
        // and year unless they took Open Library's.
        final year =
            chosen[BookDetail.editionYear]?.value as int? ?? _edition?.year;
        _edition = BookEdition(
          key: found.key,
          title: found.title,
          publisher: chosen[BookDetail.publisher]?.value as String? ??
              _edition?.publisher,
          publishDate: year?.toString(),
          format: found.format,
          isbns: found.isbns,
          coverId: found.coverId,
          language: found.language,
        );
      }
      for (final change in choice.chosen) {
        final value = change.value;
        switch (change.detail) {
          case BookDetail.title:
            _put('Title', _titleController, value as String, true);
          case BookDetail.author:
            _put('Author', _authorController, value as String, true);
          case BookDetail.series:
            final series = value as ({String name, double? position});
            _put('Series', _seriesController, series.name, true);
            _put(
              'Number',
              _seriesPositionController,
              series.position == null
                  ? ''
                  : SeriesTitle.formatPosition(series.position!),
              true,
            );
          case BookDetail.firstPublished:
            _put('First published', _firstPublishedController, '$value', true);
          case BookDetail.description:
            _fillDescriptionText(value as String);
          case BookDetail.format:
            _fillFormat((value as int) - 1);
          case BookDetail.pages:
            _put('Pages', _pageCountController, '$value', true);
          case BookDetail.length:
            _fillLength(value as int);
          case BookDetail.narrator:
            _put('Narrator', _narratorController, value as String, true);
          case BookDetail.isbn:
            _put('ISBN', _isbnController, value as String, true);
          case BookDetail.language:
            _fillLanguage(value as String, track: true);
          // Set with the edition above; the cover loads below.
          case BookDetail.publisher ||
              BookDetail.editionYear ||
              BookDetail.cover:
            break;
        }
      }
    });
    if (chosen[BookDetail.cover] case final cover?) {
      _cover.loadFromUrl(cover.value as String, undoable: true);
    }
  }

  /// Makes the book the edition the reader picked: its cover, ISBN and page
  /// count, which then all describe the same copy. What the edition doesn't
  /// record is left as it is — except the ISBN, which is cleared rather than
  /// left naming another edition. The title is the edition's, without a
  /// Goodreads-style "(Series #1)" the series fields already hold; the
  /// author is the work's (see [BookSearchService.authorFor]), arriving a
  /// moment later. Each field it changes says so, and a replaced one can be
  /// put back.
  void _applyEdition(BookEdition edition, String? workKey) {
    setState(() {
      // The first pick since the ISBN was the reader's: remember what to go
      // back to.
      if (_fills.of(_isbnController) == null) _editionBeforePick = _edition;
      _edition = edition;
      _workKey = workKey ?? _workKey;
      if (edition.title.isNotEmpty) {
        final title = SeriesTitle.parse(edition.title)?.title ?? edition.title;
        _put('Title', _titleController, title, true);
      }
      // Always, even to empty: the ISBN names an edition, so another's left
      // in the field would be saved beside this one.
      _put('ISBN', _isbnController, edition.isbn ?? '', true);
      if (edition.pageCount != null) {
        _put('Pages', _pageCountController, '${edition.pageCount}', true);
      }
      _fillAudio(edition, track: true);
      _fillLanguage(edition.language, track: true);
      _fillSeries(edition, _workKey, track: true);
      _fillDescription(edition, _workKey, track: true);
      _yearFill.fetch(_workKey);
      _fillAuthor(_workKey);
      final type = edition.bookTypeId;
      if (type != null) _fillFormat(type - 1);
      if (!widget.isEditing) _shapeFollowsFormat();
    });
    final cover = edition.coverUrl;
    if (cover != null) {
      _cover.loadFromUrl(cover, undoable: true);
    } else if (_cover.file != null || _cover.loading) {
      AppSnackbar.show(
        'That edition has no cover on Open Library, so the cover is unchanged',
      );
    }
  }

  /// Fills in what's empty from the scanned [isbn]'s book.
  Future<void> _lookupByIsbn(String isbn) async {
    final BookSearchResult? result;
    try {
      result = await BookSearchService.lookupByIsbn(isbn);
    } on IsbnLookupFailed {
      if (mounted) {
        AppSnackbar.show("Couldn't reach Open Library to look up that ISBN");
      }
      return;
    }
    if (!mounted) return;
    if (result == null) {
      AppSnackbar.show('Open Library has no book with that ISBN');
      return;
    }
    if (_titleController.text.isEmpty) {
      _titleController.text = result.title;
    }
    if (_authorController.text.isEmpty) {
      _authorController.text = result.author;
    }
    if (_pageCountController.text.isEmpty && result.pageCount != null) {
      _pageCountController.text = result.pageCount.toString();
    }
    _yearFill.guess(result.firstPublishYear);
    _fillSeries(result.edition, result.workKey);
    _fillDescription(result.edition, result.workKey);
    _yearFill.fetch(result.workKey);
    final found = result.edition;
    setState(() {
      // The scanned ISBN is this edition, unless the reader has typed on.
      if (found != null && found.hasIsbn(_isbnController.text.trim())) {
        _edition = found;
        _fillLanguage(found.language);
      }
    });
    final cover = result.coverUrl ?? result.thumbnailUrl;
    if (_cover.file == null && !_cover.loading && cover != null) {
      await _cover.loadFromUrl(cover);
    }
  }

  Future<void> _selectDate(BuildContext context, bool isStartDate) async {
    final firstDate =
        isStartDate ? DateTime(1900) : _dateStarted ?? DateTime(1900);
    var initialDate = isStartDate
        ? _dateStarted ?? _dateToday
        : _dateFinished ?? _dateStarted ?? _dateToday;
    // On a reread the finish shown is the earlier read's, before this
    // read's start — outside the range, which the picker refuses.
    if (initialDate.isBefore(firstDate)) initialDate = firstDate;
    if (initialDate.isAfter(_dateToday)) initialDate = _dateToday;
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: _dateToday,
      builder: AppTheme.pickerBuilder,
    );

    if (picked != null) {
      setState(() {
        if (isStartDate) {
          _dateStarted = picked;
          // A finish before the new start can't be true — unless the book
          // is on Reading, where the finish is an earlier read's (a reread)
          // and clearing it would take that read out of its year.
          if (_shelfId != Shelf.currentlyReading &&
              _dateFinished != null &&
              _dateFinished!.isBefore(picked)) {
            _dateFinished = null;
          }
          // Auto-advance to Currently Reading only if currently on Want to Read
          if (_shelfId == Shelf.wantToRead) {
            _shelfId = Shelf.currentlyReading;
          }
        } else {
          _dateFinished = picked;
          _shelfId = Shelf.finished;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bool isAudiobook = _selectedBookType == 3;

    return Scaffold(
      appBar: GutteredAppBar(
        child: AppBar(
        title: Text(widget.isEditing ? 'Edit Book' : 'Add Book'),
        backgroundColor: theme.colorScheme.surfaceContainer,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      ),
      body: PageFrame(
        child: Column(
        children: [
          Expanded(
            child: NotificationListener<UserScrollNotification>(
              onNotification: (n) {
                if (n.direction != ScrollDirection.idle) {
                  FocusScope.of(context).unfocus();
                }
                return false;
              },
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BookCoverPicker(
                      coverFile: _cover.file,
                      coverShape: _cover.shape,
                      loading: _cover.loading,
                      onTap: _cover.picking
                          ? null
                          : () => _cover.chooseSource(context, _coverQuery),
                      onEdit: () => _cover.edit(context),
                      onRemove: _cover.remove,
                    ),
                    if (_cover.replacedFrom != null)
                      ChangeNote(
                        added: false,
                        label: 'Cover',
                        onUndo: _cover.undoReplace,
                      ),
                    const SizedBox(height: 8),
                    EditionRow(
                      edition: _edition,
                      onTap: _chooseEdition,
                      onUpdate: widget.isEditing &&
                              OpenLibraryUpdate.canCheck(_fieldsAsRow)
                          ? _updateFromOpenLibrary
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TitleCaseField(
                      controller: _titleController,
                      label: 'Title',
                      hint: 'Enter book title',
                      titleCase: _titleTitleCaseEnabled,
                      onTitleCaseChanged: (v) =>
                          setState(() => _titleTitleCaseEnabled = v),
                      onChanged: () => setState(() {}),
                    ),
                    _note(_titleController),
                    const SizedBox(height: 16),
                    TitleCaseField(
                      controller: _authorController,
                      label: 'Author',
                      hint: 'Enter author',
                      titleCase: _authorTitleCaseEnabled,
                      onTitleCaseChanged: (v) =>
                          setState(() => _authorTitleCaseEnabled = v),
                      onChanged: () => setState(() {}),
                      suggestions: BookRepository().getAuthorSuggestions,
                    ),
                    _note(_authorController),
                    const SizedBox(height: 16),
                    SeriesFields(
                      nameController: _seriesController,
                      positionController: _seriesPositionController,
                      nameFocus: _seriesFocus,
                      names: _seriesNames,
                      onNameChanged: () => setState(() {}),
                    ),
                    _note(_seriesController),
                    _note(_seriesPositionController),
                    const SizedBox(height: 16),
                    FirstPublishedField(controller: _firstPublishedController),
                    _note(_firstPublishedController),
                    const SizedBox(height: 16),
                    DescriptionField(
                      controller: _descriptionController,
                      onChanged: () => setState(() {}),
                    ),
                    _note(_descriptionController),

                    const Divider(height: 32),

                    // Book Type
                    FormatDropdown(
                      value: _selectedBookType,
                      onChanged: (v) => setState(() {
                        _selectedBookType = v;
                        _formatFill = null; // The reader's own choice now.
                        _shapeFollowsFormat();
                      }),
                    ),
                    if (_formatFill case final fill?)
                      ChangeNote(
                        added: false,
                        label: 'Format',
                        was: BookEdition.bookTypeLabels[fill.before],
                        onUndo: () => setState(() {
                          _selectedBookType = fill.before;
                          _formatFill = null;
                          _shapeFollowsFormat();
                        }),
                      ),
                    const SizedBox(height: 16),

                    // Pages and Words — hidden for audiobooks
                    if (!isAudiobook) ...[
                      PrintLengthFields(
                        pageController: _pageCountController,
                        wordController: _wordCountController,
                        onChanged: () => setState(() {}),
                        pageNote: _note(_pageCountController),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Narrator and duration — shown only for audiobooks
                    if (isAudiobook) ...[
                      AudiobookFields(
                        narratorController: _narratorController,
                        narratorSuggestions:
                            BookRepository().getNarratorSuggestions,
                        hoursController: _durationHoursController,
                        minutesController: _durationMinutesController,
                        onChanged: () => setState(() {}),
                        narratorNote: _note(_narratorController),
                        lengthNote: _note(_durationHoursController),
                      ),
                      const SizedBox(height: 16),
                    ],

                    IsbnField(
                      controller: _isbnController,
                      // Another ISBN is another edition.
                      onEdited: () => setState(() => _edition = null),
                      onScanned: (isbn) {
                        setState(() {
                          _isbnController.text = isbn;
                          _edition = null;
                        });
                        _lookupByIsbn(isbn);
                      },
                    ),
                    // Undoing the ISBN goes back to the edition it was.
                    _note(
                      _isbnController,
                      onUndo: () => _edition = _editionBeforePick,
                    ),
                    const SizedBox(height: 16),
                    LanguageDropdown(
                      value: _language,
                      onChanged: (v) => setState(() {
                        _language = v;
                        _languageFill = null; // The reader's own choice now.
                      }),
                    ),
                    if (_languageFill case final fill?)
                      ChangeNote(
                        added: fill.before == null,
                        label: 'Language',
                        was: fill.before == null
                            ? null
                            : BookEdition.languageNameOf(fill.before!),
                        onUndo: fill.before == null
                            ? null
                            : () => setState(() {
                                _language = fill.before;
                                _languageFill = null;
                              }),
                      ),

                    const Divider(height: 32),

                    // Shelf selector
                    if (_shelves.isNotEmpty) ...[
                      ShelfDropdown(
                        shelves: _shelves,
                        value: _shelfId,
                        onChanged: (v) => setState(() => _shelfId = v),
                      ),
                      const SizedBox(height: 16),
                    ],

                    ReadingDateFields(
                      started: _dateStarted,
                      finished: _dateFinished,
                      onPick: (start) => _selectDate(context, start),
                      onClear: (start) => setState(() {
                        if (start) {
                          _dateStarted = null;
                        } else {
                          _dateFinished = null;
                        }
                      }),
                    ),

                    const SizedBox(height: 16),
                    RatingFavoriteRow(
                      useStars: _useStarRating,
                      rating: _rating,
                      ratingController: _ratingController,
                      onRatingChanged: (r) => setState(() => _rating = r),
                      isFavorite: _isFavorite,
                      onFavoriteToggled: () =>
                          setState(() => _isFavorite = !_isFavorite),
                    ),
                    const SizedBox(height: 16),

                    ReviewField(
                      controller: _userReviewController,
                      onChanged: () => setState(() {}),
                    ),
                    const SizedBox(height: 16),

                    // Price paid, for readers who track their spending
                    if (widget.settingsViewModel.spendingEnabledNotifier.value)
                      PricePaidFields(
                        priceController: _pricePaidController,
                        symbol: Money.symbol(
                          widget.settingsViewModel.currencyNotifier.value,
                        ),
                        datePurchased: _datePurchased,
                        onPickDate: _selectPurchaseDate,
                        onClearDate: () =>
                            setState(() => _datePurchased = null),
                      ),

                    BookTagsField(
                      tagIds: _selectedTagIds,
                      onTap: () async {
                        final result = await showTagSelectorSheet(
                          context: context,
                          initialSelectedTagIds: _selectedTagIds,
                          tagRepository: TagRepository(),
                          settingsViewModel: widget.settingsViewModel,
                        );

                        if (result != null && mounted) {
                          setState(() {
                            _selectedTagIds = result.toSet();
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    if (widget.isEditing)
                      AddedDateLine(
                        dateAdded: widget.book?['date_added'],
                        format: widget
                            .settingsViewModel
                            .defaultDateFormatNotifier
                            .value,
                      ),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton(
                onPressed:
                    _titleController.text.trim().isEmpty ||
                        _authorController.text.trim().isEmpty
                    ? null
                    : _saveBook,
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.accentFill,
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(widget.isEditing ? 'Update Book' : 'Save Book'),
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }

  Future<void> _selectPurchaseDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _datePurchased ?? _dateToday,
      firstDate: DateTime(1900),
      lastDate: _dateToday,
      builder: AppTheme.pickerBuilder,
    );
    if (picked != null) setState(() => _datePurchased = picked);
  }

}
