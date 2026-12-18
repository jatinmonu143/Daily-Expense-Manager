import 'package:material_ui/material_ui.dart';

class StatusColors extends ThemeExtension<StatusColors> {
  final Color good, warning, info, accent;
  const StatusColors(this.good, this.warning, this.info, this.accent);
  @override
  StatusColors copyWith({
    Color? good,
    Color? warning,
    Color? info,
    Color? accent,
  }) => StatusColors(
    good ?? this.good,
    warning ?? this.warning,
    info ?? this.info,
    accent ?? this.accent,
  );
  @override
  StatusColors lerp(StatusColors? other, double t) =>
      other == null || t < .5 ? this : other;
}

ThemeData appTheme(bool dark) {
  Color c(int light, int night) => Color(0xff000000 | (dark ? night : light));
  final primary = c(0x087F5B, 0x6EE7B7),
      paper = c(0xF6F8F7, 0x101714),
      ink = c(0x14231C, 0xE8F2EC),
      surface = c(0xFFFFFF, 0x19231E),
      line = c(0xDCE5DF, 0x3B4D42),
      muted = c(0x52635A, 0xAABCB1),
      tint = c(0xD1FAE5, 0x064E3B);
  final colors =
      ColorScheme.fromSeed(
        seedColor: primary,
        brightness: dark ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: primary,
        onPrimary: c(0xFFFFFF, 0x00382A),
        primaryContainer: tint,
        onPrimaryContainer: c(0x064E3B, 0xD1FAE5),
        onSurface: ink,
        surface: surface,
        secondary: c(0x475569, 0xCBD5E1),
        surfaceContainerHighest: c(0xEDF2EF, 0x26352D),
        onSurfaceVariant: muted,
        outlineVariant: line,
        error: c(0xB91C1C, 0xFCA5A5),
      );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    fontFamily: 'Inter',
  );
  TextStyle type(double size, FontWeight weight) => TextStyle(
    fontSize: size,
    fontFamily: 'Inter',
    fontWeight: weight,
    letterSpacing: size >= 24 ? -.6 : 0,
    color: ink,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  final text = base.textTheme.copyWith(
    displaySmall: type(36, FontWeight.w700),
    headlineSmall: type(24, FontWeight.w700),
    titleLarge: type(18, FontWeight.w600),
    titleMedium: type(16, FontWeight.w600),
    bodyMedium: type(14, FontWeight.w400),
    bodySmall: type(12, FontWeight.w500).copyWith(color: muted),
    labelLarge: type(14, FontWeight.w600),
  );
  return base.copyWith(
    scaffoldBackgroundColor: paper,
    textTheme: text,
    dividerColor: line,
    extensions: [
      StatusColors(
        c(0x15803D, 0x86EFAC),
        c(0xB45309, 0xFCD34D),
        c(0x1D4ED8, 0x93C5FD),
        c(0x2563EB, 0x93C5FD),
      ),
    ],
    appBarTheme: AppBarThemeData(
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: text.headlineSmall,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: primary,
      foregroundColor: colors.onPrimary,
      shape: shape,
      elevation: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        minimumSize: const Size(48, 52),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        minimumSize: const Size(48, 52),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: tint,
      height: 80,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => text.bodySmall!.copyWith(
          color: s.contains(WidgetState.selected) ? primary : muted,
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: line),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.zero,
      minVerticalPadding: 8,
    ),
  );
}
