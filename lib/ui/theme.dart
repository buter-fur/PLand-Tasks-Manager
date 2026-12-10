import 'package:flutter/material.dart';

/// PLand 设计变量：颜色、圆角、动效时长。
/// 取色自应用图标的深绿主色，向外扩出一套低饱和的浅绿灰阶。
abstract final class PcColor {
  static const Color brand = Color(0xFF1F4B3A);
  static const Color brandDeep = Color(0xFF14332A);
  static const Color brandSoft = Color(0xFFE8F0EA);
  static const Color sage = Color(0xFFC6D7C9);
  static const Color bg = Color(0xFFF7F8F4);
  static const Color ink = Color(0xFF16201A);
  static const Color muted = Color(0xFF5E6B62);
  static const Color line = Color(0xFFE4E8E0);
  static const Color amber = Color(0xFF9A6B22);
  static const Color amberSoft = Color(0xFFFBF2E2);
  static const Color danger = Color(0xFF9A3B33);
  static const Color dangerSoft = Color(0xFFFBECEA);
}


/// 随明暗切换的调色板。Pc.brightness 由 App 在构建主题前写入。
abstract final class Pc {
  static Brightness brightness = Brightness.light;

  static bool get isDark => brightness == Brightness.dark;

  static Color get bg => isDark ? const Color(0xFF0F1412) : const Color(0xFFF7F8F4);
  static Color get surface => isDark ? const Color(0xFF171D19) : Colors.white;
  static Color get ink => isDark ? const Color(0xFFE7EDE8) : const Color(0xFF16201A);
  static Color get muted => isDark ? const Color(0xFF94A29A) : const Color(0xFF5E6B62);
  static Color get line => isDark ? const Color(0xFF2B342D) : const Color(0xFFE4E8E0);
  static Color get soft => isDark ? const Color(0xFF1E2721) : const Color(0xFFE8F0EA);
  static Color get sage => isDark ? const Color(0xFF37483C) : const Color(0xFFC6D7C9);
  static Color get brand => isDark ? const Color(0xFF7FB79A) : const Color(0xFF1F4B3A);
  static Color get onBrand => isDark ? const Color(0xFF0F1412) : Colors.white;
  static Color get danger => isDark ? const Color(0xFFE09088) : const Color(0xFF9A3B33);
  static Color get dangerSoft => isDark ? const Color(0xFF3A2321) : const Color(0xFFFBECEA);
  static Color get amber => isDark ? const Color(0xFFD7B173) : const Color(0xFF9A6B22);
  static Color get amberSoft => isDark ? const Color(0xFF32291A) : const Color(0xFFFBF2E2);

  // 悬停提示气泡：深色气泡上永远用浅字，浅色/深色主题都成立
  static Color get tip => isDark ? const Color(0xFF2E3830) : const Color(0xFF22312A);
  static Color get tipLine => isDark ? const Color(0xFF3C4A40) : const Color(0xFF33453B);
  static Color get tipInk => const Color(0xFFEDF3EE);
}

abstract final class PcRadius {
  static double card = 18;
  static double control = 12;
  static double chip = 10;
  static double tile = 14;
}

abstract final class PcMotion {
  static Duration fast = Duration(milliseconds: 120);
  static Duration base = Duration(milliseconds: 220);
  static Duration slow = Duration(milliseconds: 360);
  static Curve curve = Curves.easeOutCubic;
  static Curve emphasized = Cubic(0.2, 0, 0, 1);
}

String kPcVersion = '1.1.0 (2)';

abstract final class PcTheme {
  static ThemeData build({Brightness brightness = Brightness.light}) {
    Pc.brightness = brightness;
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: Pc.brand,
      brightness: brightness,
      surface: Pc.surface,
    ).copyWith(
      primary: Pc.brand,
      onPrimary: Pc.onBrand,
      surface: Pc.surface,
      onSurface: Pc.ink,
      outlineVariant: Pc.line,
      surfaceTint: Colors.transparent,
    );

    final TextTheme text = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
    ).textTheme.apply(bodyColor: Pc.ink, displayColor: Pc.ink);

    final BorderRadius control = BorderRadius.circular(PcRadius.control);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: Pc.bg,
      textTheme: text.copyWith(
        headlineSmall: text.headlineSmall?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          height: 1.3,
        ),
        titleLarge: text.titleLarge?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
        ),
        titleMedium: text.titleMedium?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          height: 1.4,
        ),
        bodyMedium: text.bodyMedium?.copyWith(fontSize: 14, height: 1.6),
        bodySmall: text.bodySmall?.copyWith(
          fontSize: 12.5,
          height: 1.55,
          color: Pc.muted,
        ),
        labelLarge: text.labelLarge?.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Pc.bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: Pc.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: Pc.ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: Pc.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PcRadius.card),
          side: BorderSide(color: Pc.line),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: Pc.line,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll<Size>(Size(64, 44)),
          padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(
            EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          ),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: control),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle>(
            TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.1),
          ),
          backgroundColor: WidgetStateProperty.resolveWith<Color>((Set<WidgetState> states) {
            if (states.contains(WidgetState.disabled)) {
              return Pc.sage;
            }
            if (states.contains(WidgetState.hovered)) {
              return Pc.ink;
            }
            return Pc.brand;
          }),
          foregroundColor: WidgetStatePropertyAll<Color>(Colors.white),
          overlayColor: WidgetStatePropertyAll<Color>(
            Colors.white.withValues(alpha: 0.10),
          ),
          elevation: WidgetStatePropertyAll<double>(0),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll<Size>(Size(64, 44)),
          padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(
            EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          ),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: control),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle>(
            TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.1),
          ),
          side: WidgetStateProperty.resolveWith<BorderSide>((Set<WidgetState> states) {
            if (states.contains(WidgetState.hovered)) {
              return BorderSide(color: Pc.sage);
            }
            return BorderSide(color: Pc.line);
          }),
          backgroundColor: WidgetStateProperty.resolveWith<Color>((Set<WidgetState> states) {
            if (states.contains(WidgetState.hovered)) {
              return Pc.soft;
            }
            return Pc.surface;
          }),
          foregroundColor: WidgetStatePropertyAll<Color>(Pc.ink),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(PcRadius.chip)),
          ),
          foregroundColor: WidgetStatePropertyAll<Color>(Pc.brand),
          textStyle: WidgetStatePropertyAll<TextStyle>(
            TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(PcRadius.chip)),
          ),
          foregroundColor: WidgetStatePropertyAll<Color>(Pc.muted),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: Pc.brand,
        foregroundColor: Colors.white,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: control),
        extendedTextStyle: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Pc.surface,
        selectedColor: Pc.soft,
        side: BorderSide(color: Pc.line),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PcRadius.chip),
        ),
        labelStyle: TextStyle(fontSize: 12.5, color: Pc.ink),
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        showCheckmark: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Pc.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 62,
        indicatorColor: Pc.soft,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PcRadius.chip),
        ),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((Set<WidgetState> states) {
          final bool on = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: on ? FontWeight.w600 : FontWeight.w500,
            color: on ? Pc.brand : Pc.muted,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Pc.surface,
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        labelStyle: TextStyle(fontSize: 13.5, color: Pc.muted),
        floatingLabelStyle: TextStyle(fontSize: 13, color: Pc.brand),
        hintStyle: TextStyle(fontSize: 13.5, color: Pc.muted),
        helperStyle: TextStyle(fontSize: 12, color: Pc.muted, height: 1.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PcRadius.control),
          borderSide: BorderSide(color: Pc.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PcRadius.control),
          borderSide: BorderSide(color: Pc.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PcRadius.control),
          borderSide: BorderSide(color: Pc.brand, width: 1.4),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Pc.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        titleTextStyle: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: Pc.ink,
        ),
        contentTextStyle: TextStyle(
          fontSize: 14,
          height: 1.65,
          color: Pc.muted,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: Pc.ink,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PcRadius.control)),
        contentTextStyle: TextStyle(color: Colors.white, fontSize: 13.5),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: Duration(milliseconds: 800),
        showDuration: Duration(seconds: 6),
        decoration: BoxDecoration(
          color: Pc.tip,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: Pc.tipLine),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.16),
              blurRadius: 14,
              offset: Offset(0, 6),
            ),
          ],
        ),
        textStyle: TextStyle(
          color: Pc.tipInk,
          fontSize: 12,
          height: 1.45,
          fontWeight: FontWeight.w400,
        ),
        padding: EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Pc.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PcRadius.control),
          side: BorderSide(color: Pc.line),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll<Color>(Pc.surface),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(PcRadius.control),
              side: BorderSide(color: Pc.line),
            ),
          ),
        ),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        shape: RoundedRectangleBorder(side: BorderSide(color: Colors.transparent)),
        collapsedShape: RoundedRectangleBorder(side: BorderSide(color: Colors.transparent)),
        textColor: Pc.ink,
        collapsedTextColor: Pc.ink,
        iconColor: Pc.muted,
        collapsedIconColor: Pc.muted,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: Pc.muted,
        textColor: Pc.ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PcRadius.tile)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: Pc.brand,
        linearTrackColor: Pc.soft,
        linearMinHeight: 6,
      ),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.macOS: PcPageTransitions(),
          TargetPlatform.windows: PcPageTransitions(),
          TargetPlatform.linux: PcPageTransitions(),
          TargetPlatform.android: PcPageTransitions(),
          TargetPlatform.iOS: PcPageTransitions(),
        },
      ),
    );
  }
}

/// 页面切换：淡入 + 2% 上浮，避免桌面端默认的整屏横推。
class PcPageTransitions extends PageTransitionsBuilder {
  PcPageTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final CurvedAnimation curved = CurvedAnimation(
      parent: animation,
      curve: PcMotion.emphasized,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: Offset(0, 0.018),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
