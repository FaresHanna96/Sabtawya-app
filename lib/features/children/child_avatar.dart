import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/photo_circle.dart';
import '../../data/models/child.dart';
import '../../data/services/photo_service.dart';
import '../../data/supabase/db.dart';

/// A child's photo, falling back to a gender-tinted icon.
///
/// The bucket is private, so the image is loaded through a signed URL that
/// [PhotoService] caches; a child with no photo, or one the caller may not
/// read, simply shows the placeholder.
class ChildAvatar extends StatelessWidget {
  const ChildAvatar({
    super.key,
    required this.child,
    this.size = 44,
    this.localPreview,
    this.heroTag,
  });

  final Child child;
  final double size;

  /// Bytes of a just-picked photo, shown before it has been uploaded.
  final Uint8List? localPreview;

  /// When set, the avatar flies between screens (list row to profile).
  /// Must be unique on its screen.
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final boy = child.gender == Gender.boy;
    final tint = boy ? AppColors.sky : AppColors.coral;
    final avatar = PhotoCircle(
      path: child.photoPath,
      urlOf: (path) =>
          PhotoService.signedUrl(bucket: Db.bucketChildPhotos, path: path),
      size: size,
      localPreview: localPreview,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, tint.withValues(alpha: 0.18)],
        ),
        shape: BoxShape.circle,
        border: Border.all(color: tint.withValues(alpha: 0.7), width: 2),
      ),
      placeholder: Icon(
        boy ? Icons.boy : Icons.girl,
        size: size * 0.56,
        color: tint,
      ),
    );
    final tag = heroTag;
    return tag == null ? avatar : Hero(tag: tag, child: avatar);
  }
}
