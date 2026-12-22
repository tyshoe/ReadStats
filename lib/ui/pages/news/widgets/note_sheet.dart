import 'package:flutter/material.dart';
import 'package:read_stats/data/models/app_note.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/news_service.dart';
import 'package:read_stats/ui/pages/news/note_icons.dart';
import 'package:read_stats/ui/pages/news/widgets/note_item_summary.dart';
import 'package:read_stats/ui/pages/news/widgets/note_picture.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:url_launcher/url_launcher.dart';

/// Follows one of [note]'s buttons to its page in the browser.
Future<void> pressNoteButton(AppNote note, NoteButton button) async {
  final url = button.url;
  if (url == null) return;
  AnalyticsService.instance.noteButtonPressed(note.id);
  var opened = false;
  try {
    opened = await launchUrl(url, mode: LaunchMode.externalApplication);
  } catch (_) {
    // Said below, as when it reports failure itself.
  }
  if (!opened) AppSnackbar.show('Could not open the link', isError: true);
}

/// Shows [note]'s sheet. True if the reader asked for the rest of it, which
/// only a note with a page has.
Future<bool> showNoteSheet(BuildContext context, AppNote note) async {
  // One that ends with its sheet has been read once that has been seen.
  if (!note.hasPage) NewsService.instance.markRead([note]);
  final pressed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _NoteSheet(note: note),
  );
  if (pressed != true) return false;
  if (note.hasPage) return true;
  final button = note.button;
  if (button != null) await pressNoteButton(note, button);
  return false;
}

class _NoteSheet extends StatelessWidget {
  final AppNote note;

  const _NoteSheet({required this.note});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final button = note.button;
    final leads = note.hasPage || button?.url != null;
    // The most a reader who only closes it should know.
    final items = note.items.take(3).toList();

    return SingleChildScrollView(
      child: Stack(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (note.pictures.isNotEmpty)
                NoteHeader(note: note, fanHeight: items.isEmpty ? 256 : 208)
              else
                Padding(
                  padding: const EdgeInsets.only(top: 44),
                  child: Center(
                    child: CircleAvatar(
                      radius: 36,
                      backgroundColor: cs.primary.withValues(alpha: 0.15),
                      child: Icon(note.kind.icon, size: 36, color: cs.primary),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  24,
                  16,
                  16 + MediaQuery.paddingOf(context).bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      note.title,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (items.isEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        note.summary,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                    for (final item in items)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: MergeSemantics(
                          child: NoteItemSummary(item: item),
                        ),
                      ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      iconAlignment: IconAlignment.end,
                      icon: !note.hasPage && button?.url != null
                          ? const Icon(Icons.open_in_new, size: 18)
                          : null,
                      label: Text(
                        note.hasPage
                            ? 'See everything'
                            : button?.label ?? 'Close',
                      ),
                      onPressed: () => Navigator.pop(context, true),
                    ),
                    if (leads) ...[
                      const SizedBox(height: 4),
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          foregroundColor: cs.onSurfaceVariant,
                        ),
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Close'),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            top: 12,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurfaceVariant.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
