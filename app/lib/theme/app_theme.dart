import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_motion.dart';

class AppTheme {
  static const Color _lightPrimary = Color(0xFF16324F);
  static const Color _lightAccent = Color(0xFFD79A45);
  static const Color _lightBackground = Color(0xFFF4F6F9);
  static const Color _lightSurface = Color(0xFFFFFFFF);
  static const Color _lightSurfaceSecondary = Color(0xFFEBF0F6);
  static const Color _lightOutline = Color(0xFFD8E0EB);
  static const Color _lightTextPrimary = Color(0xFF132033);
  static const Color _lightTextSecondary = Color(0xFF52627A);

  static const Color _darkPrimary = Color(0xFF8FB8FF);
  static const Color _darkAccent = Color(0xFFFFC978);
  static const Color _darkBackground = Color(0xFF0B1320);
  static const Color _darkSurface = Color(0xFF131E30);
  static const Color _darkSurfaceSecondary = Color(0xFF19273D);
  static const Color _darkOutline = Color(0xFF243247);
  static const Color _darkTextPrimary = Color(0xFFF3F6FB);
  static const Color _darkTextSecondary = Color(0xFF9FB0C8);

  static const Color success = Color(0xFF1F8A4D);
  static const Color warning = Color(0xFFB45309);
  static const Color danger = Color(0xFFC8322B);

  static const Color darkSuccess = Color(0xFF4ADE80);
  static const Color darkWarning = Color(0xFFFBBF24);
  static const Color darkDanger = Color(0xFFF87171);

  /// Standard brand identity accent strip palette for active projects.
  static const List<Color> projectAccentPalette = [
    Color(0xFF1E3A8A), // Deep Navy Blue
    Color(0xFF0F766E), // Dark Teal
    Color(0xFFB45309), // Amber Brown
    Color(0xFF6D28D9), // Purple
    Color(0xFFBE123C), // Crimson
    Color(0xFF15803D), // Forest Green
  ];

  static Color colorFromHex(
    String? hexString, {
    Color defaultColor = const Color(0xFF1E3A8A),
  }) {
    if (hexString == null || hexString.isEmpty) return defaultColor;
    try {
      final clean = hexString.replaceAll('#', '').trim();
      if (clean.length == 6) {
        return Color(int.parse('FF$clean', radix: 16));
      } else if (clean.length == 8) {
        return Color(int.parse(clean, radix: 16));
      }
      return defaultColor;
    } catch (_) {
      return defaultColor;
    }
  }

  static String colorToHex(Color color) {
    final value = color.toARGB32() & 0x00FFFFFF;
    return '#${value.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static bool get _isDesktopPlatform {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux;
  }

  static Color outlineColor(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? _darkOutline
        : _lightOutline;
  }

  static Color secondarySurfaceColor(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? _darkSurfaceSecondary
        : _lightSurfaceSecondary;
  }

  static Color sidebarSurfaceColor(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF0E1727)
        : const Color(0xFFFAFBFD);
  }

  static Color statusSuccess(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkSuccess : success;

  static Color statusWarning(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkWarning : warning;

  static Color statusDanger(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkDanger : danger;

  static TextStyle tabular(TextStyle base) =>
      base.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  static BoxDecoration cardDecoration(
    BuildContext context, {
    double radius = 12,
    Color? color,
    Color? borderColor,
    double borderWidth = 1.0,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return BoxDecoration(
      color: color ?? (isDark ? _darkSurface : _lightSurface),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: borderColor ?? (isDark ? _darkOutline : _lightOutline),
        width: borderWidth,
      ),
    );
  }

  /// Presents a centered Material dialog with smooth deceleration on wide
  /// screens (`>= 640dp`) and a modal bottom sheet on compact screens.
  static Future<T?> showAdaptiveSheet<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    double maxWidth = 560,
  }) {
    final isWide = MediaQuery.of(context).size.width >= 640;
    if (isWide) {
      final reduce = AppMotion.reduceMotion(context);
      return showGeneralDialog<T>(
        context: context,
        useRootNavigator: true,
        barrierDismissible: true,
        barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
        barrierColor: Colors.black.withValues(alpha: 0.42),
        transitionDuration: reduce ? Duration.zero : AppMotion.dialogEnter,
        pageBuilder: (ctx, animation, secondaryAnimation) => Dialog(
          insetPadding: const EdgeInsets.all(24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: outlineColor(ctx)),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxWidth,
              maxHeight: MediaQuery.of(ctx).size.height * 0.88,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: builder(ctx),
            ),
          ),
        ),
        transitionBuilder: (ctx, animation, secondaryAnimation, child) {
          if (reduce) return child;
          final curved = CurvedAnimation(
            parent: animation,
            curve: AppMotion.decelerate,
            reverseCurve: AppMotion.exitCurve,
          );
          final scale = Tween<double>(begin: 0.96, end: 1.0).animate(curved);
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(scale: scale, child: child),
          );
        },
      );
    }

    return showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(top: false, child: builder(ctx)),
    );
  }

  static ThemeData get lightTheme => _buildTheme(Brightness.light);

  static ThemeData get darkTheme => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final isDesktop = _isDesktopPlatform;
    final primary = isDark ? _darkPrimary : _lightPrimary;
    final secondary = isDark ? _darkAccent : _lightAccent;
    final surface = isDark ? _darkSurface : _lightSurface;
    final secondarySurface = isDark
        ? _darkSurfaceSecondary
        : _lightSurfaceSecondary;
    final outline = isDark ? _darkOutline : _lightOutline;
    final background = isDark ? _darkBackground : _lightBackground;
    final textPrimary = isDark ? _darkTextPrimary : _lightTextPrimary;
    final textSecondary = isDark ? _darkTextSecondary : _lightTextSecondary;
    final err = isDark ? darkDanger : danger;

    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: primary,
          brightness: brightness,
        ).copyWith(
          primary: primary,
          onPrimary: isDark ? _darkBackground : _lightSurface,
          secondary: secondary,
          onSecondary: _lightPrimary,
          error: err,
          onError: isDark ? _darkBackground : _lightSurface,
          surface: surface,
          onSurface: textPrimary,
          surfaceContainerHighest: secondarySurface,
          outline: outline,
          outlineVariant: outline,
        );

    const shapeRadius = 10.0;
    const buttonRadius = 10.0;

    final baseTextTheme = GoogleFonts.interTextTheme(
      ThemeData(brightness: brightness, useMaterial3: true).textTheme,
    ).apply(bodyColor: textPrimary, displayColor: textPrimary);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: background,
      primaryColor: primary,
      colorScheme: colorScheme,
      canvasColor: background,
      dividerColor: outline,
      shadowColor: Colors.black.withValues(alpha: isDark ? 0.28 : 0.08),
      cardColor: surface,
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.windows: DesktopPageTransitionsBuilder(),
          TargetPlatform.macOS: DesktopPageTransitionsBuilder(),
          TargetPlatform.linux: DesktopPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: isDesktop ? 62 : kToolbarHeight,
        iconTheme: IconThemeData(color: textPrimary),
        actionsIconTheme: IconThemeData(color: textPrimary),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: brightness,
        ),
        shape: Border(bottom: BorderSide(color: outline, width: 1)),
        titleTextStyle: baseTextTheme.titleLarge?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: outline),
        ),
      ),
      dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
      textTheme: baseTextTheme.copyWith(
        displayLarge: baseTextTheme.displayLarge?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
        titleLarge: baseTextTheme.titleLarge?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        titleMedium: baseTextTheme.titleMedium?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        bodyLarge: baseTextTheme.bodyLarge?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: textPrimary,
        ),
        bodyMedium: baseTextTheme.bodyMedium?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: textPrimary,
        ),
        bodySmall: baseTextTheme.bodySmall?.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          color: textSecondary,
        ),
        labelLarge: baseTextTheme.labelLarge?.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        labelMedium: baseTextTheme.labelMedium?.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: textSecondary,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: secondarySurface,
        hintStyle: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: textSecondary,
        ),
        labelStyle: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: textSecondary,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(shapeRadius),
          borderSide: BorderSide(color: outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(shapeRadius),
          borderSide: BorderSide(color: outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(shapeRadius),
          borderSide: BorderSide(color: primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(shapeRadius),
          borderSide: BorderSide(color: err),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(shapeRadius),
          borderSide: BorderSide(color: err, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
          textStyle: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          foregroundColor: colorScheme.onPrimary,
          backgroundColor: primary,
          disabledBackgroundColor: primary.withValues(alpha: 0.45),
          disabledForegroundColor: colorScheme.onPrimary.withValues(alpha: 0.8),
          minimumSize: const Size(0, 48),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
          textStyle: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: BorderSide(color: outline),
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
          textStyle: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
          textStyle: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: primary.withValues(alpha: isDark ? 0.2 : 0.1),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return GoogleFonts.inter(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? primary : textSecondary,
          );
        }),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: surface,
        selectedItemColor: primary,
        unselectedItemColor: textSecondary,
        selectedLabelStyle: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: colorScheme.onPrimary,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
          hoverColor: primary.withValues(alpha: isDark ? 0.14 : 0.06),
          highlightColor: primary.withValues(alpha: isDark ? 0.2 : 0.1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: primary.withValues(alpha: isDark ? 0.22 : 0.12),
        secondarySelectedColor: primary.withValues(alpha: isDark ? 0.22 : 0.12),
        checkmarkColor: primary,
        disabledColor: textSecondary.withValues(alpha: 0.12),
        side: BorderSide(color: outline),
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: textPrimary,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        labelPadding: const EdgeInsets.symmetric(horizontal: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        brightness: brightness,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: outline),
        ),
        textStyle: GoogleFonts.inter(color: textPrimary, fontSize: 14),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.dragged)) {
            return textSecondary.withValues(alpha: 0.6);
          }
          return textSecondary.withValues(alpha: 0.32);
        }),
        radius: const Radius.circular(999),
        thickness: WidgetStatePropertyAll(isDesktop ? 7 : 6),
        thumbVisibility: WidgetStatePropertyAll(isDesktop),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? const Color(0xFF1F2D42) : _lightPrimary,
        contentTextStyle: GoogleFonts.inter(color: _lightSurface, fontSize: 14),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}

/// Disposes modal/dialog [ChangeNotifier] controllers only when Flutter
/// unmounts the route subtree after exit/predictive-back animations finish.
class ModalDisposeScope extends StatefulWidget {
  final List<ChangeNotifier> disposables;
  final Widget child;

  const ModalDisposeScope({
    super.key,
    required this.disposables,
    required this.child,
  });

  @override
  State<ModalDisposeScope> createState() => _ModalDisposeScopeState();
}

class _ModalDisposeScopeState extends State<ModalDisposeScope> {
  @override
  void dispose() {
    for (final disposable in widget.disposables) {
      disposable.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
