import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

class AppTheme {
  static const double pageHorizontalPadding = 16;
  static const double pageMaxWidth = 1120;
  static const double inputRadius = 14;
  static const Color slackPurple = Color(0xFF611F69);
  static const Color slackAubergine = Color(0xFF4A154B);
  static const Color slackPurpleTint = Color(0xFFF3E8F4);
  static const Color sidebarDivider = Color(0xFF68416B);

  static const Color brandGreenDark = Color(0xFF0E3820);
  static const Color brandGreen = Color(0xFF104D2A);
  static const Color brandGreenLight = Color(0xFF168447);
  static const Color brandGreenBg = Color(0xFFE7F5EB);
  static const Color brandGreenBorder = Color(0xFFA9E5BC);

  // Neutral controls keep color available for workflow and alert states.
  static const ink = Colors.black;
  static const secondaryInk = Color(0xff545454);
  static const muted = Color(0xff707070);
  static const softSurface = Color(0xfff3f3f3);
  static const workspaceCanvas = Colors.white;
  static const workspaceBorder = Color(0xffe2e2e2);
  static const strongBorder = Color(0xffbdbdbd);
  static const alertAmber = Color(0xffb45309);
  static const dangerRed = Color(0xffdc2626);
  static const successGreen = Color(0xff075e38);

  static const adminCanvas = workspaceCanvas;
  static const adminInk = ink;
  static const adminTint = softSurface;
  static const adminPeople = slackPurple;
  static const adminPeopleTint = slackPurpleTint;
  static const adminStorage = ink;
  static const adminStorageTint = softSurface;
  static const adminItems = ink;
  static const adminItemsTint = softSurface;

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const _NoTransitionsBuilder(),
        },
      ),
      colorScheme: ColorScheme.fromSeed(
        seedColor: slackPurple,
        primary: slackPurple,
        primaryContainer: slackPurpleTint,
        onPrimaryContainer: slackAubergine,
        onSurface: ink,
        onSurfaceVariant: secondaryInk,
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: softSurface,
        surfaceContainer: softSurface,
        surfaceContainerHigh: softSurface,
        surfaceContainerHighest: workspaceBorder,
        outline: muted,
        outlineVariant: workspaceBorder,
        surfaceTint: Colors.transparent,
        onPrimary: Colors.white,
        secondary: slackAubergine,
        onSecondary: Colors.white,
        secondaryContainer: slackPurpleTint,
        onSecondaryContainer: slackAubergine,
        surface: Colors.white,
        error: dangerRed,
      ),
      textTheme: const TextTheme(
        headlineSmall: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.7,
          color: ink,
        ),
        titleLarge: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: ink,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
        titleSmall: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: ink,
        selectedColor: slackPurple,
        selectedTileColor: slackPurpleTint,
        titleTextStyle: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
        subtitleTextStyle: TextStyle(fontSize: 14, color: secondaryInk),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: softSurface,
        selectedColor: workspaceBorder,
        side: BorderSide.none,
        shape: StadiumBorder(),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      scaffoldBackgroundColor: workspaceCanvas,
      dividerTheme: const DividerThemeData(color: workspaceBorder, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        constraints: const BoxConstraints(maxWidth: 520),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        titleTextStyle: const TextStyle(
          color: ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          // Filled and tonal buttons share this theme. Their colors come
          // from the matching foreground and background in the color scheme.
          disabledBackgroundColor: workspaceBorder,
          disabledForegroundColor: secondaryInk,
          backgroundColor: slackPurple,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 44),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: slackPurple,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: slackPurple,
        selectionColor: slackPurpleTint,
        selectionHandleColor: slackPurple,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: slackPurple,
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return slackPurple;
          return null;
        }),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return null;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return slackPurple;
          return null;
        }),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return slackPurple;
          return null;
        }),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: slackPurple,
        indicatorColor: slackPurple,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: kIsWeb ? slackAubergine : Colors.white,
        foregroundColor: kIsWeb ? Colors.white : Colors.black,
        surfaceTintColor: kIsWeb ? slackAubergine : Colors.white,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        surfaceTintColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: kIsWeb ? Colors.white : Colors.black),
        iconTheme: IconThemeData(color: Colors.black),
        titleTextStyle: TextStyle(
          color: kIsWeb ? Colors.white : Colors.black,
          color: Colors.black,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        shape: Border(bottom: BorderSide(color: sidebarDivider, width: 1)),
        shape: Border(bottom: BorderSide(color: workspaceBorder, width: 1)),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: slackPurple,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: StadiumBorder(), // Oval / Pill shaped
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: workspaceBorder),
        ),
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: softSurface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: const TextStyle(
          color: secondaryInk,
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(inputRadius),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(inputRadius),
          borderSide: BorderSide.none,
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(inputRadius)),
          borderSide: BorderSide(color: slackPurple, width: 1.5),
        ),
        errorBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(inputRadius)),
          borderSide: BorderSide(color: dangerRed),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: slackPurple,
          foregroundColor: Colors.white,
          disabledBackgroundColor: workspaceBorder,
          disabledForegroundColor: secondaryInk,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: const StadiumBorder(), // Fully oval / stadium pill shape
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: const BorderSide(color: ink, width: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
          shape: const StadiumBorder(), // Fully oval / stadium pill shape
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  static ThemeData topNavTheme(ThemeData base) => base.copyWith(
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: slackAubergine,
      surfaceTintColor: slackAubergine,
      foregroundColor: Colors.white,
      iconTheme: const IconThemeData(color: Colors.white),
      actionsIconTheme: const IconThemeData(color: Colors.white),
      shape: const Border(bottom: BorderSide(color: sidebarDivider, width: 1)),
      titleTextStyle: const TextStyle(
        color: Colors.white,
        fontSize: 20,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
    ),
  );
}

class _NoTransitionsBuilder extends PageTransitionsBuilder {
  const _NoTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return child;
  }
}
