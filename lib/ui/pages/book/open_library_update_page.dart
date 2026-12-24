import 'dart:io';

import 'package:flutter/material.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/data/services/open_library_update_service.dart';
import 'package:read_stats/ui/themes/app_theme.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/edition_completeness.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// What the reader chose: the changes to make, and the lookup they came
/// from (its edition and work are linked when they're applied).
typedef OpenLibraryUpdateChoice = ({
  OpenLibraryUpdate update,
  List<DetailChange> chosen,
});

/// Opens the update page for [book] — a book row, or the edit form's fields
/// in that shape; [coverPath] is the cover it shows now, if any. Returns
/// the changes chosen, or null if the reader backed out or took none.
Future<OpenLibraryUpdateChoice?> openOpenLibraryUpdate({
  required BuildContext context,
  required Map<String, dynamic> book,
  String? coverPath,
  int? coverShape,
}) {
  return Navigator.of(context).push<OpenLibraryUpdateChoice>(
    MaterialPageRoute(
      settings: FullWidthPage.settings,
      builder: (_) => OpenLibraryUpdatePage(
        book: book,
        coverPath: coverPath,
        coverShape: coverShape,
      ),
    ),
  );
}

/// Looks a book up on Open Library and lists what differs, for the reader
/// to choose from, in two groups:
///
/// * **Changed** — Open Library has something other than what the reader
///   has. First, as what most needs a look, keeping the reader's: replacing
///   their own data is always their choice.
/// * **New** — details the book doesn't have yet. Ticked, since adding them
///   takes nothing away.
///
/// The defaults are what most readers want, so the usual visit is one tap
/// on the button at the bottom, which says exactly what it will do.
class OpenLibraryUpdatePage extends StatefulWidget {
  final Map<String, dynamic> book;
  final String? coverPath;
  final int? coverShape;

  const OpenLibraryUpdatePage({
    super.key,
    required this.book,
    this.coverPath,
    this.coverShape,
  });

  @override
  State<OpenLibraryUpdatePage> createState() => _OpenLibraryUpdatePageState();
}

class _OpenLibraryUpdatePageState extends State<OpenLibraryUpdatePage> {
  OpenLibraryUpdate? _update;
  String? _error;
  final _chosen = <DetailChange>{};

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('open_library_update');
    _check();
  }

  Future<void> _check() async {
    setState(() {
      _error = null;
      _update = null;
    });
    try {
      final update = await OpenLibraryUpdate.check(
        widget.book,
        hasCover: widget.coverPath != null,
      );
      if (!mounted) return;
      setState(() {
        _update = update;
        _chosen
          ..clear()
          ..addAll(update.changes.where((c) => c.adds));
      });
    } on BookSearchException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// Takes every change in [group], or none if all are taken.
  void _toggleAll(List<DetailChange> group) => setState(() {
    if (group.every(_chosen.contains)) {
      _chosen.removeAll(group);
    } else {
      _chosen.addAll(group);
    }
  });

  void _apply() {
    final update = _update!;
    Navigator.pop<OpenLibraryUpdateChoice>(context, (
      update: update,
      // In the page's order, not the order they were chosen.
      chosen: update.changes.where(_chosen.contains).toList(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final update = _update;
    final changes = update?.changes ?? const <DetailChange>[];
    final changed = [
      for (final c in changes)
        if (!c.adds) c,
    ];
    final added = [
      for (final c in changes)
        if (c.adds) c,
    ];

    final Widget body;
    if (_error != null) {
      body = _Message(
        icon: Icons.cloud_off,
        title: "Couldn't reach Open Library",
        text: _error!,
        action: FilledButton.tonal(
          style: AppTheme.tonalButton(context),
          onPressed: _check,
          child: const Text('Try again'),
        ),
      );
    } else if (update == null) {
      body = const _Message(
        icon: null,
        title: 'Checking Open Library…',
        text: 'Looking up the edition, its work, series and description.',
      );
    } else if (update.notFound) {
      body = const _Message(
        icon: Icons.search_off,
        title: 'Not on Open Library',
        text:
            "Open Library has no record of this book's edition or ISBN. "
            'Choose its edition when editing the book to link it.',
      );
    } else if (changes.isEmpty) {
      body = _Message(
        icon: Icons.check_circle,
        title: 'Up to date',
        text: 'This book already has everything Open Library knows.',
        header: _ComparedWith(update: update),
      );
    } else {
      Widget row(DetailChange c) => _ChangeRow(
        key: ObjectKey(c),
        change: c,
        chosen: _chosen.contains(c),
        onChanged: (use) => setState(() {
          if (use) {
            _chosen.add(c);
          } else {
            _chosen.remove(c);
          }
        }),
        coverPath: widget.coverPath,
        coverShape: widget.coverShape,
      );
      body = ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          _ComparedWith(update: update),
          if (changed.isNotEmpty) ...[
            _SectionHeader(
              icon: Icons.swap_horiz,
              color: theme.colorScheme.tertiary,
              title: 'Changed',
              count: changed.length,
              note:
                  'Open Library has something different. Pick which to '
                  'keep — yours stays unless you choose theirs.',
              toggleLabel: changed.every(_chosen.contains)
                  ? 'Keep all yours'
                  : 'Use all theirs',
              onToggleAll: () => _toggleAll(changed),
            ),
            ...changed.map(row),
          ],
          if (added.isNotEmpty) ...[
            if (changed.isNotEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Divider(height: 1),
              ),
            _SectionHeader(
              icon: Icons.add_circle,
              color: theme.colorScheme.primary,
              title: 'New',
              count: added.length,
              note: "Details your book doesn't have yet.",
              toggleLabel: added.every(_chosen.contains)
                  ? 'Skip all'
                  : 'Add all',
              onToggleAll: () => _toggleAll(added),
            ),
            ...added.map(row),
          ],
        ],
      );
    }

    // The one button: what it will do, or Done when there's nothing to.
    final Widget? button;
    if (update == null && _error == null) {
      button = null; // still checking
    } else if (changes.isEmpty) {
      button = FilledButton(
        onPressed: () => Navigator.pop(context),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        child: const Text('Done'),
      );
    } else {
      final n = _chosen.length;
      button = FilledButton(
        onPressed: n == 0 ? null : _apply,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        child: Text(
          n == 0
              ? 'Nothing chosen'
              : 'Apply $n ${n == 1 ? 'change' : 'changes'}',
        ),
      );
    }

    return Scaffold(
      appBar: GutteredAppBar(
        child: AppBar(
        centerTitle: false,
        title: const Text('Update from Open Library'),
      ),
      ),
      body: PageFrame(
        child: Column(
        children: [
          Expanded(child: body),
          if (button != null)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: button,
              ),
            ),
        ],
        ),
      ),
    );
  }
}

// ── Compared with ──────────────────────────────────────────────────────────

/// Which Open Library record the book was compared with: the edition's
/// cover, publisher, year, format, language and ISBN — or the work alone,
/// for a book linked to no edition.
class _ComparedWith extends StatelessWidget {
  final OpenLibraryUpdate update;

  const _ComparedWith({required this.update});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = cs.onSurfaceVariant;
    final edition = update.edition;
    final facts = edition == null
        ? const <String>[]
        : [
            if (edition.summary.isNotEmpty) edition.summary,
            ?edition.languageName,
            if (edition.isbn case final isbn?) 'ISBN $isbn',
          ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Material(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Thumb(
                child: edition?.thumbnailUrl == null
                    ? Icon(Icons.auto_stories, color: muted)
                    : Image.network(
                        edition!.thumbnailUrl!,
                        excludeFromSemantics: true,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            Icon(Icons.auto_stories, color: muted),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      edition == null
                          ? 'Compared with the work'
                          : 'Compared with this edition',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      edition == null
                          ? 'Every edition of this book'
                          : edition.title.isEmpty
                          ? 'Untitled edition'
                          : edition.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    for (final fact in facts)
                      Text(fact, style: theme.textTheme.bodyMedium),
                    if (edition != null) ...[
                      const SizedBox(height: 8),
                      EditionCompletenessBadge(edition: edition),
                    ],
                    if (update.otherFormat case final other?)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info, size: 16, color: cs.tertiary),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                "Open Library's edition for this book is "
                                '${_withArticle(other.formatLabel!)}, not your '
                                "format, so only the book's own details are "
                                'compared. To update the rest, choose your '
                                'edition when editing the book.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Section header ─────────────────────────────────────────────────────────

/// "Changed 3" or "New 5", what the group means, and one button that sets
/// the whole group.
class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final int count;
  final String note;
  final String toggleLabel;
  final VoidCallback onToggleAll;

  const _SectionHeader({
    required this.icon,
    required this.color,
    required this.title,
    required this.count,
    required this.note,
    required this.toggleLabel,
    required this.onToggleAll,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 8),
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              TextButton(onPressed: onToggleAll, child: Text(toggleLabel)),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              note,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Change rows ────────────────────────────────────────────────────────────

/// One change. A changed detail is a choice between two options — the
/// reader's and Open Library's — each with a radio, the kept one outlined
/// in the accent. A new one is a single tick: add it or not. Long text
/// opens with Show all.
class _ChangeRow extends StatefulWidget {
  final DetailChange change;

  /// Open Library's value will be used.
  final bool chosen;
  final ValueChanged<bool> onChanged;
  final String? coverPath;
  final int? coverShape;

  const _ChangeRow({
    super.key,
    required this.change,
    required this.chosen,
    required this.onChanged,
    required this.coverPath,
    required this.coverShape,
  });

  @override
  State<_ChangeRow> createState() => _ChangeRowState();
}

class _ChangeRowState extends State<_ChangeRow> {
  bool _expanded = false;

  static const _collapsedLines = 4;

  /// Text long enough to clip: a description, mostly.
  static bool _isLong(String? text) =>
      text != null && (text.length > 220 || '\n'.allMatches(text).length > 2);

  Widget _yourCover() => Image.file(File(widget.coverPath!), excludeFromSemantics: true, fit: BoxFit.cover);

  Widget _theirCover(Color muted) => Image.network(
    widget.change.value as String,
    excludeFromSemantics: true,
    fit: BoxFit.cover,
    loadingBuilder: (context, child, progress) => progress == null
        ? child
        : const Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
    errorBuilder: (_, _, _) => Icon(Icons.broken_image, color: muted),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = cs.onSurfaceVariant;
    final change = widget.change;
    final chosen = widget.chosen;
    final isCover = change.detail == BookDetail.cover;
    final long = _isLong(change.current) || _isLong(change.proposed);
    final lines = _expanded ? null : _collapsedLines;

    final moreToggle = !long
        ? null
        : Semantics(
          container: true,
          button: true,
          expanded: _expanded,
          child: GestureDetector(
              // Its own tap: reading more doesn't change the choice.
              onTap: () => setState(() => _expanded = !_expanded),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _expanded ? 'Show less' : 'Show all',
                  style: theme.textTheme.labelLarge?.copyWith(color: cs.accentText),
                ),
              ),
            ),
        );

    final label = Text(
      change.label,
      style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
    );

    // ── New: one tick ──
    if (change.adds) {
      return Semantics(
        checked: chosen,
        child: InkWell(
          onTap: () => widget.onChanged(!chosen),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  chosen ? Icons.check_box : Icons.check_box_outline_blank,
                  color: chosen ? cs.primary : muted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label,
                      const SizedBox(height: 6),
                      if (isCover)
                        _Thumb(
                          width: 120,
                          kept: chosen,
                          child: _theirCover(muted),
                        )
                      else
                        Text(
                          change.proposed,
                          maxLines: lines,
                          overflow: _expanded
                              ? TextOverflow.visible
                              : TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: chosen ? null : muted,
                          ),
                        ),
                      ?moreToggle,
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // ── Changed: pick one ──
    final Widget options;
    if (isCover) {
      options = LayoutBuilder(
        builder: (context, constraints) {
          const gap = 16.0;
          final width = ((constraints.maxWidth - gap) / 2).clamp(0.0, 150.0);
          Widget option(bool theirs) => Expanded(
            child: _CoverOption(
              label: theirs ? 'Open Library' : 'Yours',
              spoken: theirs ? "Open Library's cover" : 'Your cover',
              selected: chosen == theirs,
              onTap: () => widget.onChanged(theirs),
              child: _Thumb(
                width: width,
                kept: chosen == theirs,
                shape: theirs ? null : widget.coverShape,
                child: theirs || widget.coverPath == null
                    ? _theirCover(muted)
                    : _yourCover(),
              ),
            ),
          );
          // Bottom-aligned: covers of different shapes keep their radios
          // level.
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              option(false),
              const SizedBox(width: gap),
              option(true),
            ],
          );
        },
      );
    } else {
      options = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TextOption(
            label: 'Yours',
            value: change.current!,
            selected: !chosen,
            maxLines: lines,
            onTap: () => widget.onChanged(false),
          ),
          const SizedBox(height: 8),
          _TextOption(
            label: 'Open Library',
            value: change.proposed,
            selected: chosen,
            maxLines: lines,
            onTap: () => widget.onChanged(true),
          ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [label, const SizedBox(height: 8), options, ?moreToggle],
      ),
    );
  }
}

/// The radio and its caption, shared by both kinds of option.
class _RadioLabel extends StatelessWidget {
  final String label;
  final bool selected;

  const _RadioLabel({required this.label, required this.selected});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
          size: 20,
          color: selected ? cs.accentText : cs.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: selected ? cs.accentText : cs.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

/// One side of a changed text detail, as a card to tap: its radio and
/// whose it is on top, the value below. The kept one is outlined and
/// tinted; the other is muted.
class _TextOption extends StatelessWidget {
  final String label;
  final String value;
  final bool selected;
  final int? maxLines;
  final VoidCallback onTap;

  const _TextOption({
    required this.label,
    required this.value,
    required this.selected,
    required this.maxLines,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final radius = BorderRadius.circular(12);
    const fade = Duration(milliseconds: 150);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: AnimatedContainer(
        duration: fade,
        decoration: BoxDecoration(
          color: cs.primaryContainer.withValues(alpha: selected ? 0.35 : 0),
          borderRadius: radius,
        ),
        // In the foreground, so the thicker kept outline doesn't nudge the
        // text.
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: selected ? cs.primary : cs.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _RadioLabel(label: label, selected: selected),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.only(left: 26),
                    child: Text(
                      value,
                      maxLines: maxLines,
                      overflow: maxLines == null
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: selected ? null : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One side of a changed cover: the cover, with its radio below.
class _CoverOption extends StatelessWidget {
  final String label;

  /// [label] with what the picture adds, for screen readers.
  final String spoken;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  const _CoverOption({
    required this.label,
    required this.spoken,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Semantics(
          label: spoken,
          excludeSemantics: true,
          child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: selected ? 1 : 0.55,
                child: child,
              ),
              const SizedBox(height: 8),
              _RadioLabel(label: label, selected: selected),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

/// A cover [width] wide, outlined in the accent when it's the one that
/// will be kept. [shape] is the book's own for its cover; Open Library's
/// are portrait.
class _Thumb extends StatelessWidget {
  final Widget child;
  final double width;
  final bool kept;
  final int? shape;

  const _Thumb({
    required this.child,
    this.width = 60,
    this.kept = false,
    this.shape,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: width / CoverShape.aspectRatio(shape ?? CoverShape.portrait),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: kept ? cs.primary : Colors.transparent,
          width: 2.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// A whole-page state in place of the list: checking, up to date, not
/// found, offline. A null [icon] shows a spinner.
class _Message extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String text;
  final Widget? action;

  /// Shown above, as the up-to-date state shows what it compared with.
  final Widget? header;

  const _Message({
    required this.icon,
    required this.title,
    required this.text,
    this.action,
    this.header,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?header,
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon == null)
                    const SizedBox(
                      width: 36,
                      height: 36,
                      child: CircularProgressIndicator(),
                    )
                  else
                    Icon(icon, size: 48, color: muted),
                  const SizedBox(height: 16),
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    text,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                  ),
                  if (action != null) ...[const SizedBox(height: 16), action!],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "a paperback", "an ebook".
String _withArticle(String format) {
  final word = format.toLowerCase();
  return '${'aeiou'.contains(word[0]) ? 'an' : 'a'} $word';
}
