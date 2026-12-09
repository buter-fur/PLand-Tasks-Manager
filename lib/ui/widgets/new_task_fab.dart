import 'package:flutter/material.dart';

import '../theme.dart';

/// 新建按钮：鼠标移上来时向右展开，露出「AI 读取」。
/// 不做长按——评委和第一次用的人都不会想到长按。
/// 展开后把指针滑到哪一半就选中哪一半，直接点默认是「新建」。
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
  static const double _segment = 132;
  static const double _height = 56;
  static const double _divider = 1;

  /// 展开后两段 + 中间一条分隔线。
  static const double _expandedWidth = _segment * 2 + _divider;

  bool _expanded = false;
  int _hovered = -1;

  void _setExpanded(bool value) {
    if (_expanded == value) return;
    setState(() {
      _expanded = value;
      if (!value) _hovered = -1;
    });
  }

  void _run({required bool ai}) {
    setState(() {
      _expanded = false;
      _hovered = -1;
    });
    if (ai) {
      widget.onAiImport();
    } else {
      widget.onNew();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 600) {
      // 手机上没法悬停：轻点新建，长按照旧能进 AI 读取。
      return Tooltip(
        message: '轻点新建一件要做的事；长按可以让模型读作业要求自动拆好。',
        child: GestureDetector(
          onLongPress: widget.onAiImport,
          child: FloatingActionButton(
            onPressed: widget.onNew,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(Icons.add_rounded, size: 26),
          ),
        ),
      );
    }

    return MouseRegion(
      onEnter: (_) => _setExpanded(true),
      onExit: (_) => _setExpanded(false),
      child: Tooltip(
        message: '把指针移上来可以选「AI 读取」；直接点就是新建。',
        child: AnimatedContainer(
          duration: PcMotion.base,
          curve: PcMotion.curve,
          height: _height,
          width: _expanded ? _expandedWidth : _segment,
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
            alignment: Alignment.centerRight,
            minWidth: _expandedWidth,
            maxWidth: _expandedWidth,
            child: Row(
              children: <Widget>[
                _Option(
                  key: const ValueKey<String>('fab-ai'),
                  icon: Icons.auto_awesome_outlined,
                  label: 'AI 读取',
                  active: _hovered == 1,
                  onHover: (value) => setState(() => _hovered = value ? 1 : -1),
                  onTap: () => _run(ai: true),
                ),
                Container(
                  width: _divider,
                  height: 22,
                  color: Pc.onBrand.withValues(alpha: .18),
                ),
                _Option(
                  key: const ValueKey<String>('fab-new'),
                  icon: Icons.add_rounded,
                  label: '新建',
                  active: _hovered == 0,
                  onHover: (value) => setState(() => _hovered = value ? 0 : -1),
                  onTap: () => _run(ai: false),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.onHover,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final ValueChanged<bool> onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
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
          ),
        ),
      ),
    );
  }
}
