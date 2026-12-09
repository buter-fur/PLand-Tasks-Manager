import 'package:flutter/material.dart';

import '../theme.dart';

/// 新建按钮：向上展开。
/// 桌面：指针移上来就展开成上下两段「AI 读取 / 新建」，点哪段执行哪段。
/// 手机：手指按住不动就展开，往上滑选「AI 读取」，松手执行；直接抬手就是新建。
/// 不做长按——评委和第一次用的人都不会想到长按。
class NewTaskFab extends StatefulWidget {
  const NewTaskFab({
    super.key,
    required this.onNew,
    required this.onAiImport,
  });

  final VoidCallback onNew;
  final VoidCallback onAiImport;

  @override
  State<NewTaskFab> createState() => _NewTaskFabState();
}

class _NewTaskFabState extends State<NewTaskFab> {
  static const double _segmentHeight = 56;
  static const double _expandedWidth = 132;
  static const double _compactWidth = 56;
  static const double _divider = 1;
  static const double _expandedHeight = _segmentHeight * 2 + _divider;

  bool _expanded = false;
  bool _pressing = false;
  int _selected = 0;
  int _hover = -1;
  Offset? _downAt;

  void _setExpanded(bool value) {
    if (_expanded == value) return;
    setState(() {
      _expanded = value;
      if (!value) {
        _selected = 0;
        _hover = -1;
        _pressing = false;
        _downAt = null;
      }
    });
  }

  void _onDown(PointerDownEvent event) {
    // 桌面先是悬停展开再按下，这时按下的位置能直接决定选哪段；
    // 手机是按下才展开，先默认「新建」，再靠往上滑改。
    final bool wasExpanded = _expanded;
    final bool upper = wasExpanded && event.localPosition.dy < _segmentHeight;
    setState(() {
      _expanded = true;
      _pressing = true;
      _downAt = event.position;
      _selected = upper ? 1 : 0;
    });
  }

  void _onMove(PointerMoveEvent event) {
    final Offset? start = _downAt;
    if (start == null) return;
    final double dy = event.position.dy - start.dy;
    final int next = dy < -_segmentHeight / 2 ? 1 : 0;
    if (next != _selected) {
      setState(() => _selected = next);
    }
  }

  void _onUp(PointerUpEvent event) {
    if (!_pressing) return;
    final bool ai = _selected == 1;
    setState(() {
      _pressing = false;
      _downAt = null;
      _expanded = false;
      _selected = 0;
    });
    if (ai) {
      widget.onAiImport();
    } else {
      widget.onNew();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool compact = MediaQuery.sizeOf(context).width < 600;
    final double width = compact && !_expanded ? _compactWidth : _expandedWidth;
    final double height = _expanded ? _expandedHeight : _segmentHeight;

    final Widget bar = Listener(
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onUp,
      onPointerCancel: (_) => _setExpanded(false),
      child: AnimatedContainer(
        duration: PcMotion.base,
        curve: PcMotion.curve,
        width: width,
        height: height,
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: Pc.brand,
          borderRadius: BorderRadius.circular(16),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: Pc.isDark ? .34 : .18),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: OverflowBox(
          alignment: Alignment.bottomCenter,
          minWidth: _expandedWidth,
          maxWidth: _expandedWidth,
          minHeight: _expandedHeight,
          maxHeight: _expandedHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              _Option(
                key: const ValueKey<String>('fab-ai'),
                icon: Icons.auto_awesome_outlined,
                label: 'AI 读取',
                showLabel: true,
                active: _pressing ? _selected == 1 : _hover == 1,
                onHover: (value) => setState(() => _hover = value ? 1 : -1),
              ),
              Container(
                width: 22,
                height: _divider,
                color: Pc.onBrand.withValues(alpha: .18),
              ),
              _Option(
                key: const ValueKey<String>('fab-new'),
                icon: Icons.add_rounded,
                label: '新建',
                showLabel: !compact || _expanded,
                active: _pressing ? _selected == 0 : _hover == 0,
                onHover: (value) => setState(() => _hover = value ? 0 : -1),
              ),
            ],
          ),
        ),
      ),
    );

    // 桌面上不挂 Tooltip：悬停本身就展开菜单，气泡会盖住菜单。
    // 手机上需要一句说明，因为没有「悬停」这回事。
    final Widget wrapped = compact
        ? Tooltip(
            message: '轻点新建一件事；按住不放会向上展开，滑上去就是 AI 读取。',
            child: bar,
          )
        : bar;

    return MouseRegion(
      onEnter: (_) => _setExpanded(true),
      onExit: (_) {
        if (!_pressing) _setExpanded(false);
      },
      child: wrapped,
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    super.key,
    required this.icon,
    required this.label,
    required this.showLabel,
    required this.active,
    required this.onHover,
  });

  final IconData icon;
  final String label;
  final bool showLabel;
  final bool active;
  final ValueChanged<bool> onHover;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: AnimatedContainer(
        duration: PcMotion.fast,
        width: 132,
        height: 56,
        color: active
            ? Pc.onBrand.withValues(alpha: Pc.isDark ? .10 : .16)
            : Colors.transparent,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, size: 19, color: Pc.onBrand),
            if (showLabel) ...<Widget>[
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Pc.onBrand,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
