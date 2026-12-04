import 'package:flutter/material.dart';

import '../theme.dart';

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 24, vertical: 42),
      decoration: BoxDecoration(
        color: Pc.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Pc.line),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Pc.soft,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Pc.brand, size: 26),
          ),
          SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Pc.ink,
              fontSize: 20,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
          SizedBox(height: 8),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 420),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Pc.muted,
                fontSize: 14,
                height: 1.6,
              ),
            ),
          ),
          if (action != null) ...[
            SizedBox(height: 22),
            action!,
          ],
        ],
      ),
    );
  }
}
