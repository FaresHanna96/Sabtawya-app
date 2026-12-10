import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/class_colors.dart';

/// A child's class as a small chip beside their name, in the class's colour.
/// For lists that mix several classes.
class ClassTag extends StatelessWidget {
  const ClassTag({super.key, required this.id, required this.name});

  final String id;
  final String name;

  @override
  Widget build(BuildContext context) {
    final color = classAccent(id);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        name,
        maxLines: 1,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.readable(color),
        ),
      ),
    );
  }
}
