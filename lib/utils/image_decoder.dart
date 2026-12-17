import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Decodes a raw RGBA8888 [Uint8List] buffer directly into a [ui.Image]
/// without any external image plugins or asset loading.
Future<ui.Image> decodeRgbaImage(Uint8List rgba, int width, int height) {
  final Completer<ui.Image> completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    rgba,
    width,
    height,
    ui.PixelFormat.rgba8888,
    (ui.Image image) {
      if (!completer.isCompleted) {
        completer.complete(image);
      }
    },
  );
  return completer.future;
}

/// Defers disposal of replaced [ui.Image] instances until after the current
/// frame finishes painting so [RawImage] never reads a disposed texture.
void safeDisposeImages(Iterable<ui.Image?> images) {
  final List<ui.Image> nonNull = images.whereType<ui.Image>().toList();
  if (nonNull.isEmpty) return;

  WidgetsBinding.instance.addPostFrameCallback((_) {
    for (final ui.Image img in nonNull) {
      img.dispose();
    }
  });
}
