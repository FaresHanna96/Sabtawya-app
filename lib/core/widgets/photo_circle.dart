import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'motion.dart';

/// A round photo kept at [path], shown through the URL [urlOf] gives for it
/// (a signed URL for a private bucket). Shows [localPreview] (a just-picked
/// photo) first, and [placeholder] when there is no photo, while it loads or
/// if it fails.
class PhotoCircle extends StatefulWidget {
  const PhotoCircle({
    super.key,
    required this.path,
    required this.urlOf,
    required this.size,
    required this.decoration,
    required this.placeholder,
    this.localPreview,
  });

  final String? path;
  final Future<String?> Function(String path) urlOf;
  final double size;
  final BoxDecoration decoration;
  final Widget placeholder;
  final Uint8List? localPreview;

  @override
  State<PhotoCircle> createState() => _PhotoCircleState();
}

class _PhotoCircleState extends State<PhotoCircle> {
  late Future<String?> _url = _resolve();

  @override
  void didUpdateWidget(PhotoCircle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _url = _resolve();
    }
  }

  Future<String?> _resolve() {
    final path = widget.path;
    return path == null || path.isEmpty
        ? Future<String?>.value(null)
        : widget.urlOf(path);
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.localPreview;
    final size = widget.size;
    return Container(
      width: size,
      height: size,
      decoration: widget.decoration,
      clipBehavior: Clip.antiAlias,
      child: preview != null
          ? Image.memory(preview, fit: BoxFit.cover, width: size, height: size)
          : FutureBuilder<String?>(
              future: _url,
              builder: (context, snapshot) {
                final url = snapshot.data;
                if (url == null) return widget.placeholder;
                // Decode at the size shown, not the photo's full size: a
                // 44px avatar no longer holds a multi-megapixel image.
                final px =
                    (size * MediaQuery.devicePixelRatioOf(context)).round();
                return Image.network(
                  url,
                  fit: BoxFit.cover,
                  width: size,
                  height: size,
                  cacheWidth: px,
                  frameBuilder: fadeInFrame,
                  errorBuilder: (_, __, ___) => widget.placeholder,
                  loadingBuilder: (context, child, progress) =>
                      progress == null ? child : widget.placeholder,
                );
              },
            ),
    );
  }
}
