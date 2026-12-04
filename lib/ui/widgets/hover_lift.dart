import 'package:flutter/material.dart';

import '../theme.dart';

/// 悬停时轻微上浮 + 阴影，用于卡片；键盘/触控下保持静止。
class HoverLift extends StatefulWidget {
  HoverLift({
    super.key,
    required this.child,
    this.lift = 2,
    this.enabled = true,
  });

  final Widget child;
  final double lift;
  final bool enabled;

  @override
  State<HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<HoverLift> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final bool active = widget.enabled && _hover;
    return MouseRegion(
      cursor: widget.enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: PcMotion.fast,
        curve: PcMotion.curve,
        transform: Matrix4.translationValues(0, active ? -widget.lift : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(PcRadius.card),
          boxShadow: active
              ? <BoxShadow>[
                  BoxShadow(
                    color: Pc.brand.withValues(alpha: 0.08),
                    blurRadius: 22,
                    offset: Offset(0, 8),
                  ),
                ]
              : <BoxShadow>[],
        ),
        child: widget.child,
      ),
    );
  }
}

/// 按下时轻微缩放，给按钮一点手感。
class PressScale extends StatefulWidget {
  PressScale({super.key, required this.child});

  final Widget child;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => setState(() => _down = true),
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? 0.985 : 1,
        duration: PcMotion.fast,
        curve: PcMotion.curve,
        child: widget.child,
      ),
    );
  }
}

/// 依次淡入的条目，用于列表首次呈现。
class StaggerIn extends StatefulWidget {
  StaggerIn({
    super.key,
    required this.child,
    this.index = 0,
    this.offset = 10,
  });

  final Widget child;
  final int index;
  final double offset;

  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    final int delay = (widget.index.clamp(0, 8)) * 45;
    Future<void>.delayed(Duration(milliseconds: delay), () {
      if (mounted) setState(() => _shown = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSlide(
      offset: _shown ? Offset.zero : Offset(0, widget.offset / 100),
      duration: PcMotion.slow,
      curve: PcMotion.emphasized,
      child: AnimatedOpacity(
        opacity: _shown ? 1 : 0,
        duration: PcMotion.slow,
        curve: PcMotion.emphasized,
        child: widget.child,
      ),
    );
  }
}
