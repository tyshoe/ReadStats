import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:read_stats/data/utils/contrast.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

class AppTheme {
  /// Every dialog's width, so each one looks the same: about a phone
  /// dialog's on a tablet, and the room there is (less Material's margins)
  /// on a phone. Material's own date and time pickers size themselves and
  /// are shown with [pickerBuilder].
  static const dialogWidth = 400.0;

  static const _dialogTheme = DialogThemeData(
    constraints: BoxConstraints.tightFor(width: dialogWidth),
  );

  /// For `showDatePicker` and `showTimePicker`: lets the picker take the
  /// width it lays itself out for (wider on its side) rather than
  /// [dialogWidth]. Their numbers are small text in the accent, or on it, so
  /// here it is the shade that can be read.
  static Widget pickerBuilder(BuildContext context, Widget? child) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.accentText;
    return Theme(
      data: theme.copyWith(
        dialogTheme: const DialogThemeData(),
        colorScheme: theme.colorScheme.copyWith(
          primary: accent,
          onPrimary: inkOn(accent),
        ),
      ),
      child: child!,
    );
  }

  /// For every `FilledButton.tonal`: Flutter gives it the same theme as a
  /// filled button, so without this it would take the accent's fill.
  static ButtonStyle tonalButton(BuildContext context) =>
      FilledButton.styleFrom(
        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
      );

  static TextTheme _buildTextTheme(String fontName) {
    final font = GoogleFonts.getFont(fontName);
    return TextTheme(
      displayLarge: font,
      displayMedium: font,
      displaySmall: font,
      headlineLarge: font,
      headlineMedium: font,
      headlineSmall: font,
      titleLarge: font,
      titleMedium: font,
      titleSmall: font,
      bodyLarge: font,
      bodyMedium: font,
      bodySmall: font,
      labelLarge: font,
      labelMedium: font,
      labelSmall: font,
    );
  }

  // Build a scheme whose `primary` is the user's *exact* accent color.
  //
  // ColorScheme.fromSeed only uses the seed as a hue anchor and regenerates
  // `primary` at a fixed tone, which threw away the specific shade the user
  // picked — so the accent looked the same no matter which shade they chose.
  // We keep fromSeed for the harmonious surfaces/containers, then override
  // `primary` to the literal color. `onPrimary` is white wherever that
  // reads as an icon, else black, which then reads as small text too. Small
  // labels in white need `accentFill` behind them rather than `primary`.
  static ColorScheme _accentScheme(Color accent, Brightness brightness) {
    final base =
        ColorScheme.fromSeed(seedColor: accent, brightness: brightness);
    final onPrimary =
        contrastRatio(Colors.white, accent) >= iconContrast
            ? Colors.white
            : Colors.black;
    return base.copyWith(primary: accent, onPrimary: onPrimary);
  }

  /// The parts that put the accent in or behind small text, using the shades
  /// of it that can be read (see [ReadableColors]).
  static ThemeData _readable(ThemeData theme) {
    final colors = theme.colorScheme;
    return theme.copyWith(
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: colors.accentText),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(foregroundColor: colors.accentText),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(foregroundColor: colors.accentText),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(backgroundColor: colors.accentFill),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        floatingLabelStyle: WidgetStateTextStyle.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.disabled)
                ? colors.onSurface.withValues(alpha: 0.38)
                : states.contains(WidgetState.error)
                ? colors.error
                : states.contains(WidgetState.focused)
                ? colors.accentText
                : colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  static ThemeData lightTheme(SettingsViewModel settings) {
    final fontName = settings.selectedFontNotifier.value;
    final accent = settings.accentColorNotifier.value;

    return _readable(ThemeData(
      brightness: Brightness.light,
      primaryColor: accent,
      scaffoldBackgroundColor: Colors.white,
      colorScheme: _accentScheme(accent, Brightness.light),
      cardColor: Colors.black12,
      textTheme: _buildTextTheme(fontName),
      useMaterial3: true,
      pageTransitionsTheme: PageFrameTransitionsBuilder.theme,
      dialogTheme: _dialogTheme,
    ));
  }

  static ThemeData darkTheme(SettingsViewModel settings) {
    final fontName = settings.selectedFontNotifier.value;
    final accent = settings.accentColorNotifier.value;

    return _readable(ThemeData(
      brightness: Brightness.dark,
      primaryColor: accent,
      scaffoldBackgroundColor: const Color(0xFF121212),
      colorScheme: _accentScheme(accent, Brightness.dark),
      textTheme: _buildTextTheme(fontName),
      useMaterial3: true,
      pageTransitionsTheme: PageFrameTransitionsBuilder.theme,
      dialogTheme: _dialogTheme,
    ));
  }
}
