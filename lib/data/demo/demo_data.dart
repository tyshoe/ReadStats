import 'dart:math';

import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/models/book_tag.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/data/models/goal.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/session.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/models/tag.dart';
import 'package:read_stats/data/services/top_books_store.dart';

/// A sample library for exploring and testing the app without real data:
/// Settings → Data → Load Demo Data, or the demo option during onboarding.
///
/// Generated, not stored, and anchored to [DemoData.generate]'s `now`, so the
/// streak is always alive, last month always has a recap and last year always
/// has a Wrapped. Seeded, so every load produces the same library.
///
/// KEEP THIS IN STEP WITH THE APP. When a feature reads data the demo doesn't
/// produce — a new column, a new shelf or format, a new kind of goal, a stat
/// that needs a pattern (time of day, streaks, rereads...) — extend the
/// generator here so the feature has something to show. What it covers today:
///
/// * Every shelf: finished, currently reading, want to read, unfinished.
/// * Every format: paperback, hardback, ebook, audiobook (with narrator and
///   length, square covers). Narrators repeat across audiobooks and one has
///   a two-person cast, so the narrator field has names to suggest.
/// * Lengths across the Library's Pages and Listening time filters: print
///   books from 96 pages (Heart of Darkness) to 880 (Twenty Years After),
///   audiobooks from under 3 hours (Dr Jekyll) to 28 (The Three
///   Musketeers) — and on Want to Read, a paperback with no page count and
///   an audiobook with no listening time (Moby-Dick, Sense and Sensibility)
///   for "No page count" and "No listening time". Print and audiobooks
///   both carry session time, so Wrapped's Most time slide ranks the two
///   formats together, next to Big books' page counts.
/// * ~26 months of sessions on two tracks — print in the evenings and at
///   weekends, audio on weekday mornings — with notes on some, and two breaks
///   so the longest streak isn't simply "all of it". The times of day give
///   Wrapped's "When you read" slide its evenings and its day of the week,
///   and evening sittings run past 11pm, so Discoveries has a latest night;
///   the old public-domain titles give it an oldest read.
///   The tracks overlap with the current reads, so last month's recap
///   calendar has days stacked two to four covers deep, and finishes on it
///   both rated and unrated (a star and a tick). One of them is rated above
///   the rest, so last month always has a Book of the month, on its recap
///   and as a share card.
/// * A lighter first year before the tracks: four print books from February
///   to the autumn of the year they begin, so last year's Wrapped has a year
///   before it to compare with ("% more reading time than…") and authors it
///   hadn't finished before ("Authors new to you"). Its first month is
///   logged in pages with no times, so that month's recap is measured in
///   pages throughout, and its daily chart offers pages and sessions only.
/// * Start and stop pages on print sessions from the last year, so a new
///   session opens on the page the last one stopped at; older print sessions
///   keep a bare page count, as sessions from before page numbers do.
/// * Time left at the start and stop of audiobook sessions from the last
///   year, counting down to zero on the finished ones, so a new audiobook
///   session opens on the time the last one stopped at; older ones keep a
///   bare duration.
/// * Ratings (halves included), reviews — one long enough to fold behind
///   the book page's "Read more" — favourites, tags with colours. One book
///   given up on is rated 0 stars (The Count of Monte Cristo), and some
///   finished ones aren't rated at all, so the Library's rating filter has
///   a 0★ that's distinct from "No rating". Ratings are drawn from 2.5
///   to 5, halves included, so Wrapped's By rating slide has several
///   sections and halves to mark.
/// * Word counts on three print books in four, for the words a minute on the
///   book page and on its Stats share card, with and without. Finished books
///   between them have every share card: rated and not, reviewed and not,
///   square covers for the Poster, and none, which have no Poster.
/// * ISBNs on three books in four (made up, valid check digits), so the book
///   page's Details shows the row and its absence.
/// * Descriptions on most titles (one long enough to fold behind "More"),
///   so the book page has About sections, with and without; languages on
///   seven books in eight — English, plus one French and one Spanish — for
///   the Details row and the form's Language field.
/// * "Update from Open Library" (book page, edit form) has all three states:
///   books with real Open Library editions show differences (the demo's own
///   descriptions, pages and covers against theirs), bare ones get a cover to
///   add, and books known only by a made-up ISBN come back "not found".
///   Those last are also unlinked, so the Library's Open Library filter
///   (Linked / Not linked) has books on both sides.
/// * Library health (Library ⋮ menu) gets every link state from the same
///   data: books linked to an edition, two to the work only, unlinked ones
///   with an ISBN to find them by and bare ones with none. Covers, ISBNs,
///   descriptions, languages, publishers, page counts, lengths and
///   first-published years are each missing from a few books, and some
///   finished books have no rating, so its counts run from bare to
///   complete and every "No …" chip has books under it. Its Link button
///   has something to find for each: the work-only books list their work's
///   editions, and the unlinked ones (made-up ISBNs or none) fall back to
///   their public-domain titles and authors, which Open Library has.
/// * Series: Sherlock Holmes #1 and #3 (a gap at #2 on purpose), plus #2
///   sitting unlinked with the series in its title, for "Find series in
///   titles"; and The d'Artagnan Romances with #1 in progress and #2 waiting,
///   so finishing #1 shows "Next in series"; and Anne of Green Gables across
///   three shelves (#1 and #2 finished, #3 reading, #4 waiting and not in the
///   planner), so the Library's series rows, the shelf-filtered expand, the
///   "In a series" filter and the Series page's "Up next" all have a full
///   series to show.
/// * Series by format: Voyages Extraordinaires finished half in paperback and
///   half on audio (#1 and #2), so the Series page counts pages read and
///   time listened side by side, under a "Series complete" heading; and
///   Tom Sawyer & Huckleberry Finn with
///   only an audiobook (#2, a gap at #1), so it counts time listened alone.
/// * Series placeholders: d'Artagnan #3 with a title and Anne #5 without,
///   so the Series page shows planned books in the strip and the list.
/// * Series orders: the year each book first came out on every title but
///   three ancient ones (shown under the Series page's titles, and what its
///   "Newest first" sorts by — those three test the no-year path), and The
///   Leatherstocking Tales, all five on Want to Read and numbered in story
///   order though they came out almost the other way round, so the Series
///   page offers "Number by release" — which sets a timeline that differs
///   from release order, for the sort menu's two reading orders, the
///   timeline drag and "Next in series" in timeline order. Anne of Green
///   Gables has ratings for "Highest rated".
/// * Years looked up in the background: The Deerslayer is left without one,
///   so opening its series fetches it from Open Library (1841), and only
///   then is "Number by release" offered. Offline, the offer waits.
/// * Real covers (downloaded from Open Library on load, drawn ones as the
///   offline fallback) with Open Library work and edition keys, behind the
///   detail page's "View on Open Library" link (two with a work but no
///   edition, for its fallback), and each edition's publisher and year for
///   the Details card and the form's Edition row (one without a year); a few
///   books left bare for the no-cover (and no-link) paths. A new title needs
///   an entry in `_openLibrary`.
/// * Recently Deleted (Settings): three books with drawn covers, deleted a
///   few days to nearly a month ago.
/// * A same-day bulk add (the activity feed's "Added N books").
/// * Goals of each period, with target changes, created in the past — plus a
///   weekly sessions goal one session short this week, so logging any session
///   sets off the goal celebration (and its "Met your weekly goal" entry).
/// * Achievements: the sessions and finish dates above run through the
///   current season and eight before it, so Profile's Achievements card has
///   recently earned medals of both kinds and one next in reach, the
///   Achievements screen's Seasons tab has a history, and the activity feed
///   has seasonal medals among the lifetime ones.
/// * Spending (Settings → Spending → Track Spending): a price on most books
///   in every format and on every shelf, with one in seven left unpriced, so
///   the Spending page has totals, years and formats to compare, money in
///   unread books, a cost per hour read, and an "aren't counted" note. One
///   priced book in three also has a purchase date, a week to a few months
///   before it was added, so both the dated and the fall-back-to-added paths
///   are exercised.
/// * Time left on the current reads, for the book page's estimate and the
///   sheet that explains it: three print books and an audiobook part-way
///   through, and on the third print book one session logged with pages but
///   no time, so the sheet's "isn't counted in your pace" note shows.
/// * Planner entries: three Want to Read books queued, behind a current read
///   that was queued first and has since been started — so the Currently
///   Reading shelf's "Up next" shows the three and leaves the started one out.
/// * Top books: this year's and last year's five best finishes (favourites,
///   then rating) and seven of all time, so Profile's Top books card has a
///   featured #1 on both chips, and the ranking page has years to switch
///   between and, with the default five on the card, two faded past it.
///   Both years' lists fill Wrapped's Top books slide (#1 and four more)
///   and the covers on its summary poster; clearing a year's list there
///   shows its highest rated instead, with a nudge to rank them.
/// * Shelf and finish date disagreeing (see `_readStateEdges`): a reread in
///   progress — on Currently Reading with an earlier read's finish date and
///   sessions either side of it, counted as finished on that date; a
///   did-not-finish with a finish date, counted nowhere; and a Finished book
///   with no dates, counted for all time only. Every count of finished books
///   (Profile, Stats, goals, recaps, Wrapped, achievements, Library's year
///   filter) has to agree on all three.
/// * Reads: the loader makes most of them from these rows the way the v19
///   upgrade and old backups do (`ReadsFromBookRow`), so the reread above
///   becomes a finished read plus a reading one that starts on its first
///   session since, with its sessions split between them — its book page,
///   time left and the session pages count only the reread's (64 of 104
///   pages, not 168), and its next session picks up on the reread's page;
///   the did-not-finish an abandoned read; the undated book a finished read
///   with no dates.
/// * Rereads with their whole history (see `_rereads`), whose reads the
///   loader restores as a backup's: a book read in two different years with
///   a different rating each time; one finished twice last year (×2 in last
///   year's Wrapped, counted twice); one finished twice last month (×2 in
///   last month's recap and this year's Wrapped); and one given up on, then
///   picked up again and finished. Every count of finished books counts each
///   read; the book's row shows its last read. These and the reread in
///   progress have a reading history on their book page (each read to edit
///   or delete), their Finished and Unfinished pages offer Read again, and
///   the activity feed has each read's start, finish and setting aside, the
///   later ones as "again". Stats' rating lists name the read each rating
///   came from ("Read 2"), the recap's share card marks the ×2, and finishing
///   the reread in progress opens the rating sheet as "Finished again!".
/// * Every medal has something to show. The rereads above earn Old Friends
///   (Return Visit, Old Friends); the ~40 authors, Wide Reader; the abandoned
///   read, the one-off "Life's Too Short". Weekday sittings that start late
///   run on past midnight (Night Owl), and now and then a weekday one starts
///   before six (Early Bird). A book finished earlier today, by an author
///   found nowhere else in the library and reviewed (The Awakening, see
///   `_buildThisSeason`), gives the season a new author and a review however
///   young it is.
class DemoData {
  DemoData._();

  static DemoDataset generate(DateTime now) => _Generator(now).build();
}

/// Everything a demo load writes. Goal rows use the backup-row shape so they
/// go in through the same restore path as a backup.
class DemoDataset {
  final List<Tag> tags;

  /// Books with ids. A non-null `coverPath` is the filename the loader should
  /// draw a cover into.
  final List<Book> books;
  final List<Session> sessions;
  final List<BookTag> bookTags;
  final List<Map<String, dynamic>> goals;
  final List<Map<String, dynamic>> goalTargets;

  /// `book_id` and `date_added` for each planner entry, in order.
  final List<Map<String, dynamic>> planner;

  /// Ranked book ids by TopBooksStore key, best first.
  final Map<String, List<int>> topBooks;

  /// Numbers held for books not in the library, in the backup-row shape
  /// (`series_name`, `position`, `title`).
  final List<Map<String, dynamic>> seriesPlaceholders;

  /// Where to download each book's real cover, by book id. Books with a
  /// `coverPath` but no URL here (or whose download fails) get a drawn one.
  final Map<int, String> coverUrls;

  /// The reads of the books whose history is spelled out, to restore as a
  /// backup's are; every other book's are made from its row.
  final List<Read> reads;

  /// Books to add and then delete, with how many days ago, for Recently
  /// Deleted. Apart from [books], so nothing counts them.
  final List<(Book, int)> recentlyDeleted;

  const DemoDataset({
    required this.tags,
    required this.books,
    required this.sessions,
    required this.bookTags,
    required this.goals,
    required this.goalTargets,
    required this.planner,
    required this.topBooks,
    required this.seriesPlaceholders,
    required this.coverUrls,
    this.reads = const [],
    this.recentlyDeleted = const [],
  });
}

// ── Catalogue ───────────────────────────────────────────────────────────────
// Public-domain titles only. Narrators are invented.

const _paperback = 1;
const _hardback = 2;
const _ebook = 3;
const _audiobook = 4;

class _Title {
  final String title;
  final String author;
  final int pages;
  final int format;
  final List<String> tags;
  final int minutes;
  final String? narrator;
  final String? series;
  final double? position;

  const _Title(this.title, this.author, this.pages, this.format, this.tags,
      {this.minutes = 0, this.narrator, this.series, this.position});

  bool get isAudio => format == _audiobook;
}

const _tagColors = {
  'Classic': 0xFF8D6E63,
  'Romance': 0xFFE57373,
  'Adventure': 0xFF4DB6AC,
  'Science Fiction': 0xFF64B5F6,
  'Horror': 0xFF9575CD,
  'Mystery': 0xFFFFB74D,
  'Philosophy': 0xFF90A4AE,
  'Nonfiction': 0xFF81C784,
};

/// Finished on the print track, oldest first.
const _printFinished = [
  _Title('Pride and Prejudice', 'Jane Austen', 432, _paperback, ['Classic', 'Romance']),
  _Title('The Time Machine', 'H. G. Wells', 118, _ebook, ['Science Fiction', 'Classic']),
  _Title('Dracula', 'Bram Stoker', 418, _paperback, ['Horror', 'Classic']),
  _Title('The Hound of the Baskervilles', 'Arthur Conan Doyle', 256, _paperback, ['Mystery'],
      series: 'Sherlock Holmes', position: 3),
  _Title('Frankenstein', 'Mary Shelley', 280, _hardback, ['Horror', 'Science Fiction']),
  _Title('Great Expectations', 'Charles Dickens', 544, _paperback, ['Classic']),
  _Title('Meditations', 'Marcus Aurelius', 254, _ebook, ['Philosophy', 'Nonfiction']),
  _Title('Jane Eyre', 'Charlotte Brontë', 532, _paperback, ['Classic', 'Romance']),
  _Title('Treasure Island', 'Robert Louis Stevenson', 292, _paperback, ['Adventure']),
  _Title('The War of the Worlds', 'H. G. Wells', 192, _ebook, ['Science Fiction']),
  _Title('Middlemarch', 'George Eliot', 880, _hardback, ['Classic']),
  _Title('The Moonstone', 'Wilkie Collins', 528, _paperback, ['Mystery']),
  _Title('The Picture of Dorian Gray', 'Oscar Wilde', 254, _paperback, ['Classic', 'Horror']),
  _Title('Walden', 'Henry David Thoreau', 352, _ebook, ['Nonfiction', 'Philosophy']),
  _Title('Twenty Thousand Leagues Under the Seas', 'Jules Verne', 432, _paperback, ['Adventure', 'Science Fiction'],
      series: 'Voyages Extraordinaires', position: 1),
  _Title('Crime and Punishment', 'Fyodor Dostoevsky', 671, _hardback, ['Classic']),
  _Title('The Turn of the Screw', 'Henry James', 120, _ebook, ['Horror']),
  _Title('A Study in Scarlet', 'Arthur Conan Doyle', 188, _paperback, ['Mystery'],
      series: 'Sherlock Holmes', position: 1),
  _Title('Anne of Green Gables', 'L. M. Montgomery', 320, _paperback, ['Classic'],
      series: 'Anne of Green Gables', position: 1),
  _Title('Little Women', 'Louisa May Alcott', 449, _paperback, ['Classic']),
  _Title('The Great Gatsby', 'F. Scott Fitzgerald', 180, _paperback, ['Classic']),
  _Title('The Woman in White', 'Wilkie Collins', 720, _hardback, ['Mystery']),
  _Title('Anne of Avonlea', 'L. M. Montgomery', 276, _paperback, ['Classic'],
      series: 'Anne of Green Gables', position: 2),
  _Title('Persuasion', 'Jane Austen', 249, _ebook, ['Romance', 'Classic']),
];

/// Finished on the audio track, oldest first.
const _audioFinished = [
  _Title('Adventures of Huckleberry Finn', 'Mark Twain', 0, _audiobook, ['Adventure', 'Classic'],
      minutes: 680, narrator: 'Eleanor Hale',
      series: 'Tom Sawyer & Huckleberry Finn', position: 2),
  _Title('Around the World in Eighty Days', 'Jules Verne', 0, _audiobook, ['Adventure'],
      minutes: 420, narrator: 'Marcus Webb',
      series: 'Voyages Extraordinaires', position: 2),
  _Title('Strange Case of Dr Jekyll and Mr Hyde', 'Robert Louis Stevenson', 0, _audiobook, ['Horror'],
      minutes: 170, narrator: 'Eleanor Hale, Thomas Reyes'),
  _Title('The Call of the Wild', 'Jack London', 0, _audiobook, ['Adventure'],
      minutes: 190, narrator: 'Thomas Reyes'),
  _Title('Narrative of the Life of Frederick Douglass', 'Frederick Douglass', 0, _audiobook, ['Nonfiction'],
      minutes: 230, narrator: 'Daniel Okafor'),
];

/// A lighter first year, read before the main tracks begin, oldest first.
const _firstYear = [
  _Title('The Scarlet Letter', 'Nathaniel Hawthorne', 272, _paperback, ['Classic', 'Romance']),
  _Title('Heart of Darkness', 'Joseph Conrad', 96, _paperback, ['Classic', 'Adventure']),
  _Title('The Secret Garden', 'Frances Hodgson Burnett', 331, _paperback, ['Classic']),
  _Title('The Wind in the Willows', 'Kenneth Grahame', 256, _ebook, ['Classic', 'Adventure']),
];

const _printCurrent = [
  _Title('The Brothers Karamazov', 'Fyodor Dostoevsky', 796, _paperback, ['Classic']),
  _Title('Emma', 'Jane Austen', 474, _ebook, ['Romance', 'Classic']),
  _Title('Anne of the Island', 'L. M. Montgomery', 288, _ebook, ['Classic'],
      series: 'Anne of Green Gables', position: 3),
];

const _audioCurrent = _Title('The Three Musketeers', 'Alexandre Dumas', 0, _audiobook, ['Adventure'],
    series: "The d'Artagnan Romances", position: 1,
    minutes: 1680, narrator: 'Marcus Webb');

const _setAside = [
  _Title('The Count of Monte Cristo', 'Alexandre Dumas', 1276, _hardback, ['Adventure']),
  _Title('Don Quixote', 'Miguel de Cervantes', 1072, _paperback, ['Classic', 'Adventure']),
];

const _wantToRead = [
  _Title('Anna Karenina', 'Leo Tolstoy', 864, _paperback, ['Classic', 'Romance']),
  _Title('Wuthering Heights', 'Emily Brontë', 416, _paperback, ['Classic', 'Romance']),
  _Title('The Odyssey', 'Homer', 541, _paperback, ['Classic', 'Adventure']),
  _Title('The Souls of Black Folk', 'W. E. B. Du Bois', 288, _ebook, ['Nonfiction']),
  _Title('The Mysterious Affair at Styles', 'Agatha Christie', 296, _paperback, ['Mystery']),
  _Title('The Art of War', 'Sun Tzu', 112, _ebook, ['Philosophy', 'Nonfiction']),
  // Series named in the title and left unlinked, the way Goodreads-era data
  // arrives — "Find series in titles" should link it and fill the #2 gap.
  _Title('The Sign of the Four (Sherlock Holmes #2)', 'Arthur Conan Doyle', 166, _paperback, ['Mystery']),
  // Waiting after the audiobook in progress, so finishing that one has a
  // "Next in series" to offer.
  _Title('Twenty Years After', 'Alexandre Dumas', 880, _paperback, ['Adventure'],
      series: "The d'Artagnan Romances", position: 2),
  // After #3 in progress, and past the planner's first three — so the Series
  // page offers to add it.
  _Title("Anne's House of Dreams", 'L. M. Montgomery', 300, _paperback, ['Classic'],
      series: 'Anne of Green Gables', position: 4),
];

/// Added to Want to Read with their length still blank — a paperback with
/// no page count, an audiobook with no listening time — so the Library's
/// "No page count" and "No listening time" filters have something to find.
/// Left out of [_openLibrary], so they get drawn covers.
const _lengthUnknown = [
  _Title('Moby-Dick', 'Herman Melville', 0, _paperback, ['Adventure', 'Classic']),
  _Title('Sense and Sensibility', 'Jane Austen', 0, _audiobook, ['Romance', 'Classic'],
      narrator: 'Eleanor Hale'),
];

/// Cooper's five, numbered in story order the way most lists number them —
/// though they came out nearly the other way round (The Pioneers, 1823,
/// first; The Deerslayer, 1841, last). So the Series page offers to number
/// them by release date and keep this order as the timeline, after which
/// the two orders differ.
const _leatherstocking = [
  _Title('The Deerslayer', 'James Fenimore Cooper', 534, _paperback, ['Adventure', 'Classic'],
      series: 'The Leatherstocking Tales', position: 1),
  _Title('The Last of the Mohicans', 'James Fenimore Cooper', 418, _paperback, ['Adventure', 'Classic'],
      series: 'The Leatherstocking Tales', position: 2),
  _Title('The Pathfinder', 'James Fenimore Cooper', 498, _ebook, ['Adventure'],
      series: 'The Leatherstocking Tales', position: 3),
  _Title('The Pioneers', 'James Fenimore Cooper', 477, _paperback, ['Adventure'],
      series: 'The Leatherstocking Tales', position: 4),
  _Title('The Prairie', 'James Fenimore Cooper', 453, _ebook, ['Adventure'],
      series: 'The Leatherstocking Tales', position: 5),
];

/// Where a book's shelf and its finish date tell different stories — what
/// every count of finished books has to agree on (see ReadState). Left out of
/// [_openLibrary], so they get drawn covers.
///
/// * A Christmas Carol: finished eight months ago and now on Currently Reading
///   again, its old finish date kept — a reread in progress, with sessions on
///   both sides of that date. Counts once, on that date.
/// * Tristram Shandy: given up on, with the day it was abandoned in the
///   finish date, as the book form allows. Counts nowhere.
/// * Alice's Adventures in Wonderland: on Finished with no dates at all, read
///   before the app. Counts for all time only.
const _readStateEdges = (
  reread: _Title('A Christmas Carol', 'Charles Dickens', 104, _paperback, ['Classic']),
  abandoned: _Title('The Life and Opinions of Tristram Shandy, Gentleman',
      'Laurence Sterne', 640, _paperback, ['Classic']),
  undated: _Title("Alice's Adventures in Wonderland", 'Lewis Carroll', 192,
      _hardback, ['Classic', 'Adventure']),
);

/// Finished earlier today: see `_buildThisSeason`. Kate Chopin is found
/// nowhere else in the library — keep it that way, or the season loses its
/// guaranteed new author.
const _thisSeason =
    _Title('The Awakening', 'Kate Chopin', 195, _paperback, ['Classic']);

/// Books read more than once, with every read spelled out (see
/// `_buildRereads`):
///
/// * Northanger Abbey: read two years ago and again last year, liked better
///   the second time.
/// * A Little Princess: finished twice last year — once in Wrapped, ×2.
/// * The Velveteen Rabbit: a short one finished twice last month — once in
///   the recap, ×2.
/// * The Island of Doctor Moreau: given up on early last year, then read
///   through in the autumn.
const _rereads = (
  differentYears: _Title('Northanger Abbey', 'Jane Austen', 256, _paperback,
      ['Classic', 'Romance']),
  sameYear: _Title('A Little Princess', 'Frances Hodgson Burnett', 240,
      _hardback, ['Classic']),
  sameMonth: _Title('The Velveteen Rabbit', 'Margery Williams', 48,
      _hardback, ['Classic']),
  afterGivingUp: _Title('The Island of Doctor Moreau', 'H. G. Wells', 160,
      _ebook, ['Science Fiction', 'Horror']),
);

/// For each title: Open Library cover id, work key, the edition that cover
/// belongs to, and that edition's publisher and year — looked up once so
/// every load shows the same edition. Covers are downloaded when the demo
/// loads — the same source the app's own cover search uses — never bundled.
/// Two have no edition (Anne of Green Gables' cover is the work's own; The
/// Odyssey's edition is filed under another work), so the link falls back to
/// the work there; A Study in Scarlet's edition has a publisher but no year
/// ("xxxx" on Open Library), as some do.
const _openLibrary = <String, (int, String, String?, String?, int?)>{
  'The Scarlet Letter': (
    5654516,
    '/works/OL455305W',
    '/books/OL7173915M',
    'J.R. Osgood',
    1878,
  ),
  'Heart of Darkness': (
    12307847,
    '/works/OL38663W',
    '/books/OL35601698M',
    'Engin Yayınevi',
    2012,
  ),
  'The Secret Garden': (
    12622062,
    '/works/OL69612W',
    '/books/OL37044748M',
    'Standard Ebooks',
    2016,
  ),
  'The Wind in the Willows': (
    13335427,
    '/works/OL28570037W',
    '/books/OL40046991M',
    "Grandma's Treasures",
    2015,
  ),
  'Twenty Years After': (
    14634038,
    '/works/OL36462W',
    '/books/OL51733435M',
    'Standard Ebooks',
    2022,
  ),
  'Anne of Green Gables': (
    14641084,
    '/works/OL77746W',
    null,
    null,
    null,
  ),
  'Anne of Avonlea': (
    14638062,
    '/works/OL77744W',
    '/books/OL33059944M',
    'I. Pitman',
    1909,
  ),
  'Anne of the Island': (
    14639028,
    '/works/OL77748W',
    '/books/OL40272709M',
    'Grosset & Dunlap',
    1915,
  ),
  "Anne's House of Dreams": (
    14640440,
    '/works/OL77764W',
    '/books/OL23267044M',
    'A.L. Burt Company',
    1917,
  ),
  'The Sign of the Four (Sherlock Holmes #2)': (
    9247987,
    '/works/OL262438W',
    '/books/OL13492734M',
    'Spencer Blackett',
    1890,
  ),
  'Pride and Prejudice': (
    14665299,
    '/works/OL66554W',
    '/books/OL51113754M',
    'Page Publications',
    2024,
  ),
  'The Time Machine': (
    9008368,
    '/works/OL52267W',
    '/books/OL27552922M',
    'Signet',
    2014,
  ),
  'Dracula': (
    12216503,
    '/works/OL85892W',
    '/books/OL35373336M',
    'Dorlion Yayinevi',
    2021,
  ),
  'The Hound of the Baskervilles': (
    8063264,
    '/works/OL262454W',
    '/books/OL22882960M',
    'George Newnes',
    1902,
  ),
  'Frankenstein': (
    12356249,
    '/works/OL450063W',
    '/books/OL35649409M',
    'Antik Kitap',
    2016,
  ),
  'Great Expectations': (
    14972723,
    '/works/OL8721462W',
    '/books/OL47014709M',
    'Bancroft',
    1968,
  ),
  'Meditations': (
    211529,
    '/works/OL1317211W',
    '/books/OL9863622M',
    'Modern Library',
    2004,
  ),
  'Jane Eyre': (
    8235363,
    '/works/OL1095427W',
    '/books/OL6969829M',
    'Harper & brothers',
    1848,
  ),
  'Treasure Island': (
    13859660,
    '/works/OL24034W',
    '/books/OL40812029M',
    'CreateSpace Independent Publishing Platform',
    2018,
  ),
  'The War of the Worlds': (
    36314,
    '/works/OL52114W',
    '/books/OL9236546M',
    'HarperFestival',
    2005,
  ),
  'Middlemarch': (
    252882,
    '/works/OL20867W',
    '/books/OL7455461M',
    'W. W. Norton',
    1999,
  ),
  'The Moonstone': (
    8237041,
    '/works/OL176092W',
    '/books/OL11424127M',
    'Globe Fearon',
    1967,
  ),
  'The Picture of Dorian Gray': (
    12244074,
    '/works/OL8193416W',
    '/books/OL35401839M',
    'Urzeni Yayıncılık',
    2019,
  ),
  'Walden': (
    11248037,
    '/works/OL55649W',
    '/books/OL32611725M',
    'Independently Published',
    2019,
  ),
  'Twenty Thousand Leagues Under the Seas': (
    10817535,
    '/works/OL24304873W',
    '/books/OL32150056M',
    'Project Gutenberg Literary Archive Foundation',
    2001,
  ),
  'Crime and Punishment': (
    15183762,
    '/works/OL45018229W',
    '/books/OL61415033M',
    'Random House',
    1956,
  ),
  'The Turn of the Screw': (
    181493,
    '/works/OL276386W',
    '/books/OL9492220M',
    "Bedford/St. Martin's",
    2003,
  ),
  'A Study in Scarlet': (
    13405534,
    '/works/OL262496W',
    '/books/OL47068254M',
    'Ward, Lock & Co. Limited',
    null,
  ),
  'Little Women': (
    8775559,
    '/works/OL29983W',
    '/books/OL27300715M',
    'Gibbs Smith',
    2019,
  ),
  'The Great Gatsby': (
    10590366,
    '/works/OL468431W',
    '/books/OL22570129M',
    'Oxford University Press',
    2008,
  ),
  'The Woman in White': (
    4684227,
    '/works/OL176045W',
    '/books/OL7881235M',
    'Longman',
    2000,
  ),
  'Persuasion': (
    15259107,
    '/works/OL66544W',
    '/books/OL62601828M',
    'RBA / Cranford Collection',
    2022,
  ),
  'Adventures of Huckleberry Finn': (
    8157718,
    '/works/OL53908W',
    '/books/OL7062714M',
    'Charles L. Webster',
    1886,
  ),
  'Around the World in Eighty Days': (
    11531296,
    '/works/OL24776232W',
    '/books/OL32902621M',
    'Createspace Independent Publishing Platform',
    2016,
  ),
  'Strange Case of Dr Jekyll and Mr Hyde': (
    295773,
    '/works/OL24156W',
    '/books/OL3682767M',
    'Signet Classic',
    2003,
  ),
  'The Call of the Wild': (
    12393037,
    '/works/OL14942956W',
    '/books/OL35698302M',
    'Independently published',
    2019,
  ),
  'Narrative of the Life of Frederick Douglass': (
    14785220,
    '/works/OL69178W',
    '/books/OL40176516M',
    'Warbler Press',
    2022,
  ),
  'The Brothers Karamazov': (
    11263774,
    '/works/OL24600223W',
    '/books/OL32629839M',
    'CreateSpace Independent Publishing Platform',
    2016,
  ),
  'Emma': (
    9278312,
    '/works/OL66513W',
    '/books/OL13573615M',
    'Macmillan',
    1896,
  ),
  'The Three Musketeers': (
    15079464,
    '/works/OL38438001W',
    '/books/OL52300895M',
    'London : Daily Express',
    1933,
  ),
  'The Count of Monte Cristo': (
    8851690,
    '/works/OL20201553W',
    '/books/OL27388816M',
    'Seven Seas',
    2017,
  ),
  'Don Quixote': (
    13846974,
    '/works/OL26799707W',
    '/books/OL37482502M',
    'The Editorium, LLC',
    2020,
  ),
  'Wuthering Heights': (
    12818862,
    '/works/OL21177W',
    '/books/OL38586477M',
    'Nelson Doubleday',
    1850,
  ),
  'The Odyssey': (
    12474938,
    '/works/OL26446888W',
    null,
    null,
    null,
  ),
  'The Souls of Black Folk': (
    6564090,
    '/works/OL28577W',
    '/books/OL5753868M',
    'New American Library',
    1969,
  ),
  'The Mysterious Affair at Styles': (
    13699667,
    '/works/OL472715W',
    '/books/OL46918364M',
    'Bantam Books',
    1965,
  ),
  'The Art of War': (
    4849549,
    '/works/OL244537W',
    '/books/OL8784104M',
    'Sweetwater Press',
    2007,
  ),
  'Anna Karenina': (
    2560652,
    '/works/OL267096W',
    '/books/OL10601812M',
    'Books on Tape, Inc.',
    1984,
  ),
  'The Deerslayer': (8237593, '/works/OL77950W', '/books/OL24397205M', null, null),
  'The Last of the Mohicans': (
    8236937,
    '/works/OL77958W',
    '/books/OL7165874M',
    null,
    null,
  ),
  'The Pathfinder': (8980913, '/works/OL78009W', '/books/OL2054881M', null, null),
  'The Pioneers': (9000512, '/works/OL77997W', null, null, null),
  'The Prairie': (5578106, '/works/OL77970W', '/books/OL7051229M', null, null),
};

/// The year each title first came out, as the book form's "First published"
/// holds it — what a series' release order and "Newest first" go by. Left
/// out for the ancient ones (Meditations, The Odyssey, The Art of War), as
/// some books have no year, and for The Deerslayer, which the Series page
/// looks up when its series is opened.
const _firstPublished = <String, int>{
  'Pride and Prejudice': 1813,
  'The Time Machine': 1895,
  'Dracula': 1897,
  'The Hound of the Baskervilles': 1902,
  'Frankenstein': 1818,
  'Great Expectations': 1861,
  'Jane Eyre': 1847,
  'Treasure Island': 1883,
  'The War of the Worlds': 1898,
  'Middlemarch': 1871,
  'The Moonstone': 1868,
  'The Picture of Dorian Gray': 1890,
  'Walden': 1854,
  'Twenty Thousand Leagues Under the Seas': 1870,
  'Crime and Punishment': 1866,
  'The Turn of the Screw': 1898,
  'A Study in Scarlet': 1887,
  'Anne of Green Gables': 1908,
  'Little Women': 1868,
  'The Great Gatsby': 1925,
  'The Woman in White': 1859,
  'Anne of Avonlea': 1909,
  'Persuasion': 1817,
  'Adventures of Huckleberry Finn': 1884,
  'Around the World in Eighty Days': 1872,
  'Strange Case of Dr Jekyll and Mr Hyde': 1886,
  'The Call of the Wild': 1903,
  'Narrative of the Life of Frederick Douglass': 1845,
  'The Scarlet Letter': 1850,
  'Heart of Darkness': 1899,
  'The Secret Garden': 1911,
  'The Wind in the Willows': 1908,
  'The Brothers Karamazov': 1880,
  'Emma': 1815,
  'Anne of the Island': 1915,
  'The Three Musketeers': 1844,
  'The Count of Monte Cristo': 1844,
  'Don Quixote': 1605,
  'Anna Karenina': 1878,
  'Wuthering Heights': 1847,
  'The Souls of Black Folk': 1903,
  'The Mysterious Affair at Styles': 1920,
  'The Sign of the Four (Sherlock Holmes #2)': 1890,
  'Twenty Years After': 1845,
  "Anne's House of Dreams": 1917,
  'Moby-Dick': 1851,
  'Sense and Sensibility': 1811,
  'The Last of the Mohicans': 1826,
  'The Pathfinder': 1840,
  'The Pioneers': 1823,
  'The Prairie': 1827,
  'A Christmas Carol': 1843,
  'The Life and Opinions of Tristram Shandy, Gentleman': 1759,
  "Alice's Adventures in Wonderland": 1865,
};

/// What each book is about, written for the demo — as Open Library's work
/// descriptions read. Some titles have none, as many books there don't, so
/// the book page shows both with and without its About section; one runs
/// long enough to fold behind "More".
const _descriptions = <String, String>{
  'Pride and Prejudice':
      'When the wealthy Mr. Bingley takes a house near the Bennet family, '
      'Mrs. Bennet sees a husband for one of her five daughters. Elizabeth, '
      'the sharpest of them, is far less impressed by his proud friend Mr. '
      'Darcy — and the more she learns, the less sure she is of her own '
      'judgement.',
  'The Time Machine':
      'A Victorian inventor travels to the year 802,701 and finds humanity '
      'split in two: the gentle Eloi above ground, and the Morlocks who work '
      'the machinery below.',
  'Dracula':
      'Told through letters, diaries and newspaper clippings, the story of '
      'a Transylvanian count who comes to England, and the small band who '
      'set out to stop him.',
  'The Hound of the Baskervilles':
      'A family legend of a spectral hound, a baronet found dead on the '
      'moor, and an heir newly arrived from Canada. Sherlock Holmes sends '
      'Dr. Watson to Dartmoor to watch over him.',
  'Frankenstein':
      'A young scientist builds a living creature from the dead, then '
      'abandons it in horror. Rejected by everyone it meets, the creature '
      'turns on the man who made it.',
  'Great Expectations':
      'Pip, an orphan raised by his sister in the Kent marshes, comes into a '
      'fortune from an unknown benefactor and leaves for London to become a '
      'gentleman — and learns what it costs.',
  'Meditations':
      'The private notebooks of a Roman emperor, written for no one but '
      'himself: reminders on duty, mortality, and keeping a steady mind.',
  'Jane Eyre':
      'An orphaned governess takes a post at Thornfield Hall, falls in love '
      'with its brooding master, and discovers the secret kept in its attic.',
  'Treasure Island':
      'Young Jim Hawkins finds a treasure map in a dead pirate\'s sea chest '
      'and sails for a distant island — with a crew that includes the '
      'one-legged cook Long John Silver.',
  'The War of the Worlds':
      'Cylinders fall on the Surrey countryside, and from them come Martian '
      'war machines that no army can stand against.',
  'Moby-Dick':
      'Ishmael signs on to the whaler Pequod and discovers that its captain, '
      'Ahab, means to hunt one whale above all others: the white whale that '
      'took his leg.\n\n'
      'Between the chase, the book ranges across the whole of whaling — its '
      'science, its history, its dangers and its trade — as it builds to '
      'a final confrontation at sea. Part adventure, part encyclopedia, part '
      'meditation on obsession, it was little read in its own day and is now '
      'counted among the great American novels.',
  'Little Women':
      'Four sisters — Meg, Jo, Beth and Amy — grow up in New England while '
      'their father is away at the Civil War.',
  'Wuthering Heights':
      'On the Yorkshire moors, the foundling Heathcliff and Catherine '
      'Earnshaw form a bond that outlasts marriage, death and a generation '
      'of revenge.',
  'The Picture of Dorian Gray':
      'A beautiful young man wishes that his portrait would age in his '
      'place. The wish is granted, and the painting records every sin he '
      'commits.',
  'Crime and Punishment':
      'A penniless former student in St. Petersburg murders a pawnbroker to '
      'prove a theory, then finds he cannot live with what he has done.',
  'Anne of Green Gables':
      'Matthew and Marilla Cuthbert send for an orphan boy to help on their '
      'farm and get Anne Shirley instead: red-haired, talkative, and '
      'impossible to send back.',
  'Anne of Avonlea':
      'Anne, now sixteen, becomes the schoolteacher in Avonlea and takes on '
      'a pair of orphaned twins.',
  'The Three Musketeers':
      'D\'Artagnan arrives in Paris hoping to join the King\'s Musketeers '
      'and, within a day, has challenged three of them to duels.',
  'The Count of Monte Cristo':
      'Falsely imprisoned on his wedding day, Edmond Dantès escapes after '
      'fourteen years with a hidden fortune and a long plan for revenge.',
  'Around the World in Eighty Days':
      'Phileas Fogg bets his fortune that he can circle the globe in eighty '
      'days, and sets off that evening with his new valet, Passepartout.',
  'Twenty Thousand Leagues Under the Seas':
      'A professor hunting a sea monster is taken aboard the submarine '
      'Nautilus by the mysterious Captain Nemo.',
  'Don Quixote':
      'A country gentleman reads so many tales of chivalry that he becomes '
      'a knight-errant himself, with a farmer as his squire.',
  'The Odyssey':
      'After the fall of Troy, Odysseus spends ten years trying to get home '
      'to Ithaca, where suitors are courting his wife.',
  'Walden':
      'An account of two years spent in a cabin by Walden Pond, living '
      'simply and asking what a person really needs.',
  'The Art of War':
      'An ancient Chinese treatise on strategy: when to fight, when not to, '
      'and how to win without fighting at all.',
  'The Secret Garden':
      'Sent to live at her uncle\'s house on the Yorkshire moors, a spoiled '
      'orphan finds a locked, forgotten garden and sets about bringing it '
      'back.',
  'The Call of the Wild':
      'Buck, a pampered dog stolen from California, is sold as a sled dog in '
      'the Klondike and learns to survive.',
  'A Christmas Carol':
      'On Christmas Eve, the miser Ebenezer Scrooge is visited by the ghost '
      'of his partner and three spirits.',
  'The Wind in the Willows':
      'Mole, Rat, Badger and the reckless Mr. Toad share adventures along '
      'the riverbank.',
  'Strange Case of Dr Jekyll and Mr Hyde':
      'A London lawyer looks into the connection between his respectable '
      'friend Dr. Jekyll and the brutal Edward Hyde.',
  'The Mysterious Affair at Styles':
      'A wealthy widow is poisoned at her country house, and a Belgian '
      'refugee named Hercule Poirot is asked to help.',
  'Heart of Darkness':
      'Marlow travels up the Congo River in search of Kurtz, an ivory trader '
      'rumored to have gone beyond all restraint.',
  'Narrative of the Life of Frederick Douglass':
      'Douglass\'s own account of his life in slavery, his self-education, '
      'and his escape to freedom.',
};

/// The language of each book's edition: English for most, two read in the
/// original (so the book page shows another language), and none for one in
/// eight, as for books typed in by hand. From the id, never the random draw.
String? _language(int id, String title) {
  if (id % 8 == 6) return null;
  return switch (title) {
    'Around the World in Eighty Days' => 'fre',
    'Don Quixote' => 'spa',
    _ => 'eng',
  };
}

const _reviews = [
  'Slow first half, but the ending made every page worth it.',
  'Characters I\'ll be thinking about for a long time.',
  'Beautifully written. I kept stopping to reread sentences.',
  'Tense, atmospheric, and over far too quickly.',
  'Funnier than I expected, and sharper too.',
  'A comfort read. Exactly what I needed this month.',
  'Dense in places, but rewarding if you give it time.',
  // Long enough to fold behind "Read more" on the book page.
  'I went in expecting a museum piece and came out arguing with it. The '
      'first hundred pages are slow — a lot of scene-setting, a lot of '
      'people introduced at once — but once the main thread pulls tight it '
      'barely lets go. The middle section is the best thing I\'ve read this '
      'year: patient, funny in places, and quietly devastating by the end of '
      'it. I didn\'t love every detour, and the last chapter tidies things up '
      'a little too neatly for me, but I keep coming back to a handful of '
      'scenes days later. Would happily reread it in a few years.',
];
const _lowReview = 'Not for me — I admired it more than I enjoyed it.';

const _notes = [
  'Couldn\'t put it down tonight.',
  'Slow chapter, but it picked up at the end.',
  'Reread the last few pages twice.',
  'Read on the train.',
  'Finally starting to get into it.',
  'Stayed up later than I meant to.',
];

// ── Generator ───────────────────────────────────────────────────────────────

class _Generator {
  final DateTime now;
  final DateTime today;
  final Random rng = Random(20260101);

  final tags = <Tag>[];
  final tagIds = <String, int>{};
  final books = <Book>[];
  final reads = <Read>[];
  final sessions = <Session>[];
  final bookTags = <BookTag>[];
  final coverUrls = <int, String>{};

  /// Two quiet spells, so the longest weekly streak is a run, not everything.
  late final List<(DateTime, DateTime)> breaks = [
    (today.subtract(const Duration(days: 430)), today.subtract(const Duration(days: 414))),
    (today.subtract(const Duration(days: 205)), today.subtract(const Duration(days: 193))),
  ];

  _Generator(this.now) : today = DateTime(now.year, now.month, now.day);

  DateTime get trackStart => DateTime(today.year - 2, today.month, today.day)
      .add(const Duration(days: 5));

  DemoDataset build() {
    var id = 1;
    for (final MapEntry(key: name, value: color) in _tagColors.entries) {
      tags.add(Tag(id: id, name: name, color: color));
      tagIds[name] = id++;
    }

    _buildPrintTrack();
    _buildAudioTrack();
    _buildCurrent();
    _buildSetAside();
    final planner = _buildWantToRead();
    // Last, so every book and random draw above comes out as it always has.
    _buildFirstYear();
    _buildLengthUnknown();
    _buildLeatherstocking();
    _buildReadStateEdges();
    _buildRereads();
    _buildThisSeason();

    sessions.sort((a, b) => a.date.compareTo(b.date));
    final (goals, targets) = _buildGoals();

    _stopOnLastPage();
    return DemoDataset(
      tags: tags,
      books: books,
      sessions: sessions,
      bookTags: bookTags,
      goals: goals,
      goalTargets: targets,
      planner: planner,
      topBooks: _topBooks(),
      seriesPlaceholders: const [
        {
          'series_name': "The d'Artagnan Romances",
          'position': 3.0,
          'title': 'The Vicomte of Bragelonne',
        },
        {'series_name': 'Anne of Green Gables', 'position': 5.0, 'title': null},
      ],
      coverUrls: coverUrls,
      reads: reads,
      recentlyDeleted: _buildRecentlyDeleted(),
    );
  }

  List<(Book, int)> _buildRecentlyDeleted() {
    const titles = [
      ('Kidnapped', 'Robert Louis Stevenson', 272, 2),
      ('White Fang', 'Jack London', 298, 12),
      ('The Prince and the Pauper', 'Mark Twain', 256, 28),
    ];
    return [
      for (final (i, (title, author, pages, daysAgo)) in titles.indexed)
        (
          Book(
            id: books.length + 1 + i,
            title: title,
            rating: null,
            isFavorite: false,
            author: author,
            pageCount: pages,
            bookTypeId: _paperback,
            shelfId: Shelf.wantToRead,
            dateAdded:
                today.subtract(const Duration(days: 60)).toIso8601String(),
            coverPath: '${books.length + 1 + i}.jpg',
          ),
          daysAgo,
        ),
    ];
  }

  /// This year's and last year's best finishes and the best of all time:
  /// favourites first, then by rating.
  Map<String, List<int>> _topBooks() {
    List<int> best(Iterable<Book> pool, int n) {
      final list = pool.where((b) => b.rating != null).toList()
        ..sort((a, b) {
          final fav = (b.isFavorite ? 1 : 0) - (a.isFavorite ? 1 : 0);
          return fav != 0 ? fav : b.rating!.compareTo(a.rating!);
        });
      return [for (final b in list.take(n)) b.id!];
    }

    final finished = books.where(
        (b) => b.shelfId == Shelf.finished && b.dateFinished != null);
    Iterable<Book> inYear(int year) => finished
        .where((b) => DateTime.parse(b.dateFinished!).year == year);
    return {
      TopBooksStore.yearKey(today.year): best(inYear(today.year), 5),
      TopBooksStore.yearKey(today.year - 1): best(inYear(today.year - 1), 5),
      TopBooksStore.allTime: best(finished, 7),
    };
  }

  // ── Tracks ─────────────────────────────────────────────────────────────────

  /// Finished print books, back to back, each given a window of days in
  /// proportion to its length, ending where the current reads begin.
  void _buildPrintTrack() {
    final end = today.subtract(const Duration(days: 27));
    final totalDays = end.difference(trackStart).inDays;
    final totalPages = _printFinished.fold(0, (s, t) => s + t.pages);

    var cursor = trackStart;
    for (var i = 0; i < _printFinished.length; i++) {
      final t = _printFinished[i];
      final days = max(3, (totalDays * t.pages / totalPages).round() - 1);
      final windowEnd = cursor.add(Duration(days: days));
      final readDays = _readDays(cursor, windowEnd, weekday: 0.72, weekend: 0.85);
      final logged = _logPrint(books.length + 1, t.pages, readDays);
      // The first evening's worth of books went in together.
      final added = i < 10
          ? trackStart.subtract(const Duration(days: 2)).add(Duration(hours: 20, minutes: i * 3))
          : _addedBefore(logged.first);
      _addBook(t, Shelf.finished,
          added: added, started: logged.first, finished: logged.last, rated: true);
      cursor = windowEnd.add(Duration(days: 1 + rng.nextInt(2)));
    }
  }

  /// Finished audiobooks, spread across the same span on weekday mornings.
  void _buildAudioTrack() {
    final span = today.subtract(const Duration(days: 40)).difference(trackStart).inDays;
    final spacing = span ~/ _audioFinished.length;
    for (var i = 0; i < _audioFinished.length; i++) {
      final t = _audioFinished[i];
      final start = trackStart.add(Duration(days: i * spacing + 12));
      final logged = _logAudio(books.length + 1, t.minutes, start, t.minutes);
      _addBook(t, Shelf.finished,
          added: i == 0
              ? trackStart.subtract(const Duration(days: 2)).add(const Duration(hours: 20, minutes: 40))
              : _addedBefore(logged.first),
          started: logged.first,
          finished: logged.last,
          rated: true);
    }
  }

  /// A few print books, unhurried, from February of the year the tracks
  /// begin until six weeks before they do — so the year before last year
  /// has months of reading to compare with, and last year has authors that
  /// are new next to it. Skipped when the tracks begin too early in the year
  /// for there to be room, which is when that year has months enough already.
  void _buildFirstYear() {
    final start = DateTime(trackStart.year, 2, 3);
    final end = trackStart.subtract(const Duration(days: 42));
    final span = end.difference(start).inDays;
    if (span < 120) return;

    final slot = span ~/ _firstYear.length;
    for (var i = 0; i < _firstYear.length; i++) {
      final t = _firstYear[i];
      // Each book in the first two-thirds of its slot, leaving quiet weeks.
      final from = start.add(Duration(days: i * slot));
      final readDays = _readDays(from, from.add(Duration(days: slot * 2 ~/ 3)),
          weekday: 0.4, weekend: 0.6);
      final logged = _logPrint(books.length + 1, t.pages, readDays);
      // The first month is from before the timer: pages and no time.
      for (final at in logged) {
        if (at.year == start.year && at.month == start.month) {
          _dropTime(books.length + 1, at);
        }
      }
      _addBook(t, Shelf.finished,
          added: _at(logged.first.subtract(Duration(days: 2 + rng.nextInt(20))),
              21, rng.nextInt(55)),
          started: logged.first,
          finished: logged.last,
          rated: true);
    }
  }

  /// The books still waiting for a length — see [_lengthUnknown]. Built
  /// after everything else and without random draws, so nothing before them
  /// moves.
  void _buildLengthUnknown() {
    for (final (i, t) in _lengthUnknown.indexed) {
      _addBook(t, Shelf.wantToRead,
          added: _at(today.subtract(Duration(days: 4 + i * 5)), 20, 10 + i * 7));
    }
  }

  /// The Leatherstocking Tales, added together one evening — see
  /// [_leatherstocking]. Built last and without random draws, like
  /// [_buildLengthUnknown].
  void _buildLeatherstocking() {
    final added = _at(today.subtract(const Duration(days: 33)), 19, 40);
    for (final (i, t) in _leatherstocking.indexed) {
      _addBook(t, Shelf.wantToRead, added: added.add(Duration(minutes: i)));
    }
  }

  /// The books in [_readStateEdges]. Built after everything else, so the
  /// library before them comes out as it always has. Their sessions stay at
  /// least eight days back, out of this week, so the weekly goals are as
  /// they were.
  void _buildReadStateEdges() {
    DateTime ago(int days, int hour) =>
        _at(today.subtract(Duration(days: days)), hour, 15);

    // Read through in a week, then picked up again a fortnight ago: page
    // numbers start over for the second read.
    var id = books.length + 1;
    final firstRead = [ago(262, 20), ago(260, 21), ago(258, 20), ago(256, 22)];
    for (final at in firstRead) {
      _session(id, at, 26, 40);
    }
    _pageReached.remove(id);
    for (final (days, pages) in const [(15, 22), (12, 18), (9, 24)]) {
      _session(id, ago(days, 21), pages, 35);
    }
    _addBook(_readStateEdges.reread, Shelf.currentlyReading,
        added: ago(270, 19),
        started: firstRead.first,
        finished: firstRead.last,
        fixedRating: 5);

    // Abandoned a third of the way in; the finish date is the day it was.
    id = books.length + 1;
    final attempt = [ago(131, 20), ago(128, 21), ago(125, 20)];
    for (final at in attempt) {
      _session(id, at, 30, 55);
    }
    _addBook(_readStateEdges.abandoned, Shelf.unfinished,
        added: ago(140, 21),
        started: attempt.first,
        finished: ago(120, 9));

    _addBook(_readStateEdges.undated, Shelf.finished,
        added: ago(380, 21), fixedRating: 4.5);
  }

  /// A book finished earlier today, by an author found nowhere else in the
  /// library, and reviewed — so the season always has a new author and a
  /// review, however few days old it is. No sessions, so this week's
  /// sessions goal is still one short, and a set rating, so nothing is drawn
  /// from the generator. Last, so everything before it is as it always was.
  void _buildThisSeason() {
    final finished = _clampToNow(_at(today, 9, 40)) ??
        now.subtract(const Duration(minutes: 1));
    _addBook(_thisSeason, Shelf.finished,
        added: today.subtract(const Duration(days: 6)).add(
            const Duration(hours: 21)),
        started: today.subtract(const Duration(days: 5)),
        finished: finished,
        fixedRating: 4,
        fixedReview: 'Short, sharp and ahead of its time. Read it in a few '
            'evenings and kept thinking about the ending.');
  }

  /// The books in [_rereads], after everything else so the library before
  /// them comes out as it always has. Each read has its sittings, which
  /// start over from page 1; the row is what the last read leaves on it.
  void _buildRereads() {
    final year = today.year;
    DateTime on(int y, int m, int d, [int hour = 20]) => DateTime(y, m, d, hour);
    final lastMonth = DateTime(year, today.month - 1);
    DateTime inLastMonth(int day) =>
        on(lastMonth.year, lastMonth.month, day, 21);

    _readBook(_rereads.differentYears, added: on(year - 2, 4, 20), reads: [
      (ReadStatus.finished, 3.5,
          [on(year - 2, 5, 2), on(year - 2, 5, 6), on(year - 2, 5, 11)]),
      (ReadStatus.finished, 4.5,
          [on(year - 1, 8, 30), on(year - 1, 9, 3), on(year - 1, 9, 7)]),
    ]);
    _readBook(_rereads.sameYear, added: on(year - 1, 1, 28), reads: [
      (ReadStatus.finished, 4.0,
          [on(year - 1, 2, 4), on(year - 1, 2, 8), on(year - 1, 2, 12)]),
      (ReadStatus.finished, 5.0,
          [on(year - 1, 10, 14), on(year - 1, 10, 18), on(year - 1, 10, 21)]),
    ]);
    _readBook(_rereads.sameMonth, added: inLastMonth(1), reads: [
      (ReadStatus.finished, 4.5, [inLastMonth(3)]),
      (ReadStatus.finished, 5.0, [inLastMonth(18)]),
    ]);
    _readBook(_rereads.afterGivingUp, added: on(year - 1, 2, 20), reads: [
      (ReadStatus.abandoned, null, [on(year - 1, 3, 1), on(year - 1, 3, 4)]),
      (ReadStatus.finished, 4.0,
          [on(year - 1, 11, 2), on(year - 1, 11, 5), on(year - 1, 11, 9)]),
    ]);
  }

  /// A book read once for each of [reads] — its status, the rating it got
  /// and the days of its sittings, the first being when it began and, when
  /// it ended, the last when it did. The pages are spread over the sittings,
  /// all of them for a finished read and a third for one given up on.
  void _readBook(
    _Title t, {
    required DateTime added,
    required List<(int, double?, List<DateTime>)> reads,
  }) {
    final id = books.length + 1;
    Read? last;
    for (final (status, rating, sittings) in reads) {
      _pageReached.remove(id);
      final pages = status == ReadStatus.finished ? t.pages : t.pages ~/ 3;
      for (final (i, at) in sittings.indexed) {
        final share = pages ~/ sittings.length +
            (i == sittings.length - 1 ? pages % sittings.length : 0);
        _session(id, at, share, 30 + share ~/ 2);
      }
      last = Read(
        bookId: id,
        status: status,
        startedAt: sittings.first.toIso8601String(),
        finishedAt: sittings.last.toIso8601String(),
        rating: rating,
        createdAt: sittings.first.toIso8601String(),
      );
      this.reads.add(last);
    }
    _addBook(t, last!.isFinished ? Shelf.finished : Shelf.unfinished,
        added: added,
        started: DateTime.parse(last.startedAt!),
        finished: DateTime.parse(last.finishedAt!),
        fixedRating: last.rating);
  }

  void _buildCurrent() {
    final starts = [27, 9, 14];
    final shares = [0.55, 0.3, 0.4];
    for (var i = 0; i < _printCurrent.length; i++) {
      final t = _printCurrent[i];
      final readDays = _readDays(today.subtract(Duration(days: starts[i])), today,
          weekday: 0.55, weekend: 0.6);
      if (i == 0) {
        // Always some reading yesterday and today, so this week's goal and the
        // "today" views have something in them whatever day the demo loads.
        final yesterday = today.subtract(const Duration(days: 1));
        readDays.removeWhere((d) => d == yesterday || d == today);
        readDays.addAll([yesterday, today]);
      }
      final logged = _logPrint(books.length + 1, (t.pages * shares[i]).round(), readDays);
      // One sitting logged as pages alone, so the time-left sheet has a
      // session to leave out of the pace.
      if (i == 2 && logged.length >= 3) _dropTime(books.length + 1, logged[1]);
      _addBook(t, Shelf.currentlyReading,
          added: _addedBefore(logged.first), started: logged.first);
      if (i == 1) {
        _plannedThenStarted = (
          id: books.last.id!,
          added: logged.first.subtract(const Duration(days: 3)),
        );
      }
    }

    final t = _audioCurrent;
    final logged = _logAudio(books.length + 1, (t.minutes * 0.6).round(),
        today.subtract(const Duration(days: 15)), t.minutes);
    _addBook(t, Shelf.currentlyReading,
        added: _addedBefore(logged.first), started: logged.first);
  }

  void _buildSetAside() {
    const plans = [(300, 12, 210), (520, 9, 140)]; // days ago, window, pages
    for (var i = 0; i < _setAside.length; i++) {
      final t = _setAside[i];
      final (ago, window, pages) = plans[i];
      final start = today.subtract(Duration(days: ago));
      final readDays = _readDays(start, start.add(Duration(days: window)),
          weekday: 0.6, weekend: 0.7);
      final logged = _logPrint(books.length + 1, pages, readDays);
      // The first was given up on and rated 0 stars — a verdict, not a
      // missing rating — so the Library's rating filter has a 0★ to show
      // apart from its "No rating" books.
      _addBook(t, Shelf.unfinished,
          added: _addedBefore(logged.first),
          started: logged.first,
          fixedRating: i == 0 ? 0 : null);
    }
  }

  /// A current read that was queued in the planner before it was started.
  ({int id, DateTime added})? _plannedThenStarted;

  List<Map<String, dynamic>> _buildWantToRead() {
    final planner = <Map<String, dynamic>>[
      // First in the queue but already being read, so Library's "Up next"
      // under Currently Reading has a started book to leave out.
      if (_plannedThenStarted case final p?)
        {'book_id': p.id, 'date_added': p.added.toIso8601String()},
    ];
    for (var i = 0; i < _wantToRead.length; i++) {
      final added = _at(today.subtract(Duration(days: 8 + rng.nextInt(190))), 21, rng.nextInt(50));
      _addBook(_wantToRead[i], Shelf.wantToRead, added: added);
      if (i < 3) {
        planner.add({
          'book_id': books.last.id,
          'date_added': added.add(Duration(days: 1 + i)).toIso8601String(),
        });
      }
    }
    return planner;
  }

  // ── Goals ──────────────────────────────────────────────────────────────────

  (List<Map<String, dynamic>>, List<Map<String, dynamic>>) _buildGoals() {
    final goals = <Map<String, dynamic>>[];
    final targets = <Map<String, dynamic>>[];

    void goal(GoalMetric metric, GoalPeriod period, DateTime created,
        List<(DateTime, int)> changes) {
      final id = goals.length + 1;
      goals.add({
        'id': id,
        'metric': metric.dbValue,
        'period': period.dbValue,
        'target': changes.last.$2,
        'created_at': created.toIso8601String(),
      });
      for (final (from, target) in changes) {
        targets.add({
          'goal_id': id,
          'target': target,
          'effective_from': _ymd(period.startOf(from)),
        });
      }
    }

    final weeklyCreated = _at(today.subtract(const Duration(days: 200)), 9, 15);
    goal(GoalMetric.timeReading, GoalPeriod.weekly, weeklyCreated, [
      (weeklyCreated, 120),
      (today.subtract(const Duration(days: 70)), 180),
    ]);

    final monthlyCreated = _at(today.subtract(const Duration(days: 150)), 20, 5);
    goal(GoalMetric.pagesRead, GoalPeriod.monthly, monthlyCreated, [
      (monthlyCreated, 600),
    ]);

    final yearlyCreated = DateTime(today.year - 1, 1, 3, 10);
    goal(GoalMetric.booksFinished, GoalPeriod.yearly, yearlyCreated, [
      (yearlyCreated, 12),
      (DateTime(today.year, 1, 1), 15),
    ]);

    // One session short of this week's target, whatever day the demo loads:
    // log a session and the goal celebration plays.
    final weekStart = GoalPeriod.weekly.startOf(today);
    final thisWeek = sessions
        .where((s) => !DateTime.parse(s.date).isBefore(weekStart))
        .length;
    final sessionsCreated = _at(today.subtract(const Duration(days: 45)), 8, 30);
    goal(GoalMetric.sessions, GoalPeriod.weekly, sessionsCreated, [
      (sessionsCreated, thisWeek + 1),
    ]);

    return (goals, targets);
  }

  // ── Sessions ───────────────────────────────────────────────────────────────

  /// Days in [start, end] the reader picks the book up, skipping the breaks.
  List<DateTime> _readDays(DateTime start, DateTime end,
      {required double weekday, required double weekend}) {
    final days = <DateTime>[];
    for (var d = start; !d.isAfter(end); d = d.add(const Duration(days: 1))) {
      final day = DateTime(d.year, d.month, d.day);
      if (_inBreak(day)) continue;
      final isWeekend = day.weekday >= DateTime.saturday;
      if (rng.nextDouble() < (isWeekend ? weekend : weekday)) days.add(day);
    }
    if (days.isEmpty) days.add(DateTime(start.year, start.month, start.day));
    return days;
  }

  /// Spreads [pages] over [days] and logs the sessions; returns their times.
  List<DateTime> _logPrint(int bookId, int pages, List<DateTime> days) {
    final split = _split(pages, days.length);
    final times = <DateTime>[];
    for (var i = 0; i < days.length; i++) {
      final at = _clampToNow(_printTime(days[i]));
      if (at == null || split[i] <= 0) continue;
      // Mostly 25–50 pages an hour, with the odd quick sitting.
      final perPage = rng.nextDouble() < 0.05 ? 0.75 : 1.2 + rng.nextDouble() * 1.2;
      // Capped at three and a half hours — long sittings, not all-nighters.
      _session(bookId, at, split[i], min(210, max(5, (split[i] * perPage).round())));
      times.add(at);
    }
    if (times.isEmpty) {
      // Every planned day fell after now; log it all the evening before.
      final at = _at(today.subtract(const Duration(days: 1)), 20, 0);
      _session(bookId, at, pages, max(5, (pages * 1.6).round()));
      times.add(at);
    }
    return times;
  }

  /// Weekday-morning listening from [start] until [minutes] are logged.
  List<DateTime> _logAudio(int bookId, int minutes, DateTime start, int bookMinutes) {
    final count = max(1, (minutes / 38).ceil());
    final split = _split(minutes, count);
    final times = <DateTime>[];
    var day = DateTime(start.year, start.month, start.day);
    var i = 0;
    while (i < count && !day.isAfter(today)) {
      final weekday = day.weekday < DateTime.saturday;
      if (!_inBreak(day) && weekday && rng.nextDouble() < 0.8) {
        final at = _clampToNow(_at(day, 7, 30 + rng.nextInt(70)));
        if (at != null) {
          _session(bookId, at, 0, split[i], bookMinutes: bookMinutes);
          times.add(at);
          i++;
        }
      }
      day = day.add(const Duration(days: 1));
    }
    if (times.isEmpty) {
      final at = _at(DateTime(start.year, start.month, start.day), 8, 0);
      _session(bookId, at, 0, minutes, bookMinutes: bookMinutes);
      times.add(at);
    }
    return times;
  }

  /// A book read to its end stops on its last page, not the one after it —
  /// the session that finishes a book reads through its stop page.
  void _stopOnLastPage() {
    for (var i = 0; i < sessions.length; i++) {
      final s = sessions[i];
      final total = books[s.bookId - 1].pageCount ?? 0;
      if (s.endPage == null || total <= 0 || s.endPage! <= total) continue;
      sessions[i] = Session(
        bookId: s.bookId,
        pagesRead: s.pagesRead,
        startPage: s.startPage,
        endPage: total,
        durationMinutes: s.durationMinutes,
        date: s.date,
        notes: s.notes,
      );
    }
  }

  /// Takes the time off [bookId]'s session at [at], as logging pages without
  /// a time leaves it.
  void _dropTime(int bookId, DateTime at) {
    final date = at.toIso8601String();
    final i = sessions.indexWhere((s) => s.bookId == bookId && s.date == date);
    if (i < 0) return;
    final s = sessions[i];
    sessions[i] = Session(
      bookId: s.bookId,
      pagesRead: s.pagesRead,
      startPage: s.startPage,
      endPage: s.endPage,
      durationMinutes: null,
      date: s.date,
      notes: s.notes,
    );
  }

  /// The page each print book has been read to, so sessions carry the pages
  /// they started and stopped on.
  final _pageReached = <int, int>{};

  /// Whether a book's sessions carry page numbers, settled by its first one.
  final _numbered = <int, bool>{};

  /// The minutes of each audiobook listened to so far, so sessions carry the
  /// time left when they started and stopped.
  final _minutesPlayed = <int, int>{};

  void _session(int bookId, DateTime at, int pages, int minutes,
      {int bookMinutes = 0}) {
    // Only books started in the last year carry page numbers. Older ones keep
    // a bare count, as sessions logged before page numbers existed do — which
    // is what the "estimated from earlier sessions" start page is for.
    final numbered =
        _numbered[bookId] ??= today.difference(at).inDays < 365;
    int? start, end;
    if (numbered && pages > 0) {
      // Page 1 is the first read; the stop page is the next one to read.
      start = _pageReached[bookId] ?? 1;
      end = start + pages;
      _pageReached[bookId] = end;
    }
    // Audiobooks the same way, as the time left the player showed.
    int? startLeft, endLeft;
    if (numbered && bookMinutes > 0) {
      final played = _minutesPlayed[bookId] ?? 0;
      startLeft = max(0, bookMinutes - played);
      endLeft = max(0, startLeft - minutes);
      _minutesPlayed[bookId] = played + minutes;
    }
    sessions.add(Session(
      bookId: bookId,
      pagesRead: pages,
      startPage: start,
      endPage: end,
      startPosition: startLeft,
      endPosition: endLeft,
      durationMinutes: minutes,
      date: at.toIso8601String(),
      notes: rng.nextDouble() < 0.07 ? _notes[rng.nextInt(_notes.length)] : null,
    ));
  }

  /// Evenings on weekdays, with mornings and lunch breaks mixed in; weekends
  /// spread across the day. Gives the time-of-day charts something to show.
  DateTime _printTime(DateTime day) {
    final r = rng.nextDouble();
    if (day.weekday >= DateTime.saturday) {
      if (r < 0.25) return _at(day, 8 + rng.nextInt(2), rng.nextInt(60));
      if (r < 0.65) return _at(day, 13 + rng.nextInt(4), rng.nextInt(60));
      return _at(day, 20 + rng.nextInt(3), rng.nextInt(60));
    }
    // Now and then up before six, for the Early Bird medal — the same one
    // draw as the 6:30 sittings, so the rest of the library is unchanged.
    if (r < 0.02) return _at(day, 5, 15 + rng.nextInt(40));
    if (r < 0.15) return _at(day, 6, 30 + rng.nextInt(60));
    if (r < 0.3) return _at(day, 12, 10 + rng.nextInt(40));
    return _at(day, 19, 30 + rng.nextInt(250));
  }

  /// Nothing in the future: today's session lands before now or not at all.
  DateTime? _clampToNow(DateTime at) {
    if (at.isBefore(now)) return at;
    final earlier = now.subtract(const Duration(minutes: 30));
    final sameDay = earlier.year == at.year &&
        earlier.month == at.month &&
        earlier.day == at.day;
    return sameDay ? earlier : null;
  }

  /// [total] split into [n] uneven positive parts that sum exactly.
  List<int> _split(int total, int n) {
    if (n <= 0) return const [];
    final weights = List.generate(n, (_) => 0.5 + rng.nextDouble());
    final sum = weights.fold(0.0, (a, b) => a + b);
    final parts = [for (final w in weights) max(1, (total * w / sum).floor())];
    parts[n - 1] += total - parts.fold(0, (a, b) => a + b);
    if (parts[n - 1] < 1) parts[n - 1] = 1;
    return parts;
  }

  bool _inBreak(DateTime day) =>
      breaks.any((b) => !day.isBefore(b.$1) && !day.isAfter(b.$2));

  // ── Books ──────────────────────────────────────────────────────────────────

  void _addBook(
    _Title t,
    int shelf, {
    required DateTime added,
    DateTime? started,
    DateTime? finished,
    bool rated = false,
    double? fixedRating,
    String? fixedReview,
  }) {
    final id = books.length + 1;
    final finishedIndex = books.where((b) => b.shelfId == Shelf.finished).length;

    // A set rating draws nothing from the generator, so the books after it
    // come out as they always have.
    double? rating = fixedRating;
    String? review = fixedReview;
    if (rated && fixedRating == null && finishedIndex % 9 != 4) {
      const pool = [4.0, 4.5, 3.5, 5.0, 4.0, 3.0, 4.5, 5.0, 2.5, 4.0];
      rating = pool[rng.nextInt(pool.length)];
      // Last month's 5★ is the reread's alone, or there'd be no book of the
      // month.
      final lastMonth = DateTime(today.year, today.month - 1);
      if (rating == 5 &&
          finished?.year == lastMonth.year &&
          finished?.month == lastMonth.month) {
        rating = 4.5;
      }
      if (finishedIndex % 3 == 0) {
        review = rating <= 3 ? _lowReview : _reviews[finishedIndex ~/ 3 % _reviews.length];
      }
    }

    // A few books stay bare so the no-cover layouts get exercised too.
    final hasCover = id % 12 != 5;
    final openLibrary = _openLibrary[t.title];
    if (hasCover && openLibrary != null) {
      // default=false makes a missing cover a 404 rather than a blank image.
      coverUrls[id] =
          'https://covers.openlibrary.org/b/id/${openLibrary.$1}-L.jpg?default=false';
    }

    books.add(Book(
      id: id,
      isbn: _isbn(id),
      pricePaid: _price(id, t),
      datePurchased: _purchased(id, t, added)?.toIso8601String(),
      title: t.title,
      author: t.author,
      wordCount: _words(id, t),
      pageCount: t.isAudio || t.pages <= 0 ? null : t.pages,
      rating: rating,
      isFavorite: (rating ?? 0) >= 4.5 && finishedIndex % 3 != 1,
      bookTypeId: t.format,
      dateAdded: added.toIso8601String(),
      dateStarted: started?.toIso8601String(),
      dateFinished: finished?.toIso8601String(),
      userReview: review,
      durationMinutes: t.isAudio && t.minutes > 0 ? t.minutes : null,
      shelfId: shelf,
      coverPath: hasCover ? '$id.jpg' : null,
      openLibraryKey: openLibrary?.$2,
      openLibraryEditionKey: openLibrary?.$3,
      editionPublisher: openLibrary?.$4,
      editionYear: openLibrary?.$5,
      firstPublished: _firstPublished[t.title],
      coverShape: t.isAudio
          ? CoverShape.square
          : CoverShape.portrait,
      narrator: t.narrator,
      // Resolved to a series id by the loader.
      seriesName: t.series,
      seriesPosition: t.position,
      description: _descriptions[t.title],
      language: _language(id, t.title),
    ));
    for (final tag in t.tags) {
      bookTags.add(BookTag(bookId: id, tagId: tagIds[tag]!));
    }
  }

  /// Roughly how many words book [id] has, for three in four of the ones with
  /// pages. From the id, like [_price], never [rng].
  int? _words(int id, _Title t) {
    if (t.isAudio || t.pages <= 0 || id % 4 == 2) return null;
    return t.pages * (255 + id * 7 % 50) ~/ 100 * 100;
  }

  /// What book [id] cost, or null for the one in seven left unpriced, as a
  /// library filled in over time has.
  ///
  /// Worked out from the id, never [rng]: a draw here would shift every
  /// random choice made after it and change the rest of the library.
  double? _price(int id, _Title t) {
    if (id % 7 == 3) return null;
    const prices = {
      _paperback: [9.99, 11.50, 12.99, 14.00, 8.75],
      _hardback: [22.00, 26.99, 24.50, 32.00],
      _ebook: [2.99, 4.99, 0.99, 6.49],
      _audiobook: [14.95, 19.99, 12.50],
    };
    final pool = prices[t.format]!;
    return pool[id % pool.length];
  }

  /// When book [id] was bought, for the one priced book in three that says:
  /// a week to a few months before it was added. Null for the rest, which
  /// count as bought when added. From the id, like [_price], never [rng].
  DateTime? _purchased(int id, _Title t, DateTime added) {
    if (_price(id, t) == null || id % 3 != 1) return null;
    final day = added.subtract(Duration(days: 7 + (id * 13) % 90));
    return DateTime(day.year, day.month, day.day);
  }

  /// An ISBN-13 for book [id], or null for one in four, as for books added
  /// by hand. Made up — 979-0 numbers aren't issued to books — but with a
  /// valid check digit. From the id, never [rng].
  static String? _isbn(int id) {
    if (id % 4 == 3) return null;
    final body = '9790${(id * 7919 % 100000000).toString().padLeft(8, '0')}';
    var sum = 0;
    for (var i = 0; i < 12; i++) {
      sum += int.parse(body[i]) * (i.isEven ? 1 : 3);
    }
    return '$body${(10 - sum % 10) % 10}';
  }

  /// Added to the library a few days to a few weeks before being started.
  DateTime _addedBefore(DateTime started) {
    final day = started.subtract(Duration(days: 1 + rng.nextInt(40)));
    final floor = trackStart.subtract(const Duration(days: 2));
    final d = day.isBefore(floor) ? floor : day;
    return _at(d, 21, rng.nextInt(55));
  }

  static DateTime _at(DateTime day, int hour, int minute) =>
      DateTime(day.year, day.month, day.day, hour, minute);

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
