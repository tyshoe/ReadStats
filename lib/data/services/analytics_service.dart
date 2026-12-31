import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/domain/library_completeness.dart';
import 'package:read_stats/firebase_options.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Anonymous usage counts (Firebase Analytics) and crash reports
/// (Crashlytics), behind the reader's "Share Usage Statistics" switch.
///
/// Every event goes through a named method here, so nothing the reader typed —
/// titles, authors, notes, tags — can ever be sent: only event names, formats
/// and small counts.
///
/// Silent no-op when:
/// - Firebase isn't configured yet (`lib/firebase_options.dart` is a stub),
/// - the reader turned sharing off,
/// - it's a debug build (so emulator testing doesn't count as real use; run
///   `flutter run --profile` to see events in Firebase DebugView).
///
/// Collection is also off in the Android manifest, so nothing leaves the
/// device before [init] has read the reader's choice.
class AnalyticsService {
  AnalyticsService._();
  static final AnalyticsService instance = AnalyticsService._();

  static const _prefKey = 'shareUsageStats';
  static const _demoKey = 'libraryIsDemo';

  /// The reader's choice. On unless they turned it off.
  final ValueNotifier<bool> enabledNotifier = ValueNotifier(true);

  bool _ready = false;

  /// Whether the library is the generated demo one, kept across launches so
  /// `demo_library` can be sent even if sharing was off when it was loaded.
  bool _demoLibrary = false;

  bool get _sending => _ready && enabledNotifier.value && !kDebugMode;

  /// Whether Firebase initialised, for other services that use it.
  bool get firebaseReady => _ready;

  /// Whether the library is the generated demo one.
  bool get demoLibrary => _demoLibrary;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    enabledNotifier.value = prefs.getBool(_prefKey) ?? true;
    _demoLibrary = prefs.getBool(_demoKey) ?? false;
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('Analytics disabled: $e');
      return;
    }
    _ready = true;

    if (!kDebugMode) {
      // Crashlytics skips these on its own while collection is off.
      FlutterError.onError =
          FirebaseCrashlytics.instance.recordFlutterFatalError;
      PlatformDispatcher.instance.onError = (error, stack) {
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        return true;
      };
    }
    await _applyCollection();
  }

  Future<void> setEnabled(bool enabled) async {
    enabledNotifier.value = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey, enabled);
    await _applyCollection();
  }

  Future<void> _applyCollection() async {
    if (!_ready) return;
    final on = enabledNotifier.value && !kDebugMode;
    try {
      await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(on);
      await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(on);
      // With collection off, Crashlytics still keeps crash reports on the
      // device and would upload them once it's turned back on. Crashes from
      // while the reader had opted out are dropped instead.
      if (!on) await FirebaseCrashlytics.instance.deleteUnsentReports();
    } catch (e) {
      if (kDebugMode) debugPrint('Analytics toggle failed: $e');
    }
  }

  void _log(String name, [Map<String, Object>? params]) {
    if (!_sending) return;
    unawaited(
      FirebaseAnalytics.instance
          .logEvent(name: name, parameters: params)
          .catchError((_) {}),
    );
  }

  /// [_log], but not on iOS. Apple wants consent before usage data is sent,
  /// and these come in a reader's first minutes, before they could have found
  /// the switch. They can go out there too once setup asks.
  void _logFirstRun(String name, Map<String, Object> params) {
    if (defaultTargetPlatform != TargetPlatform.iOS) _log(name, params);
  }

  static String _format(int? bookTypeId) => switch (bookTypeId) {
        BookType.paperback => 'paperback',
        BookType.hardback => 'hardback',
        BookType.ebook => 'ebook',
        BookType.audiobook => 'audiobook',
        _ => 'unknown',
      };

  // ── Events ────────────────────────────────────────────────────────────────

  /// A main tab or full-screen page was opened.
  void screen(String name) {
    if (!_sending) return;
    unawaited(
      FirebaseAnalytics.instance
          .logScreenView(screenName: name)
          .catchError((_) {}),
    );
  }

  /// [method]: `form` (typed or picked from search) or `scan` (the barcode
  /// scanner, one book at a time or in a batch).
  void bookAdded({required String method, int? bookTypeId}) =>
      _log('book_added', {'method': method, 'format': _format(bookTypeId)});

  void bookFinished({int? bookTypeId}) =>
      _log('book_finished', {'format': _format(bookTypeId)});

  /// A book read before started again. [source]: `button` (Read again) or
  /// `shelf` (moved onto Reading from Finished or Unfinished).
  void rereadStarted({required String source, int? bookTypeId}) => _log(
        'reread_started',
        {'source': source, 'format': _format(bookTypeId)},
      );

  /// Deleted books brought back. [source]: `undo` (the snackbar after
  /// deleting) or `recently_deleted` (the page, one or all).
  void booksRestored({required String source, required int count}) =>
      _log('books_restored', {'source': source, 'count': count});

  /// A read deleted from a book's reading history, or edited there.
  /// [action]: `edit` or `delete`.
  void readChanged({required String action}) =>
      _log('read_changed', {'action': action});

  /// A rating given or changed from the rating sheet or review page.
  /// [source]: `finished` (right after finishing) or `book` (its page).
  void bookRated({required String source}) =>
      _log('book_rated', {'source': source});

  /// A review saved — whether there is one, never what it says.
  /// [source]: as for [bookRated].
  void reviewWritten({required String source}) =>
      _log('review_written', {'source': source});

  /// [method]: `timer` or `manual`.
  void sessionLogged({required String method, int? bookTypeId}) => _log(
        'session_logged',
        {'method': method, 'format': _format(bookTypeId)},
      );

  /// The reading session appeared on the Lock Screen / Dynamic Island (iOS).
  void liveActivityStarted() => _log('live_activity_started');

  /// A button on the Live Activity was tapped. [action]: `pause`, `resume`
  /// or `finish`.
  void liveActivityAction(String action) =>
      _log('live_activity_action', {'action': action});

  /// [source]: `tracking` or `book_page`.
  void timerStarted({required String source}) =>
      _log('timer_started', {'source': source});

  void goalCreated({required String metric, required String period}) {
    _log('goal_created', {'metric': metric, 'period': period});
    setHasGoal(true);
  }

  /// [source]: `backup`, `drive`, `folder`, `goodreads`, `storygraph`,
  /// `bookmory` or `demo`.
  /// Also decides `demo_library`: a demo load makes the library the demo one,
  /// any other import brings in real books.
  void dataImported(String source) {
    _log('data_imported', {'source': source});
    unawaited(setDemoLibrary(source == 'demo'));
  }

  /// A support-card link was opened. [target]: `tip` or `rate`.
  void supportTapped(String target) =>
      _log('support_tapped', {'target': target});

  void backupExported() => _log('backup_exported');

  /// The library was exported as a Goodreads CSV, for Goodreads or Open
  /// Library.
  void goodreadsExported() => _log('goodreads_exported');

  /// One of a book's Open Library links (its work or edition) was opened.
  void openLibraryOpened() => _log('open_library_opened');

  /// Library health' Open Library check ran to the end: the share of
  /// details filled in now, and what it could be with everything Open
  /// Library has, each in steps of 10 ("70-79").
  void libraryChecked({required double filled, required double possible}) =>
      _log('library_checked', {
        'filled': _tens(filled),
        'possible': _tens(possible),
      });

  /// A book was linked to the edition the reader chose. [source]:
  /// `library_health`.
  void openLibraryLinked({required String source}) =>
      _log('open_library_linked', {'source': source});

  /// Details from the "Update from Open Library" page were taken. [source]:
  /// `book_page`, `library_health`, `review_all` or `import` (saved at once)
  /// or `edit_form` (filled into the form);
  /// [changes], how many.
  void openLibraryUpdated({required String source, required int changes}) =>
      _log('open_library_updated', {'source': source, 'changes': changes});

  /// Automatic backup was pointed somewhere. [destination]: `drive` or
  /// `folder`.
  void backupDestinationSet(String destination) =>
      _log('backup_destination_set', {'destination': destination});

  /// Automatic backup was stopped. [destination]: `drive` or `folder`.
  void backupDestinationRemoved(String destination) =>
      _log('backup_destination_removed', {'destination': destination});

  /// An automatic-backup file was saved. [automatic]: the daily one rather
  /// than Back up now.
  void autoBackupSaved(String destination, {required bool automatic}) =>
      _log('auto_backup_saved', {
        'destination': destination,
        'trigger': automatic ? 'auto' : 'manual',
      });

  void wrappedOpened() => _log('wrapped_opened');

  /// The reader named their own book of the year in Wrapped.
  void wrappedBookChosen() => _log('wrapped_book_chosen');

  void recapOpened() => _log('recap_opened');

  /// The sheet announcing a new recap at launch was answered. [recap]:
  /// `monthly` or `yearly`.
  void recapPrompted(String recap, {required bool opened}) => _log(
    'recap_prompted',
    {'recap': recap, 'choice': opened ? 'open' : 'later'},
  );

  /// A note's sheet was shown as the app opened. [note] is its id in
  /// `news/news.json`, such as `update-1.4.0`; [opened], whether the reader
  /// went on to its page.
  void noteAnnounced(String note, {required bool opened}) => _log(
    'note_announced',
    {'note': note, 'choice': opened ? 'open' : 'closed'},
  );

  /// An item's Open button in a note was pressed. [destination] is its name
  /// in `noteDestinations`, such as `library_health`.
  void noteItemOpened(String destination) =>
      _log('note_item_opened', {'destination': destination});

  /// A button in a note was pressed: a survey opened, say.
  void noteButtonPressed(String note) =>
      _log('note_button_pressed', {'note': note});

  /// The reader opened the explanation of a book's time left.
  void timeLeftExplained({required bool audio}) =>
      _log('time_left_explained', {'format': audio ? 'audio' : 'print'});

  /// [content]: `book`, `recap`, `top_books`, `wrapped`, `library` or
  /// `library_list` (the text one). [destination]: `system` (the share sheet),
  /// `save`, `copy`, or the name of a `ShareTarget`. [card] and [format] are
  /// the design and shape of an image — a `ShareCard.id` and a
  /// `ShareFormat`'s name. [source], where the share page was opened from
  /// when that is worth telling apart: `finished` (the sheet right after
  /// finishing a book).
  void shared(
    String content, {
    String destination = 'system',
    String? card,
    String? format,
    String? source,
  }) => _log('content_shared', {
    'content': content,
    'destination': destination,
    'card': ?card,
    'format': ?format,
    'source': ?source,
  });

  /// "Share this read" tapped on the sheet right after finishing a book —
  /// how often that prompt leads to the share page.
  void finishShareOpened() => _log('finish_share_opened');

  /// A page of the first setup came up, once each time through. [step]:
  /// `welcome` or `backup`. Not sent on iOS.
  void onboardingStep(String step) =>
      _logFirstRun('onboarding_step', {'step': step});

  /// Where a new reader said their books are, once each per answer. [answer]:
  /// `fresh`, `app` or `backup`. Not sent on iOS.
  void onboardingAnswered(String answer) =>
      _logFirstRun('onboarding_answered', {'answer': answer});

  void onboardingFinished() => _log('onboarding_finished');

  /// A button for adding a book to an empty library was pressed; pairs with
  /// [bookAdded]. [source]: `library`, `sessions` or `stats` for the tab it was
  /// on, or `import` for the empty library's import link. Not sent on iOS.
  void firstBookStarted(String source) =>
      _logFirstRun('first_book_started', {'source': source});

  /// A series page's books put in another order: `release`, `timeline`,
  /// `rating` or `newest`.
  void seriesSorted(String order) =>
      _log('series_sorted', {'order': order});

  /// The Library's View sheet applied with filters on that weren't before.
  /// [kinds] are fixed words — `favorites`, `reviewed`, `series`, `format`,
  /// `finished_year`, `tags`, `rating`, `pages`, `listening`, `cover`,
  /// `open_library` — never the formats, years, tags or ranges chosen.
  void libraryFiltered(List<String> kinds) => _log('library_filtered', {
    'filters': kinds.join(','),
    'count': kinds.length,
  });

  /// A top books list ranked: [list] `year` or `all_time`, [count] how many
  /// books it now holds. Counted once per list as the ranking page closes.
  void topBooksRanked({required String list, required int count}) =>
      _log('top_books_ranked', {'list': list, 'count': count});

  /// The offer to number a series by release date answered: `fixed` or
  /// `kept`.
  void seriesRenumbered(String choice) =>
      _log('series_renumbered', {'choice': choice});

  // ── User properties ───────────────────────────────────────────────────────

  void _setProperty(String name, String value) {
    if (!_sending) return;
    unawaited(
      FirebaseAnalytics.instance
          .setUserProperty(name: name, value: value)
          .catchError((_) {}),
    );
  }

  /// Describes the library each time the books load:
  /// - `library_size` in steps of 25 ("1-24", "25-49", … "975-999",
  ///   "1000+"), so the dashboard can split users by it without an exact count;
  /// - `main_format`: `physical`, `ebook` or `audiobook` when more than half
  ///   the books are that format, else `mixed` (`none` when empty);
  /// - `demo_library`: `true` while it's the generated demo library;
  /// - `ol_linked` and `details_filled`: the Library health page's two
  ///   scores — the share of books linked to Open Library and of details
  ///   filled in — in steps of 10 ("0-9", … "90-99", "100"; `none` when
  ///   empty), so the dashboard can see how well libraries are set up.
  void setLibrary(List<Map<String, dynamic>> books) {
    if (!_sending) return;
    final count = books.length;
    final low = count ~/ 25 * 25;
    _setProperty('library_size', switch (count) {
      0 => '0',
      >= 1000 => '1000+',
      _ => '${low == 0 ? 1 : low}-${low + 24}',
    });

    var physical = 0, ebook = 0, audiobook = 0;
    for (final book in books) {
      switch (book['book_type_id']) {
        case BookType.paperback || BookType.hardback:
          physical++;
        case BookType.ebook:
          ebook++;
        case BookType.audiobook:
          audiobook++;
      }
    }
    _setProperty('main_format', switch (count) {
      0 => 'none',
      _ when physical * 2 > count => 'physical',
      _ when ebook * 2 > count => 'ebook',
      _ when audiobook * 2 > count => 'audiobook',
      _ => 'mixed',
    });

    _setProperty('demo_library', '$_demoLibrary');

    final completeness = LibraryCompleteness.from(books);
    String tens(double share) => count == 0 ? 'none' : _tens(share);
    _setProperty('ol_linked', tens(completeness.linkedShare));
    _setProperty('details_filled', tens(completeness.filledShare));
  }

  /// A share in steps of 10: "0-9", … "90-99", "100".
  static String _tens(double share) {
    final p = (share * 100).floor();
    if (p >= 100) return '100';
    final low = p ~/ 10 * 10;
    return '$low-${low + 9}';
  }

  /// Remembered whether or not sharing is on, so the property is right once
  /// it is.
  Future<void> setDemoLibrary(bool demo) async {
    _demoLibrary = demo;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_demoKey, demo);
    _setProperty('demo_library', '$demo');
  }

  void setHasGoal(bool hasGoal) => _setProperty('has_goal', '$hasGoal');

  /// Sessions logged, in widening ranges ("1-9", "10-24", … "500-999",
  /// "1000+"): the gap between a first week and a habit matters more than
  /// one between 600 and 700.
  void setSessionCount(int sessions) => _setProperty(
        'session_count',
        switch (sessions) {
          0 => '0',
          < 10 => '1-9',
          < 25 => '10-24',
          < 50 => '25-49',
          < 100 => '50-99',
          < 250 => '100-249',
          < 500 => '250-499',
          < 1000 => '500-999',
          _ => '1000+',
        },
      );
}
