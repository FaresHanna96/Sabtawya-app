import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/photo_circle.dart';
import '../../data/services/photo_service.dart';
import '../../data/supabase/db.dart';

/// The shared [Hero] tag of a class's patron picture: the card in the list
/// and the class page use it, so the picture flies from one to the other.
String patronHeroTag(String classId) => 'class-patron-$classId';

/// The picture of a class patron saint, falling back to an icon.
///
/// The bucket is private, so the image comes through a signed URL that
/// [PhotoService] caches. Icons rather than initials are used for the
/// placeholder: an empty frame reads as "no picture yet" instead of as data.
class PatronAvatar extends StatelessWidget {
  const PatronAvatar({
    super.key,
    required this.photoPath,
    this.size = 56,
    this.localPreview,
  });

  final String? photoPath;
  final double size;

  /// Bytes of a just-picked picture, shown before it has been uploaded.
  final Uint8List? localPreview;

  @override
  Widget build(BuildContext context) => PhotoCircle(
        path: photoPath,
        urlOf: (path) =>
            PhotoService.signedUrl(bucket: Db.bucketClassPatrons, path: path),
        size: size,
        localPreview: localPreview,
        decoration: BoxDecoration(
          color: AppColors.maroon.withValues(alpha: 0.10),
          shape: BoxShape.circle,
        ),
        placeholder: Icon(
          Icons.church_outlined,
          size: size * 0.5,
          color: AppColors.maroon,
        ),
      );
}
