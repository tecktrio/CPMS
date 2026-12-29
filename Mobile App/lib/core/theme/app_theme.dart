import 'package:flutter/material.dart';

class AppTheme {
  static const double pageHorizontalPadding = 16;
  static const double pageMaxWidth = double.infinity;
  static const double componentRadius = 5;
  static const double inputRadius = componentRadius;
  static const componentCorners = BorderRadius.all(
    Radius.circular(componentRadius),
  );
  static const componentShape = RoundedRectangleBorder(
    borderRadius: componentCorners,
  );
  static const Color slackPurple = Color(0xFF394653);
  static const Color slackAubergine = Color(0xFF111317);
  static const Color slackPurpleTint = Color(0xFF303842);
  static const Color sidebarDivider = Color(0xFF343A44);

  static const Color brandGreenDark = Color(0xFF93E6B1);
  // Logo green, darkened slightly for readable white action labels.
  static const Color primaryActionGreen = Color(0xFF176B26);
  static const Color brandGreen = Color(0xFF80D8A2);
  static const Color brandGreenLight = Color(0xFF80D8A2);
  static const Color brandGreenBg = Color(0xFF18362A);
  static const Color brandGreenBorder = Color(0xFF397953);

  // Neutral controls keep color available for workflow and alert states.
  static const ink = Color(0xFFF3F4F6);
  static const secondaryInk = Color(0xFFCBD0D8);
  static const muted = Color(0xFFA8B0BC);
  static const softSurface = Color(0xFF252A32);
  static const workspaceCanvas = Color(0xFF181B20);
  static const workspaceBorder = Color(0xFF343A44);
  static const strongBorder = Color(0xFF697483);
  static const alertAmber = Color(0xFFF7C46A);
  static const dangerRed = Color(0xFFF87171);
  // Solid destructive actions need white-label contrast; keep alert text lighter.
  static const dangerButtonBackground = Color(0xFFB91C1C);
  static const successGreen = Color(0xFF80D8A2);

  static const inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(componentRadius)),
    borderSide: BorderSide(color: strongBorder),
  );
  static const focusedInputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(componentRadius)),
    borderSide: BorderSide(color: brandGreen, width: 1.5),
  );
  static const errorInputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(componentRadius)),
    borderSide: BorderSide(color: dangerRed),
  );
  static const focusedErrorInputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(componentRadius)),
    borderSide: BorderSide(color: dangerRed, width: 1.5),
  );
  static const disabledInputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(componentRadius)),
    borderSide: BorderSide(color: workspaceBorder),
  );

  static const adminCanvas = workspaceCanvas;
  static const adminInk = ink;
  static const adminTint = softSurface;
  static const adminPeople = slackPurple;
  static const adminPeopleTint = slackPurpleTint;
  static const adminStorage = ink;
  static const adminStorageTint = softSurface;
  static const adminItems = ink;
  static const adminItemsTint = softSurface;

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const _NoTransitionsBuilder(),
        },
      ),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFAABDD0),
        brightness: Brightness.dark,
        primary: const Color(0xFFAABDD0),
        primaryContainer: slackPurpleTint,
        onPrimaryContainer: ink,
        onSurface: ink,
        onSurfaceVariant: secondaryInk,
        surfaceContainerLowest: workspaceCanvas,
        surfaceContainerLow: softSurface,
        surfaceContainer: softSurface,
        surfaceContainerHigh: softSurface,
        surfaceContainerHighest: workspaceBorder,
        outline: muted,
        outlineVariant: workspaceBorder,
        surfaceTint: Colors.transparent,
        onPrimary: slackAubergine,
        secondary: const Color(0xFFAABDD0),
        onSecondary: slackAubergine,
        secondaryContainer: slackPurpleTint,
        onSecondaryContainer: ink,
        surface: workspaceCanvas,
        error: dangerRed,
      ),
      // Restrained, readable typography for dense operational screens.
      hoverColor: const Color(0x0DFFFFFF),
      focusColor: const Color(0x2280D8A2),
      highlightColor: const Color(0x10FFFFFF),
      textTheme: const TextTheme(
        headlineSmall: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
          height: 1.2,
          color: ink,
        ),
        titleLarge: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.25,
          height: 1.25,
          color: ink,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          height: 1.3,
          color: ink,
        ),
        titleSmall: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          height: 1.3,
          color: ink,
        ),
        bodyLarge: TextStyle(fontSize: 16, height: 1.4, color: ink),
        bodyMedium: TextStyle(fontSize: 14, height: 1.4, color: ink),
        bodySmall: TextStyle(fontSize: 12, height: 1.4, color: secondaryInk),
        labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        labelMedium: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: secondaryInk,
        ),
        labelSmall: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: secondaryInk,
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: secondaryInk,
        selectedColor: ink,
        selectedTileColor: slackPurpleTint,
        titleTextStyle: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        subtitleTextStyle: TextStyle(
          fontSize: 12,
          color: secondaryInk,
          height: 1.4,
        ),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: softSurface,
        selectedColor: workspaceBorder,
        side: BorderSide.none,
        shape: componentShape,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: softSurface,
        shape: RoundedRectangleBorder(borderRadius: componentCorners),
      ),
      scaffoldBackgroundColor: workspaceCanvas,
      dividerTheme: const DividerThemeData(color: workspaceBorder, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: softSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        constraints: const BoxConstraints(maxWidth: 520),
        shape: RoundedRectangleBorder(borderRadius: componentCorners),
        titleTextStyle: const TextStyle(
          color: ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: softSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(componentRadius),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          // Filled and tonal buttons share this theme. Their colors come
          // from the matching foreground and background in the color scheme.
          disabledBackgroundColor: workspaceBorder,
          disabledForegroundColor: secondaryInk,
          backgroundColor: primaryActionGreen,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 44),
          shape: componentShape,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(shape: componentShape),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: componentShape,
          backgroundColor: primaryActionGreen,
          foregroundColor: Colors.white,
          disabledBackgroundColor: workspaceBorder,
          disabledForegroundColor: secondaryInk,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: ink,
        selectionColor: slackPurpleTint,
        selectionHandleColor: ink,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: ink),
      checkboxTheme: CheckboxThemeData(
        shape: componentShape,
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected))
            return const Color(0xFFAABDD0);
          return null;
        }),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return null;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected))
            return const Color(0xFFAABDD0);
          return null;
        }),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected))
            return const Color(0xFFAABDD0);
          return null;
        }),
      ),
      tabBarTheme: const TabBarThemeData(labelColor: ink, indicatorColor: ink),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: componentCorners),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: slackAubergine,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: ink),
        actionsIconTheme: IconThemeData(color: ink),
        titleTextStyle: TextStyle(
          color: ink,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        shape: Border(bottom: BorderSide(color: sidebarDivider, width: 1)),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: primaryActionGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: componentShape,
      ),
      cardTheme: CardThemeData(
        color: softSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: componentCorners,
          side: const BorderSide(color: workspaceBorder),
        ),
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: false,
        fillColor: Colors.transparent,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        hintStyle: TextStyle(
          color: secondaryInk,
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: focusedInputBorder,
        errorBorder: errorInputBorder,
        focusedErrorBorder: focusedErrorInputBorder,
        disabledBorder: disabledInputBorder,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryActionGreen,
          foregroundColor: Colors.white,
          disabledBackgroundColor: workspaceBorder,
          disabledForegroundColor: secondaryInk,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: componentShape,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          backgroundColor: primaryActionGreen,
          disabledBackgroundColor: workspaceBorder,
          disabledForegroundColor: secondaryInk,
          side: const BorderSide(color: strongBorder),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
          shape: componentShape,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  static ThemeData get lightTheme => darkTheme;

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
