import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/data/utils/money.dart';
import 'package:read_stats/ui/pages/book/widgets/detail_section.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/book_type.dart';
import 'package:read_stats/ui/widgets/large_text.dart';

/// The facts about the copy, two to a row.
class BookDetailsSection extends StatelessWidget {
  final Map<String, dynamic> book;
  final SettingsViewModel settingsViewModel;

  /// "320 pages" or "9h 5m", if known.
  final String? length;
  final VoidCallback onEdit;

  const BookDetailsSection({
    super.key,
    required this.book,
    required this.settingsViewModel,
    required this.length,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final f = DateFormat(settingsViewModel.defaultDateFormatNotifier.value);
    final isAudio = book['book_type_id'] == BookType.audiobook;
    final (_, type) = bookTypeDetails(book['book_type_id'] as int?);
    final words = (book['word_count'] as int?) ?? 0;
    final added = DetailFormat.parse(book['date_added']);
    final narrator = isAudio ? (book['narrator'] as String? ?? '').trim() : '';
    final isbn = (book['isbn'] as String? ?? '').trim();
    // The edition's, kept when one was picked; either may be missing.
    final publisher = (book['edition_publisher'] as String? ?? '').trim();
    final year = book['edition_year'] as int?;
    // When the book first came out, any edition; the edition's own year
    // follows its publisher, and isn't repeated when it's the same.
    final firstPublished = book['first_published'] as int?;
    final language = book['language'] as String?;

    String? paid;
    if (settingsViewModel.spendingEnabledNotifier.value) {
      final price = (book['price_paid'] as num?)?.toDouble();
      if (price != null) {
        final bought = DetailFormat.parse(book['date_purchased']);
        paid = [
          Money.format(price, settingsViewModel.currencyNotifier.value),
          if (bought != null) f.format(bought),
        ].join(' · ');
      }
    }

    // Text worth pasting elsewhere is copied on a long press; the ISBN,
    // what people copy most, also on a tap, with an icon saying so.
    final cells = <(String, String, {bool copy})>[
      ('Format', type, copy: false),
      if (length case final l?) (isAudio ? 'Length' : 'Pages', l, copy: false),
      if (!isAudio && words > 0)
        ('Words', DetailFormat.number(words), copy: false),
      if (narrator.isNotEmpty) ('Narrator', narrator, copy: true),
      if (firstPublished != null)
        ('First published', '$firstPublished', copy: false),
      if (publisher.isNotEmpty) ('Publisher', publisher, copy: true),
      if (year != null && year != firstPublished)
        ('Published', '$year', copy: false),
      if (isbn.isNotEmpty) ('ISBN', isbn, copy: true),
      if (language != null && language.isNotEmpty)
        ('Language', BookEdition.languageNameOf(language), copy: false),
      if (added != null) ('Added', f.format(added), copy: false),
      if (paid != null) ('Paid', paid, copy: false),
    ];
    final columns = hasLargeText(context) ? 1 : 2;
    final label = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
    );
    final value = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailHeading('Details', trailing: 'Edit', onTrailing: onEdit),
        DetailCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var r = 0; r < cells.length; r += columns) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = r; i < r + columns; i++)
                      Expanded(
                        child: i < cells.length
                            ? _cell(cells[i], label, value, cs)
                            : const SizedBox(),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _cell(
    (String, String, {bool copy}) cell,
    TextStyle? label,
    TextStyle? value,
    ColorScheme cs,
  ) {
    final (name, text, :copy) = cell;
    final isIsbn = name == 'ISBN';
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: label),
          const SizedBox(height: 1),
          Row(
            children: [
              Flexible(
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: value,
                ),
              ),
              if (isIsbn) ...[
                const SizedBox(width: 6),
                Icon(Icons.content_copy, size: 14, color: cs.onSurfaceVariant),
              ],
            ],
          ),
        ],
      ),
    );
    // Each detail read by itself, or the ISBN's tap would claim them all.
    if (!copy) return Semantics(container: true, child: content);
    return Semantics(
      container: true,
      button: isIsbn,
      hint: isIsbn ? 'Copies it' : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: isIsbn ? () => copyDetail(name, text) : null,
        onLongPress: () => copyDetail(name, text),
        child: content,
      ),
    );
  }
}
