import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:read_stats/data/models/top_books_layout.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/gallery_save_service.dart';
import 'package:read_stats/data/services/top_books_store.dart';
import 'package:read_stats/ui/pages/book/widgets/book_share_card.dart'
    show CheckerboardBackground;
import 'package:read_stats/ui/pages/profile/widgets/top_books_grid.dart';
import 'package:read_stats/ui/widgets/share_action.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';

/// The cards' layout width: 1080 px at 3×.
const double _kCardWidth = 360;

const double _kPixelRatio = 3;

/// Draws one card in a theme.
typedef _CardBuilder = Widget Function(bool dark, bool transparent);

/// Shares a ranked list as an image: the covers as the card lays them out,
/// under "Top books · 2026" (or all time).
Future<void> showTopBooksShareSheet({
  required BuildContext context,
  required String listKey,
  required List<Map<String, dynamic>> books,
  required TopBooksLayout layout,
  required Color accent,
}) {
  final allTime = listKey == TopBooksStore.allTime;
  // Only what's ranked, up to what the card shows: no empty slots.
  final shown = books.take(layout.places).toList();
  return _showCardsSheet(
    context: context,
    name: 'top_books_${allTime ? 'all_time' : listKey}',
    text: allTime ? 'My top books of all time.' : 'My top books of $listKey.',
    content: 'top_books',
    books: shown,
    card: (dark, transparent) => _ShareCard(
        eyebrow: 'TOP BOOKS',
        title: allTime ? 'All time' : listKey,
        accent: accent,
        dark: dark,
        transparent: transparent,
        child: TopBooksGrid(
          books: shown,
          layout: layout,
          accent: accent,
          slots: shown.length,
        ),
      ),
  );
}

enum _CardTheme { dark, light, transparent }

/// Pick dark, light or transparent, then Save or Share — the recap and book
/// sheets' choices. The card is drawn off-screen at full size for the image,
/// so what's saved doesn't depend on the preview's size.
Future<void> _showCardsSheet({
  required BuildContext context,
  required String name,
  required String text,
  required String content,
  required List<Map<String, dynamic>> books,
  required _CardBuilder card,
}) {
  final theme = Theme.of(context);

  Future<Uint8List?> capture(
    BuildContext context,
    _CardTheme selected,
  ) async {
    // Covers are files; decode them first so the off-screen frames paint
    // with their art.
    await Future.wait([
      for (final b in books)
        if ((b['cover_path'] as String?)?.isNotEmpty == true)
          precacheImage(
            FileImage(File(b['cover_path'] as String)),
            context,
            onError: (_, _) {},
          ),
    ]);
    if (!context.mounted) return null;
    return ScreenshotController().captureFromLongWidget(
      MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.noScaling,
          disableAnimations: true,
        ),
        child: SizedBox(
          width: _kCardWidth,
          child: card(
            selected != _CardTheme.light,
            selected == _CardTheme.transparent,
          ),
        ),
      ),
      context: context,
      pixelRatio: _kPixelRatio,
      constraints: const BoxConstraints(maxWidth: _kCardWidth),
      delay: const Duration(milliseconds: 120),
    );
  }

  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) {
      final appIsDark = Theme.of(context).brightness == Brightness.dark;
      var selected = appIsDark ? _CardTheme.dark : _CardTheme.light;
      var isSaving = false;
      var isSharing = false;
      var saved = false;
      String? error;
      final media = MediaQuery.of(context);
      final width = media.size.width - 32;
      final slot = math.min(
        width * 1.5,
        math.max(
          320.0,
          media.size.height - media.padding.top - media.padding.bottom - 280,
        ),
      );

      return StatefulBuilder(
        builder: (context, setState) {
          final transparent = selected == _CardTheme.transparent;
          final dark = selected != _CardTheme.light;

          Widget preview() {
            final shown = SizedBox(
              width: _kCardWidth,
              child: card(dark, transparent),
            );
            return FittedBox(
              fit: BoxFit.contain,
              child: transparent
                  ? Stack(
                      children: [
                        Positioned.fill(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: const CheckerboardBackground(
                              squareSize: 14,
                            ),
                          ),
                        ),
                        shown,
                      ],
                    )
                  : shown,
            );
          }

          Future<void> run({required bool share}) async {
            setState(() {
              share ? isSharing = true : isSaving = true;
              error = null;
            });
            var ok = false;
            try {
              final bytes = await capture(context, selected);
              if (bytes != null) {
                if (share) {
                  final dir = await getTemporaryDirectory();
                  final path = '${dir.path}/$name.png';
                  await File(path).writeAsBytes(bytes);
                  AnalyticsService.instance.shared(content);
                  await SharePlus.instance.share(
                    ShareParams(files: [XFile(path)], text: text),
                  );
                  ok = true;
                } else {
                  ok = await saveImageToGallery(
                    bytes,
                    name: '${name}_${DateTime.now().millisecondsSinceEpoch}',
                  );
                }
              }
            } catch (_) {
              ok = false;
            }
            if (!context.mounted) return;
            setState(() {
              isSaving = false;
              isSharing = false;
              if (!share) saved = ok;
              if (!ok) {
                error = share
                    ? 'Failed to share. Please try again.'
                    : 'Failed to save. Please try again.';
              }
            });
            if (ok && !share) {
              Future.delayed(const Duration(milliseconds: 1400), () {
                if (context.mounted) Navigator.pop(context);
              });
            }
          }

          final busy = isSaving || isSharing || saved;
          final sheetBg =
              appIsDark ? const Color(0xFF1E1E1E) : const Color(0xFFE8E8E8);
          return Container(
            decoration: BoxDecoration(
              color: sheetBg,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Container(
                      height: 4,
                      width: 40,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurfaceVariant
                            .withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: slot,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: preview(),
                    ),
                  ),
                  if (transparent) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Saves as PNG with transparency',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final t in _CardTheme.values) ...[
                        if (t != _CardTheme.dark) const SizedBox(width: 16),
                        _ThemeCircle(
                          selected: selected == t,
                          onTap: () => setState(() => selected = t),
                          child: switch (t) {
                            _CardTheme.dark => Container(
                              decoration: const BoxDecoration(
                                color: Color(0xFF121212),
                                shape: BoxShape.circle,
                              ),
                            ),
                            _CardTheme.light => Container(
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                            _CardTheme.transparent => const ClipOval(
                              child: CheckerboardBackground(squareSize: 12),
                            ),
                          },
                        ),
                      ],
                    ],
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        error!,
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: theme.colorScheme.error),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      ShareAction(
                        icon: FluentIcons.arrow_download_16_filled,
                        label: 'Save',
                        theme: theme,
                        isLoading: isSaving,
                        isSuccess: saved,
                        onTap: busy ? null : () => run(share: false),
                      ),
                      ShareAction(
                        icon: FluentIcons.share_16_filled,
                        label: 'Share',
                        theme: theme,
                        isLoading: isSharing,
                        onTap: busy ? null : () => run(share: true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// The image: a small eyebrow over the year or "All time", the [child], and
/// the wordmark. Drawn in the
/// card's own colours, not the app's.
class _ShareCard extends StatelessWidget {
  final String eyebrow;
  final String title;
  final Color accent;
  final bool dark;
  final bool transparent;
  final Widget child;

  const _ShareCard({
    required this.eyebrow,
    required this.title,
    required this.accent,
    required this.dark,
    required this.transparent,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final bg = transparent
        ? Colors.black.withValues(alpha: 0.28)
        : dark
        ? const Color(0xFF141414)
        : Colors.white;
    final fg = dark ? Colors.white : const Color(0xFF111827);
    final muted = dark
        ? Colors.white.withValues(alpha: 0.58)
        : const Color(0xFF6B7280);
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: dark ? Brightness.dark : Brightness.light,
    ).copyWith(
      onSurface: fg,
      onSurfaceVariant: muted,
      surfaceContainerHighest: dark
          ? Colors.white.withValues(alpha: 0.10)
          : const Color(0xFFE9EAEC),
    );

    return Theme(
      data: ThemeData(colorScheme: scheme),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              eyebrow,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.6,
                color: accent,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
            const SizedBox(height: 12),
            child,
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Image.asset(
                  'assets/icon/readstats_white.png',
                  width: 24,
                  height: 24,
                  color: fg.withValues(alpha: 0.85),
                ),
                const SizedBox(width: 5),
                Text(
                  'ReadStats',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: fg.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One of the three theme swatches, ringed when selected.
class _ThemeCircle extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  const _ThemeCircle({
    required this.selected,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurface.withValues(alpha: 0.25),
            width: selected ? 2 : 1,
          ),
        ),
        child: child,
      ),
    );
  }
}
