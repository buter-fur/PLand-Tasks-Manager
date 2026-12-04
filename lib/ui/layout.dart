import 'package:flutter/widgets.dart';

/// 三档断点：手机 <600，平板 600–899，桌面 ≥900。
abstract final class PcLayout {
  static bool isPhone(double width) => width < 600;

  static bool isTablet(double width) => width >= 600 && width < 900;

  static bool isDesktop(double width) => width >= 900;

  /// 页面左右留白
  static double gutter(double width) {
    if (width < 600) return 16;
    if (width < 900) return 24;
    return 32;
  }

  /// 内容最大宽度（桌面居中，手机铺满）
  static double contentWidth(double width) {
    if (width < 600) return width;
    if (width < 900) return 720;
    return 860;
  }

  /// 卡片内边距
  static double cardPadding(double width) => width < 600 ? 14 : 18;
}
