import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:google_fonts/google_fonts.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/ui/pages/library/widgets/book_row.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

class FontSelectionPage extends StatefulWidget {
  final SettingsViewModel settingsViewModel;

  const FontSelectionPage({
    super.key,
    required this.settingsViewModel,
  });

  @override
  State<FontSelectionPage> createState() => _FontSelectionPageState();
}

class _FontSelectionPageState extends State<FontSelectionPage> {
  static const List<String> _fonts = [
    'Roboto',
    'Inter',
    'Poppins',
    'Montserrat',
    'Raleway',
    'Playfair Display',
    'Merriweather',
    'Lora',
    'EB Garamond',
  ];

  // A handful of sample tags; three are picked at random so the preview reads
  // like a real, fully-populated library row rather than a bare sample.
  static const List<String> _tagPool = [
    'Strategy',
    'Classic',
    'Philosophy',
    'Nonfiction',
    'History',
    'War',
    'Leadership',
  ];

  String? _coverPath;
  late final List<String> _tags;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('font');
    _tags = (_tagPool.toList()..shuffle()).take(3).toList();
    _prepareCover();
  }

  // BookRow renders covers via Image.file, so the bundled cover asset has to
  // live on disk to show up. Copy it into app storage once and reuse it.
  Future<void> _prepareCover() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File(p.join(dir.path, 'font_preview_cover.jpg'));
      if (!await file.exists()) {
        final bytes = await rootBundle.load('assets/images/art_of_war.jpg');
        await file.writeAsBytes(bytes.buffer.asUint8List());
      }
      if (mounted) setState(() => _coverPath = file.path);
    } catch (_) {
      // Non-fatal: the preview simply renders without a cover.
    }
  }

  Map<String, dynamic> get _sampleBook => {
        'title': 'The Art of War',
        'author': 'Sun Tzu',
        'book_type_id': 1,
        'is_favorite': 1,
        'rating': 4.5,
        'date_started': '2024-08-16',
        'date_finished': '2024-08-24',
        if (_coverPath != null) 'cover_path': _coverPath,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    // On a tablet wide enough, the preview stays in view beside the fonts
    // rather than above them.
    final twoColumns = PageFrame.twoColumns(context);
    final contentWidth = twoColumns
        ? PageFrame.maxTwoColumnWidth
        : PageFrame.maxPageWidth;

    return Scaffold(
      appBar: GutteredAppBar(
        maxWidth: contentWidth,
        child: AppBar(
        title: const Text('Font Style'),
        backgroundColor: colors.surfaceContainer,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      ),
      backgroundColor: theme.scaffoldBackgroundColor,
      body: PageFrame(
        maxWidth: contentWidth,
        child: ValueListenableBuilder<String>(
        valueListenable: widget.settingsViewModel.selectedFontNotifier,
        builder: (context, selectedFont, _) {
            final preview = Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PREVIEW',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.mutedText,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Theme(
                      data: theme.copyWith(
                        textTheme: GoogleFonts.getTextTheme(selectedFont, theme.textTheme),
                      ),
                      child: BookRow(
                        book: _sampleBook,
                        onTap: () {},
                        showStars: true,
                        tags: _tags,
                      ),
                    ),
                  // With the room a tablet gives, the font at reading
                  // sizes too, to compare one against the next.
                  if (twoColumns)
                    Padding(
                  padding: const EdgeInsets.fromLTRB(4, 28, 4, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            selectedFont,
                            style: GoogleFonts.getFont(
                              selectedFont,
                              textStyle: theme.textTheme.headlineMedium,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '“The supreme art of war is to subdue the '
                            'enemy without fighting.”',
                            style: GoogleFonts.getFont(
                              selectedFont,
                              textStyle: theme.textTheme.bodyLarge?.copyWith(
                                height: 1.5,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Aa Bb Cc Dd Ee  0123456789',
                            style: GoogleFonts.getFont(
                              selectedFont,
                              textStyle: theme.textTheme.titleMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            );
            final fonts = ListView.separated(
              padding: EdgeInsets.fromLTRB(16, twoColumns ? 36 : 0, 16, 16),
                  itemCount: _fonts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final fontName = _fonts[index];
                    final isSelected = fontName == selectedFont;
                    return _FontOption(
                      fontName: fontName,
                      isSelected: isSelected,
                      onTap: () async =>
                          await widget.settingsViewModel.setSelectedFont(fontName),
                    );
                  },
                );
            if (twoColumns) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: preview),
                  Expanded(child: fonts),
            ],
          );
        }
            return Column(
              children: [
                preview,
                const Divider(height: 24),
                Expanded(child: fonts),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FontOption extends StatelessWidget {
  final String fontName;
  final bool isSelected;
  final VoidCallback onTap;

  const _FontOption({
    required this.fontName,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      borderRadius: BorderRadius.circular(12),
      color: isSelected
          ? colors.primary.withAlpha(26)
          : colors.surfaceContainer,
      child: Semantics(
        container: true,
        button: true,
        selected: isSelected,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: isSelected
                  ? Border.all(color: colors.primary, width: 1.5)
                  : null,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    fontName,
                    style: GoogleFonts.getFont(
                      fontName,
                      fontSize: 16,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      color: isSelected ? colors.accentText : colors.onSurface,
                    ),
                  ),
                ),
                if (isSelected)
                  Icon(Icons.check_circle_rounded, color: colors.accentText, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
