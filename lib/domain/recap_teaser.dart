import 'package:read_stats/domain/year_wrapped.dart';

/// The figures most worth opening a recap for, on one line: books and whole
/// hours first, then whatever the stretch has in their place. [max] is how
/// many to show.
String recapTeaser({
  required int books,
  required int minutes,
  required int pages,
  required int sessions,
  int max = 2,
}) => [
  if (books > 0) YearWrapped.plural(books, 'book'),
  if (minutes >= 60)
    '${YearWrapped.formatNumber(minutes ~/ 60)}h'
  else if (minutes > 0)
    '${minutes}m',
  if (pages > 0) YearWrapped.plural(pages, 'page'),
  if (sessions > 0) YearWrapped.plural(sessions, 'session'),
].take(max).join(' · ');
