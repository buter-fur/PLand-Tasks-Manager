import 'package:flutter/material.dart';

import '../theme.dart';
import 'pc_slider.dart';

class SoftSlider extends StatelessWidget {
  const SoftSlider({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.labels = const <int, String>{},
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  final Map<int, String> labels;

  @override
  Widget build(BuildContext context) {
    final int current = value.clamp(1, 5).toInt();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(label, style: Theme.of(context).textTheme.titleSmall),
            ),
            Text(
              current.toString() + ' / 5',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Pc.brand,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        PcSlider(
          value: current.toDouble(),
          min: 1,
          max: 5,
          divisions: 4,
          semanticLabel: label + ' ' + current.toString(),
          onChanged: (double next) => onChanged(next.round()),
        ),
        Row(
          children: <Widget>[
            for (int level = 1; level <= 5; level++)
              Expanded(
                child: Text(
                  labels[level] ?? level.toString(),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        height: 1.3,
                        color: level == current ? Pc.brand : Pc.muted,
                        fontWeight:
                            level == current ? FontWeight.w700 : FontWeight.w400,
                      ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
      ],
    );
  }
}
