import 'dart:math' as math;
import 'dart:typed_data';

import '../models/scene_models.dart';

/// Precomputed 256-entry RGB Turbo colormap LUT (3 bytes per entry).
final Uint8List _turboLut = _buildTurboLut();

Uint8List _buildTurboLut() {
  final Uint8List lut = Uint8List(256 * 3);
  for (int i = 0; i < 256; i++) {
    final double x = i / 255.0;
    final double r = 0.13572138 +
        x *
            (4.61539260 +
                x *
                    (-42.66032258 +
                        x *
                            (132.13108234 +
                                x * (-152.94239396 + x * 59.28637943))));
    final double g = 0.09140261 +
        x *
            (2.19418839 +
                x *
                    (4.84296658 +
                        x *
                            (-14.18503333 +
                                x * (4.27729857 + x * 2.82956604))));
    final double b = 0.10667330 +
        x *
            (12.64194608 +
                x *
                    (-60.58204836 +
                        x *
                            (110.36276771 +
                                x * (-89.90310912 + x * 27.34824973))));

    final int base = i * 3;
    lut[base] = (r.clamp(0.0, 1.0) * 255.0).round();
    lut[base + 1] = (g.clamp(0.0, 1.0) * 255.0).round();
    lut[base + 2] = (b.clamp(0.0, 1.0) * 255.0).round();
  }
  return lut;
}

/// Converts a normalized `[0, 1]` depth map into an RGBA8888 buffer using
/// [colormap] (Turbo or Grayscale).
Uint8List depthToRgba(
  Float64List depth,
  int w,
  int h,
  DepthColormap colormap,
) {
  final int n = w * h;
  final Uint8List rgba = Uint8List(n * 4);

  if (colormap == DepthColormap.grayscale) {
    for (int i = 0; i < n; i++) {
      final int v = (depth[i].clamp(0.0, 1.0) * 255.0).round();
      final int base = i * 4;
      rgba[base] = v;
      rgba[base + 1] = v;
      rgba[base + 2] = v;
      rgba[base + 3] = 255;
    }
    return rgba;
  }

  for (int i = 0; i < n; i++) {
    final int idx = (depth[i].clamp(0.0, 1.0) * 255.0).round();
    final int lutBase = idx * 3;
    final int base = i * 4;
    rgba[base] = _turboLut[lutBase];
    rgba[base + 1] = _turboLut[lutBase + 1];
    rgba[base + 2] = _turboLut[lutBase + 2];
    rgba[base + 3] = 255;
  }

  return rgba;
}

/// Renders a glowing 3D-shaded holographic cyan sphere at [virtualDepth] onto
/// [rgbGuidance] with strict per-pixel depth occlusion:
/// if `sceneDepth[i] > virtualDepth`, the real foreground object hides the
/// virtual sphere (and its glow).
Uint8List compositeArOcclusion({
  required Uint8List rgbGuidance,
  required Float64List sceneDepth,
  required int width,
  required int height,
  required double virtualDepth,
  required double sphereCenterX,
  required double sphereCenterY,
}) {
  final Uint8List out = Uint8List.fromList(rgbGuidance);
  final double cx = sphereCenterX * width;
  final double cy = sphereCenterY * height;
  const double radius = 38.0;
  const double glowRadius = radius * 1.45;
  const double glowRadius2 = glowRadius * glowRadius;

  // Normalized directional key light from upper-left-front.
  const double lx = -0.45;
  const double ly = -0.52;
  const double lz = 0.725;
  // Blinn-Phong half-vector with view = (0, 0, 1).
  const double hx = -0.242;
  const double hy = -0.280;
  const double hz = 0.929;

  final int minX = (cx - glowRadius).floor().clamp(0, width - 1);
  final int maxX = (cx + glowRadius).ceil().clamp(0, width - 1);
  final int minY = (cy - glowRadius).floor().clamp(0, height - 1);
  final int maxY = (cy + glowRadius).ceil().clamp(0, height - 1);

  for (int y = minY; y <= maxY; y++) {
    final double dy = y - cy;
    final int row = y * width;

    for (int x = minX; x <= maxX; x++) {
      final int idx = row + x;

      // Per-pixel AR occlusion test: closer real foreground wins.
      if (sceneDepth[idx] > virtualDepth) {
        continue;
      }

      final double dx = x - cx;
      final double dist2 = dx * dx + dy * dy;
      if (dist2 > glowRadius2) {
        continue;
      }

      final double dist = math.sqrt(dist2);
      final int base = idx * 4;
      final double bgR = out[base].toDouble();
      final double bgG = out[base + 1].toDouble();
      final double bgB = out[base + 2].toDouble();

      if (dist >= radius + 0.75) {
        // Soft outer holographic cyan aura.
        final double t = 1.0 - (dist - radius) / (glowRadius - radius);
        final double glowAlpha = (t * t * 0.42).clamp(0.0, 0.42);
        out[base] = (bgR + (34.0 - bgR) * glowAlpha).round().clamp(0, 255);
        out[base + 1] = (bgG + (225.0 - bgG) * glowAlpha).round().clamp(0, 255);
        out[base + 2] = (bgB + (248.0 - bgB) * glowAlpha).round().clamp(0, 255);
        continue;
      }

      // Sphere surface shading.
      final double rNorm = (dist / radius).clamp(0.0, 1.0);
      final double nx = dx / radius;
      final double ny = dy / radius;
      final double nz = math.sqrt(math.max(0.0, 1.0 - rNorm * rNorm));

      final double diffuse = math.max(0.0, nx * lx + ny * ly + nz * lz);
      final double ndoth = math.max(0.0, nx * hx + ny * hy + nz * hz);
      final double spec = math.pow(ndoth, 36).toDouble();
      final double fresnel = math.pow(1.0 - nz, 2.4).toDouble();

      // Holographic cyan sphere palette.
      final double sR =
          (14.0 + 55.0 * diffuse + 230.0 * spec + 70.0 * fresnel)
              .clamp(0.0, 255.0);
      final double sG =
          (92.0 + 135.0 * diffuse + 245.0 * spec + 125.0 * fresnel)
              .clamp(0.0, 255.0);
      final double sB =
          (126.0 + 124.0 * diffuse + 255.0 * spec + 130.0 * fresnel)
              .clamp(0.0, 255.0);

      // Smooth 1.5px edge antialiasing blending into outer glow.
      final double edgeAlpha = dist <= radius - 0.75
          ? 0.94
          : ((radius + 0.75 - dist) / 1.5).clamp(0.0, 1.0) * 0.94;

      out[base] = (bgR * (1.0 - edgeAlpha) + sR * edgeAlpha).round().clamp(0, 255);
      out[base + 1] =
          (bgG * (1.0 - edgeAlpha) + sG * edgeAlpha).round().clamp(0, 255);
      out[base + 2] =
          (bgB * (1.0 - edgeAlpha) + sB * edgeAlpha).round().clamp(0, 255);
    }
  }

  return out;
}
