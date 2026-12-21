import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Decode a small displayed avatar at an appropriate physical pixel size.
/// The original bytes remain unchanged; this is a decode/cache size only.
ResizeImage avatarImage(
  Uint8List bytes, {
  required double radius,
  required double devicePixelRatio,
}) {
  final pixels = (radius * 2 * devicePixelRatio).ceil().clamp(1, 512).toInt();
  return ResizeImage(
    MemoryImage(bytes),
    width: pixels,
    height: pixels,
    policy: ResizeImagePolicy.fit,
    allowUpscaling: false,
  );
}
