import 'package:flutter/material.dart';

import '../theme.dart';

/// 长胶囊轨道 + 圆点滑块的滑杆。
class PcSlider extends StatelessWidget {
  const PcSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.divisions,
    this.semanticLabel,
  });

  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final SliderThemeData base = SliderTheme.of(context);
    return SliderTheme(
      data: base.copyWith(
        trackHeight: 12,
        activeTrackColor: Pc.brand,
        inactiveTrackColor: Pc.sage,
        disabledActiveTrackColor: Pc.sage,
        disabledInactiveTrackColor: Pc.line,
        // 圆点用浅色，深色主题下也要从轨道上跳出来
        thumbColor: Pc.isDark ? const Color(0xFFEDF3EE) : Colors.white,
        overlayColor: Pc.brand.withValues(alpha: 0.12),
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 10,
          elevation: 2,
          pressedElevation: 4,
        ),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
        tickMarkShape: SliderTickMarkShape.noTickMark,
        showValueIndicator: ShowValueIndicator.never,
      ),
      child: Slider(
        value: value.clamp(min, max).toDouble(),
        min: min,
        max: max,
        divisions: divisions,
        label: semanticLabel,
        onChanged: onChanged,
      ),
    );
  }
}
