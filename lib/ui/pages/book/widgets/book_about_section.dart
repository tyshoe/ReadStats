import 'package:flutter/material.dart';
import 'package:read_stats/ui/pages/book/widgets/detail_section.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// What the book is about: its description, a few lines at first and the
/// whole of it on tap.
class BookAboutSection extends StatefulWidget {
  final String description;

  const BookAboutSection({super.key, required this.description});

  @override
  State<BookAboutSection> createState() => _BookAboutSectionState();
}

class _BookAboutSectionState extends State<BookAboutSection> {
  static const _collapsedLines = 5;

  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(height: 1.45);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DetailHeading('About'),
        LayoutBuilder(
          builder: (context, constraints) {
            // Whether the text runs past the collapsed lines at this width —
            // a short description gets no "More".
            final painter = TextPainter(
              text: TextSpan(text: widget.description, style: style),
              maxLines: _collapsedLines,
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
            )..layout(maxWidth: constraints.maxWidth - 28);
            final long = painter.didExceedMaxLines;
            painter.dispose();
            return DetailCard(
              onTap: long ? () => setState(() => _expanded = !_expanded) : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedSize(
                    duration: motionDuration(
                      context,
                      const Duration(milliseconds: 200),
                    ),
                    alignment: Alignment.topCenter,
                    child: Text(
                      widget.description,
                      style: style,
                      maxLines: _expanded ? null : _collapsedLines,
                      overflow: _expanded
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                    ),
                  ),
                  if (long) ...[
                    const SizedBox(height: 6),
                    Text(
                      _expanded ? 'Less' : 'More',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.accentText,
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
