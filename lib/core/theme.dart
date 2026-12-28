import 'package:flutter/material.dart';

/// Palette tonale in stile app Google. Il giallo (tertiary) indica solo le
/// note, il blu tutto il resto. `surface` è la pagina, `surfaceBright` le righe
/// e i campi appoggiati sopra.
const _light = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF0B57D0),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFFD3E3FD),
  onPrimaryContainer: Color(0xFF041E49),
  secondary: Color(0xFF00639B),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFFC2E7FF),
  onSecondaryContainer: Color(0xFF001D35),
  tertiary: Color(0xFF7A5900),
  onTertiary: Color(0xFFFFFFFF),
  tertiaryContainer: Color(0xFFFFE8A8),
  onTertiaryContainer: Color(0xFF3F2E00),
  error: Color(0xFFB3261E),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFF9DEDC),
  onErrorContainer: Color(0xFF8C1D18),
  surface: Color(0xFFF0F4F9),
  onSurface: Color(0xFF1F1F1F),
  onSurfaceVariant: Color(0xFF444746),
  surfaceBright: Color(0xFFFFFFFF),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFF8FAFD),
  surfaceContainer: Color(0xFFFFFFFF),
  surfaceContainerHigh: Color(0xFFFFFFFF),
  surfaceContainerHighest: Color(0xFFDDE3EA),
  outline: Color(0xFF747775),
  outlineVariant: Color(0xFFC4C7C5),
  inverseSurface: Color(0xFF303030),
  onInverseSurface: Color(0xFFF2F2F2),
  inversePrimary: Color(0xFFA8C7FA),
  surfaceTint: Color(0x00000000),
);

const _dark = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFFA8C7FA),
  onPrimary: Color(0xFF062E6F),
  primaryContainer: Color(0xFF0842A0),
  onPrimaryContainer: Color(0xFFD3E3FD),
  secondary: Color(0xFF7FCFFF),
  onSecondary: Color(0xFF003355),
  secondaryContainer: Color(0xFF004A77),
  onSecondaryContainer: Color(0xFFC2E7FF),
  tertiary: Color(0xFFF2C14B),
  onTertiary: Color(0xFF3F2E00),
  tertiaryContainer: Color(0xFF5B4300),
  onTertiaryContainer: Color(0xFFFFE8A8),
  error: Color(0xFFF2B8B5),
  onError: Color(0xFF601410),
  errorContainer: Color(0xFF8C1D18),
  onErrorContainer: Color(0xFFF9DEDC),
  surface: Color(0xFF131314),
  onSurface: Color(0xFFE3E3E3),
  onSurfaceVariant: Color(0xFFC4C7C5),
  surfaceBright: Color(0xFF1E1F20),
  surfaceContainerLowest: Color(0xFF0E0E0E),
  surfaceContainerLow: Color(0xFF1B1B1C),
  surfaceContainer: Color(0xFF1E1F20),
  surfaceContainerHigh: Color(0xFF282A2C),
  surfaceContainerHighest: Color(0xFF333537),
  outline: Color(0xFF8E918F),
  outlineVariant: Color(0xFF444746),
  inverseSurface: Color(0xFFE3E3E3),
  onInverseSurface: Color(0xFF303030),
  inversePrimary: Color(0xFF0B57D0),
  surfaceTint: Color(0x00000000),
);

/// Margine laterale delle schermate.
const pagePadding = 16.0;

/// Raggi dei gruppi di righe: ampio fuori, stretto fra una riga e l'altra.
const groupRadius = Radius.circular(24);
const segmentRadius = Radius.circular(4);

extension ThemeContext on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
}

ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? _dark : _light;
  final base = ThemeData(colorScheme: c, scaffoldBackgroundColor: c.surface);
  // Le dimensioni vanno unite qui: ThemeData le aggiunge solo più tardi, e i
  // temi dei singoli componenti qui sotto ne resterebbero privi.
  final sized = Typography.englishLike2021.merge(base.textTheme);
  final text = sized
      .copyWith(
        titleMedium: sized.titleMedium!.copyWith(
          letterSpacing: 0,
          fontWeight: FontWeight.w500,
        ),
        bodyLarge: sized.bodyLarge!.copyWith(letterSpacing: 0),
        bodyMedium: sized.bodyMedium!.copyWith(letterSpacing: 0.1),
      )
      .apply(bodyColor: c.onSurface, displayColor: c.onSurface);
  const buttonSize = Size(64, 56);
  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: c.surface,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: buttonSize,
        textStyle: text.titleMedium,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: text.labelLarge),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surfaceContainerHigh,
      titleTextStyle: text.headlineSmall,
      contentTextStyle: text.bodyMedium!.copyWith(color: c.onSurfaceVariant),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      showDragHandle: true,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
