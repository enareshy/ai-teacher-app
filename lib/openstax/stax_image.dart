import 'dart:io' show File;

import 'package:material_ui/material_ui.dart';

import '../offline/offline_paths.dart';

/// A book picture: the copy saved by a download pack if there is one,
/// otherwise loaded from the internet.
Widget staxImage(
  String url, {
  BoxFit? fit,
  double? height,
  ImageLoadingBuilder? loadingBuilder,
  required ImageErrorWidgetBuilder errorBuilder,
}) {
  final saved = OfflinePaths.existing(OfflinePaths.staxMedia(url));
  if (saved != null) {
    return Image.file(File(saved.path), fit: fit, height: height, errorBuilder: errorBuilder);
  }
  return Image.network(url,
      fit: fit, height: height, loadingBuilder: loadingBuilder, errorBuilder: errorBuilder);
}
