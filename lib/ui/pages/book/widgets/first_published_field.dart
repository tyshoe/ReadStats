import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/ui/widgets/field_decoration.dart';

/// Fills [controller] with the year a looked-up book first came out: search's
/// year at once, then the year its editions agree on (see
/// [BookSearchService.firstPublishedYear]) a moment later. Either may replace
/// what an earlier lookup put there, never what the reader typed.
class FirstPublishedFiller {
  final TextEditingController controller;
  FirstPublishedFiller(this.controller);

  /// What a lookup last put in the field.
  String? _filled;

  /// Counts lookups, so only the latest one's answer lands.
  int _request = 0;

  bool get _readerTyped {
    final typed = controller.text.trim();
    return typed.isNotEmpty && typed != _filled;
  }

  /// Search's year, shown while the better one is fetched.
  void guess(int? year) {
    if (year == null || _readerTyped) return;
    controller.text = _filled = '$year';
  }

  /// Looks up the work's year and puts it in the field.
  Future<void> fetch(String? workKey) async {
    final request = ++_request;
    final year = await BookSearchService.firstPublishedYear(workKey);
    if (year == null || request != _request || _readerTyped) return;
    controller.text = _filled = '$year';
  }

  /// Forgets earlier lookups, as when the form is cleared for the next book.
  void reset() {
    _filled = null;
    _request++;
  }
}

/// The year the book first came out — filled from Open Library, which
/// sometimes has it wrong, so the reader can put it right. A series' release
/// order is checked against it.
class FirstPublishedField extends StatelessWidget {
  final TextEditingController controller;

  const FirstPublishedField({super.key, required this.controller});

  /// The year in [controller], or null if it isn't one.
  static int? yearOf(TextEditingController controller) {
    final year = int.tryParse(controller.text.trim());
    return year == null || year <= 0 ? null : year;
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(4),
      ],
      decoration: filledFieldDecoration(Theme.of(context)).copyWith(
        labelText: 'First published',
        hintText: 'Year',
      ),
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
    );
  }
}
