import 'package:flutter/material.dart';

/// Lets the reader cut [text] down to what goes on the image. What it came
/// from isn't changed. Null if closed without applying.
Future<String?> showShareTextSheet({
  required BuildContext context,
  required String title,
  required String note,
  required String text,
  required String original,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _ShareTextSheet(
      title: title,
      note: note,
      text: text,
      original: original,
    ),
  );
}

class _ShareTextSheet extends StatefulWidget {
  final String title;
  final String note;
  final String text;
  final String original;

  const _ShareTextSheet({
    required this.title,
    required this.note,
    required this.text,
    required this.original,
  });

  @override
  State<_ShareTextSheet> createState() => _ShareTextSheetState();
}

class _ShareTextSheetState extends State<_ShareTextSheet> {
  late final _controller = TextEditingController(text: widget.text);

  /// Past this the text is too small to read in a feed.
  static const _maxLength = 600;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      container: true,
                      header: true,
                      child: Text(
                        widget.title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      widget.note,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              ValueListenableBuilder(
                valueListenable: _controller,
                builder: (context, value, _) => FilledButton(
                  onPressed: value.text.trim().isEmpty
                      ? null
                      : () => Navigator.pop(context, value.text.trim()),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            minLines: 4,
            maxLines: 10,
            maxLength: _maxLength,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () =>
                  _controller.text = widget.original.length > _maxLength
                  ? widget.original.substring(0, _maxLength)
                  : widget.original,
              child: const Text('Use the whole review'),
            ),
          ),
        ],
      ),
    );
  }
}
