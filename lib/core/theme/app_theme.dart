import 'package:flutter/material.dart';

class AppColors {
  static const brand = Color(0xFF059669);
  static const brandDark = Color(0xFF047857);
  static const brandDeep = Color(0xFF065F46);
  static const emerald = Color(0xFF10B981);
  static const teal = Color(0xFF0F766E);
  static const cyan = Color(0xFF06B6D4);
  static const mint = Color(0xFFA7F3D0);
  static const brandSoft = Color(0xFFD1FAE5);
  static const bg = Color(0xFFEDF7F2);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceTint = Color(0xFFFAFEFC);
  static const surfaceWarm = Color(0xFFF3FAF6);
  static const border = Color(0xFFCCE0D6);
  static const text = Color(0xFF0F172A);
  static const textStrong = Color(0xFF09111E);
  static const muted = Color(0xFF3E4C61);
  static const slate = Color(0xFF283548);
  static const orange = Color(0xFFF97316);
  static const red = Color(0xFFEF4444);
  static const blue = Color(0xFF3B82F6);
  static const purple = Color(0xFF8B5CF6);
}

class AppRadius {
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 24.0;
  static const pill = 999.0;
}

class AppSpacing {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;

  static const screen = EdgeInsets.symmetric(horizontal: md);
  static const card = EdgeInsets.all(md);
  static const cardLarge = EdgeInsets.all(lg);
}

class AppMotion {
  static const fast = Duration(milliseconds: 160);
  static const standard = Duration(milliseconds: 260);
  static const emphasized = Duration(milliseconds: 420);
  static const slow = Duration(milliseconds: 720);
  static const pulse = Duration(milliseconds: 3600);

  static const Curve standardCurve = Cubic(0.20, 0.00, 0.00, 1.00);
  static const Curve spring = Cubic(0.18, 0.89, 0.32, 1.28);
  static const Curve exitCurve = Cubic(0.40, 0.00, 1.00, 1.00);
}

class AppGradients {
  static const surface = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFCFFFFFF), Color(0xF8FBFEFC), Color(0xF5F3FBF7)],
    stops: [0, 0.54, 1],
  );

  static const appBackground = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFEAF7F1),
      Color(0xFFDFEFE7),
      Color(0xFFE9F6F0),
      Color(0xFFD9EDE3),
    ],
    stops: [0, 0.36, 0.68, 1],
  );

  static const header = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      AppColors.brandDeep,
      AppColors.teal,
      AppColors.brand,
      AppColors.emerald,
    ],
    stops: [0, 0.38, 0.72, 1],
  );

  static const headerClinical = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF064E3B),
      AppColors.teal,
      Color(0xFF0E9F8C),
      AppColors.cyan,
    ],
    stops: [0, 0.36, 0.72, 1],
  );

  static const headerRed = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF7F1D1D), Color(0xFFB91C1C), AppColors.red],
  );
}

class AppShadows {
  static List<BoxShadow> level1For(Brightness brightness) => [
    BoxShadow(
      color: const Color(0xFF0A2E24).withValues(alpha: 0.065),
      blurRadius: 14,
      spreadRadius: -8,
      offset: const Offset(0, 6),
    ),
    BoxShadow(
      color: const Color(0xFF0B1320).withValues(alpha: 0.03),
      blurRadius: 4,
      spreadRadius: -1,
      offset: const Offset(0, 1),
    ),
  ];

  static List<BoxShadow> level2For(Brightness brightness) => [
    BoxShadow(
      color: const Color(0xFF0A2E24).withValues(alpha: 0.085),
      blurRadius: 22,
      spreadRadius: -10,
      offset: const Offset(0, 12),
    ),
    BoxShadow(
      color: const Color(0xFF0B1320).withValues(alpha: 0.04),
      blurRadius: 6,
      spreadRadius: -1,
      offset: const Offset(0, 2),
    ),
  ];

  static List<BoxShadow> level3For(Brightness brightness) => [
    BoxShadow(
      color: const Color(0xFF0A2E24).withValues(alpha: 0.12),
      blurRadius: 30,
      spreadRadius: -14,
      offset: const Offset(0, 18),
    ),
    BoxShadow(
      color: const Color(0xFF0B1320).withValues(alpha: 0.05),
      blurRadius: 8,
      spreadRadius: -2,
      offset: const Offset(0, 3),
    ),
  ];

  static List<BoxShadow> get level1 => level1For(Brightness.light);
  static List<BoxShadow> get level2 => level2For(Brightness.light);
  static List<BoxShadow> get level3 => level3For(Brightness.light);

  static List<BoxShadow> colored(Color color, {double alpha = 0.14}) => [
    BoxShadow(
      color: color.withValues(alpha: alpha),
      blurRadius: 26,
      spreadRadius: -14,
      offset: const Offset(0, 16),
    ),
    BoxShadow(
      color: const Color(0xFF0B1320).withValues(alpha: 0.035),
      blurRadius: 6,
      spreadRadius: -2,
      offset: const Offset(0, 2),
    ),
  ];
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.brand,
    brightness: Brightness.light,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    canvasColor: AppColors.surfaceTint,
    cardColor: AppColors.surfaceTint,
    fontFamily: 'Roboto',
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        fontWeight: FontWeight.w900,
        letterSpacing: -0.2,
        color: AppColors.textStrong,
        height: 1.06,
      ),
      headlineMedium: TextStyle(
        fontWeight: FontWeight.w900,
        letterSpacing: -0.1,
        color: AppColors.textStrong,
        height: 1.08,
      ),
      titleLarge: TextStyle(
        fontWeight: FontWeight.w900,
        color: AppColors.textStrong,
        letterSpacing: -0.1,
      ),
      titleMedium: TextStyle(
        fontWeight: FontWeight.w800,
        color: AppColors.text,
      ),
      bodyMedium: TextStyle(
        color: AppColors.slate,
        height: 1.30,
        fontWeight: FontWeight.w600,
      ),
      labelLarge: TextStyle(
        color: AppColors.slate,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.1,
      ),
      labelMedium: TextStyle(
        color: AppColors.muted,
        fontWeight: FontWeight.w800,
      ),
    ),
    dividerTheme: DividerThemeData(
      color: const Color(0xFFDDE7E1).withValues(alpha: 0.92),
      thickness: 1,
      space: 1,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      modalBackgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      dragHandleColor: Color(0xFFB7D5CD),
      dragHandleSize: Size(42, 4),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: const Color(0xFCFFFFFF),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: const Color(0xFF0A2E24).withValues(alpha: 0.16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: const BorderSide(color: Color(0xFFC9E2D6), width: 1.2),
      ),
      titleTextStyle: const TextStyle(
        color: AppColors.textStrong,
        fontWeight: FontWeight.w900,
        fontSize: 20,
      ),
      contentTextStyle: const TextStyle(
        color: AppColors.slate,
        fontWeight: FontWeight.w700,
        height: 1.34,
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: AppColors.brandSoft.withValues(alpha: 0.10),
      shadowColor: const Color(0xFF0B1320).withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      headerBackgroundColor: AppColors.brand,
      headerForegroundColor: Colors.white,
      dayForegroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Colors.white
            : AppColors.text,
      ),
      dayBackgroundColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? AppColors.brand : null,
      ),
      todayForegroundColor: const WidgetStatePropertyAll(AppColors.brandDeep),
      todayBorder: BorderSide(color: AppColors.brand.withValues(alpha: 0.55)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.surface,
      surfaceTintColor: AppColors.brandSoft.withValues(alpha: 0.10),
      elevation: 0,
      shadowColor: const Color(0xFF0B1320).withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      textStyle: const TextStyle(
        color: AppColors.text,
        fontWeight: FontWeight.w800,
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
        surfaceTintColor: WidgetStatePropertyAll(
          AppColors.brandSoft.withValues(alpha: 0.10),
        ),
        shadowColor: WidgetStatePropertyAll(
          const Color(0xFF0B1320).withValues(alpha: 0.10),
        ),
      ),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      textStyle: const TextStyle(
        color: AppColors.text,
        fontWeight: FontWeight.w800,
      ),
      menuStyle: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
        surfaceTintColor: WidgetStatePropertyAll(
          AppColors.brandSoft.withValues(alpha: 0.10),
        ),
        shadowColor: WidgetStatePropertyAll(
          const Color(0xFF0B1320).withValues(alpha: 0.10),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFFF6FBF8),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFC3DCD0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFC3DCD0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.brand, width: 1.6),
      ),
      labelStyle: const TextStyle(
        color: AppColors.slate,
        fontWeight: FontWeight.w800,
      ),
      hintStyle: const TextStyle(
        color: AppColors.muted,
        fontWeight: FontWeight.w700,
      ),
      helperStyle: const TextStyle(
        color: AppColors.muted,
        fontWeight: FontWeight.w700,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      backgroundColor: const Color(0xEA0D221B),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.22), width: 1),
      ),
      contentTextStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w700,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.white;
        return const Color(0xFFF8FAFC);
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return AppColors.brand.withValues(alpha: 0.78);
        }
        return const Color(0xFFE7EEF5);
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return AppColors.brand.withValues(alpha: 0.10);
        }
        return const Color(0xFFD7E2EA);
      }),
      thumbIcon: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return const Icon(Icons.check_rounded, size: 14);
        }
        return null;
      }),
    ),
    navigationBarTheme: NavigationBarThemeData(
      elevation: 0,
      height: 72,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w900
              : FontWeight.w800,
          fontSize: 12,
          color: states.contains(WidgetState.selected)
              ? AppColors.brandDeep
              : AppColors.muted,
        ),
      ),
    ),
  );
}

ThemeData buildAppDarkTheme() {
  final light = buildAppTheme();
  return light.copyWith(
    snackBarTheme: light.snackBarTheme.copyWith(
      backgroundColor: const Color(0xFF0B1714),
    ),
  );
}
