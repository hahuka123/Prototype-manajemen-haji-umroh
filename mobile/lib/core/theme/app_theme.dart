import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Palet aksen per portal, diselaraskan dengan variabel warna pada web SAFAR.
class RolePalette {
  const RolePalette({
    required this.accent,
    required this.gradientStart,
    required this.gradientEnd,
  });

  final Color accent;
  final Color gradientStart;
  final Color gradientEnd;

  LinearGradient get gradient => LinearGradient(
    colors: [gradientStart, gradientEnd],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

class AppTheme {
  // Warna inti mengikuti design system web (emerald, slate, gold).
  static const green = Color(0xff047857);
  static const greenDark = Color(0xff064e3b);
  static const deep = Color(0xff022c22);
  static const ink = Color(0xff0f172a);
  static const secondaryInk = Color(0xff475569);
  static const muted = Color(0xff64748b);
  static const canvas = Color(0xfff8fafc);
  static const surface = Color(0xffffffff);
  static const border = Color(0xffe2e8f0);
  static const gold = Color(0xffd97706);
  static const danger = Color(0xffb42318);
  static const warningText = Color(0xff92400e);
  static const warningSurface = Color(0xfffffbeb);
  static const warningBorder = Color(0xfffde68a);

  // Token status badge mengikuti variabel CSS web SAFAR (src/index.css).
  static const statusVerifiedText = Color(0xff065f46);
  static const statusVerifiedSurface = Color(0xffd1fae5);
  static const statusVerifiedBorder = Color(0xff6ee7b7);
  static const statusPendingText = Color(0xff92400e);
  static const statusPendingSurface = Color(0xfffef3c7);
  static const statusPendingBorder = Color(0xfffcd34d);
  static const statusRejectedText = Color(0xff991b1b);
  static const statusRejectedSurface = Color(0xfffee2e2);
  static const statusRejectedBorder = Color(0xfffca5a5);
  static const statusNeutralText = Color(0xff334155);
  static const statusNeutralSurface = Color(0xfff1f5f9);
  static const statusNeutralBorder = Color(0xffcbd5e1);

  static const jamaahPalette = RolePalette(
    accent: green,
    gradientStart: Color(0xff047857),
    gradientEnd: Color(0xff059669),
  );
  static const travelPalette = RolePalette(
    accent: Color(0xff0f766e),
    gradientStart: Color(0xff0b6257),
    gradientEnd: Color(0xff0f8175),
  );
  static const platformPalette = RolePalette(
    accent: Color(0xff9a6b16),
    gradientStart: Color(0xff80570f),
    gradientEnd: Color(0xffa3751a),
  );

  static RolePalette paletteFor(String? role) => switch (role) {
    'travel' => travelPalette,
    'platform_admin' => platformPalette,
    _ => jamaahPalette,
  };

  static const softShadow = [
    BoxShadow(color: Color(0x0d0f172a), blurRadius: 18, offset: Offset(0, 6)),
  ];

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: green,
      primary: green,
      surface: surface,
    ).copyWith(secondary: gold, error: danger);

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
    );

    final textTheme = base.textTheme
        .apply(bodyColor: ink, displayColor: ink)
        .copyWith(
          headlineSmall: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: ink,
            letterSpacing: -0.4,
            height: 1.2,
          ),
          titleLarge: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: ink,
            letterSpacing: -0.2,
          ),
          titleMedium: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
          bodyMedium: const TextStyle(fontSize: 13.5, color: ink, height: 1.45),
          bodySmall: const TextStyle(fontSize: 12, color: muted, height: 1.45),
        );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 66,
        titleSpacing: 4,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: border),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: border,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          foregroundColor: ink,
          side: const BorderSide(color: border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 44),
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: secondaryInk),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        hintStyle: const TextStyle(color: muted, fontSize: 13.5),
        labelStyle: const TextStyle(color: muted, fontSize: 13.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: green, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        side: const BorderSide(color: border),
        labelStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: const StadiumBorder(),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: deep,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          height: 1.4,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titleTextStyle: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
        contentTextStyle: const TextStyle(
          fontSize: 13.5,
          color: secondaryInk,
          height: 1.5,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
    );
  }
}
