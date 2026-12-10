import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// The child's first letter in a gold circle; green with a tick when [came].
class ChildInitial extends StatelessWidget {
  const ChildInitial(
      {super.key, required this.name, required this.size, this.came = false});

  final String name;
  final double size;
  final bool came;

  @override
  Widget build(BuildContext context) {
    final letter = name.trim();
    final color = came ? AppColors.success : AppColors.gold;
    final circle = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: came ? AppColors.successTint : AppColors.goldTint,
        border: Border.all(color: color, width: 1.5),
      ),
      child: Text(
        letter.isEmpty ? '' : letter.characters.first,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: size * 0.42,
          height: 1.2,
          fontWeight: FontWeight.w900,
          color: AppColors.readable(color),
        ),
      ),
    );
    return ExcludeSemantics(
      child: !came
          ? circle
          : Stack(
              clipBehavior: Clip.none,
              children: [
                circle,
                const PositionedDirectional(
                  end: -3,
                  bottom: -3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                        color: Colors.white, shape: BoxShape.circle),
                    child: Icon(Icons.check_circle_rounded,
                        size: 18, color: AppColors.success),
                  ),
                ),
              ],
            ),
    );
  }
}
