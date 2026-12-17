import 'dart:math' as math;
import 'dart:typed_data';

import '../models/scene_models.dart';
import 'guided_filter.dart';

const int kSceneWidth = 240;
const int kSceneHeight = 180;

/// Generates both built-in procedural scenes deterministically in memory.
Map<SceneId, SyntheticScene> buildAllSyntheticScenes() {
  return {
    SceneId.xrDesk: _generateXrDeskScene(),
    SceneId.overlappingShapes: _generateOverlappingShapesScene(),
  };
}

SyntheticScene _generateXrDeskScene() {
  const int w = kSceneWidth;
  const int h = kSceneHeight;
  const int n = w * h;
  final Uint8List rgb = Uint8List(n * 4);
  final Float64List gtDepth = Float64List(n);
  final math.Random rng = math.Random(202501);

  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final int idx = y * w + x;

      // 1. Background softly textured studio wall (depth 0.20)
      final double dxWall = (x - w * 0.5) / w;
      final double dyWall = (y - h * 0.42) / h;
      final double radial = math.exp(-(dxWall * dxWall + dyWall * dyWall) * 3.8);
      final double plaster = (rng.nextDouble() - 0.5) * 7.0;
      double r = 34.0 + 18.0 * radial + plaster;
      double g = 46.0 + 20.0 * radial + plaster;
      double b = 64.0 + 24.0 * radial + plaster;
      double depth = 0.20;

      // Grounded dark desk plane at the bottom (depth 0.32)
      if (y >= 146) {
        final double deskShade = 1.0 - (y - 146) / 60.0 * 0.25;
        r = 22.0 * deskShade + plaster * 0.4;
        g = 28.0 * deskShade + plaster * 0.4;
        b = 38.0 * deskShade + plaster * 0.4;
        depth = 0.32;
      }

      // 2. Mid-ground geometric stand (right-of-center, depth 0.55)
      final bool inStandBase = x >= 124 && x <= 194 && y >= 140 && y <= 154;
      final bool inStandPillar = x >= 150 && x <= 168 && y >= 62 && y <= 140;
      final bool inStandTop = x >= 126 && x <= 192 && y >= 48 && y <= 63;
      if (inStandBase || inStandPillar || inStandTop) {
        final double shade = inStandTop
            ? 1.06 - (x - 126) / 140.0 * 0.14
            : (inStandPillar
                ? 0.94 + math.sin((x - 150) / 18.0 * math.pi) * 0.12
                : 0.90);
        r = 198.0 * shade;
        g = 156.0 * shade;
        b = 94.0 * shade;
        depth = 0.55;
      }

      // 3. Foreground geometric ceramic cup + companion block (left-of-center, depth 0.85)
      final bool inCupBody = x >= 44 && x <= 104 && y >= 66 && y <= 158;
      // Top rim ellipse
      final double rimDx = (x - 74.0) / 30.0;
      final double rimDy = (y - 66.0) / 8.0;
      final bool inCupRim = rimDx * rimDx + rimDy * rimDy <= 1.0;

      // Geometric handle on right side extending toward x = 122
      final double hDx = (x - 104.0) / 18.0;
      final double hDy = (y - 110.0) / 22.0;
      final double hDist = hDx * hDx + hDy * hDy;
      final bool inCupHandle = x >= 102 && hDist <= 1.0 && hDist >= 0.34;

      // Small foreground calibration cube beside the cup
      final bool inCube = x >= 24 && x <= 48 && y >= 124 && y <= 158;

      if (inCupBody || inCupRim || inCupHandle || inCube) {
        double lumScale = 1.0;
        if (inCupRim) {
          lumScale = rimDx * rimDx + rimDy * rimDy < 0.68 ? 0.84 : 1.04;
        } else if (inCupBody) {
          final double cyl = ((x - 74.0) / 30.0).clamp(-1.0, 1.0);
          lumScale = 0.96 - 0.16 * cyl + 0.08 * math.exp(-math.pow(cyl + 0.35, 2) * 8.0);
        } else if (inCube) {
          lumScale = y < 134 ? 1.02 : 0.88;
        }
        r = 228.0 * lumScale;
        g = 235.0 * lumScale;
        b = 244.0 * lumScale;
        depth = 0.85;
      }

      _writePixel(rgb, idx, r, g, b);
      gtDepth[idx] = depth;
    }
  }

  final Float64List guidanceGray = _rgbToGray(rgb, n);
  final Float64List rawDepth = _corruptDepthMap(
    gtDepth,
    w,
    h,
    shiftX: 3,
    blurRadius: 4,
    noiseSigma: 0.085,
    outlierProb: 0.045,
    seed: 90125,
  );

  return SyntheticScene(
    id: SceneId.xrDesk,
    name: SceneId.xrDesk.fullName,
    subtitle: 'Cup (0.85) · Stand (0.55) · Wall (0.20)',
    depthHint: SceneId.xrDesk.depthHint,
    width: w,
    height: h,
    rgbGuidance: rgb,
    guidanceGray: guidanceGray,
    groundTruthDepth: gtDepth,
    rawNoisyDepth: rawDepth,
    defaultVirtualDepth: 0.68,
    defaultSphereCenterX: 0.48,
    defaultSphereCenterY: 0.54,
  );
}

SyntheticScene _generateOverlappingShapesScene() {
  const int w = kSceneWidth;
  const int h = kSceneHeight;
  const int n = w * h;
  final Uint8List rgb = Uint8List(n * 4);
  final Float64List gtDepth = Float64List(n);

  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final int idx = y * w + x;

      // Deep navy-charcoal background (depth 0.12)
      final double vx = (x - w * 0.5) / w;
      final double vy = (y - h * 0.5) / h;
      final double vig = math.exp(-(vx * vx + vy * vy) * 2.5);
      double r = 20.0 + 10.0 * vig;
      double g = 27.0 + 12.0 * vig;
      double b = 42.0 + 16.0 * vig;
      double depth = 0.12;

      // Plane 1 (depth 0.34): Steel-blue geometric rectangle
      if (x >= 22 && x <= 144 && y >= 18 && y <= 122) {
        final double grad = 0.94 + 0.08 * (1.0 - (x - 22) / 122.0);
        r = 56.0 * grad;
        g = 94.0 * grad;
        b = 146.0 * grad;
        depth = 0.34;
      }

      // Plane 2 (depth 0.56): Emerald-mint rotated diamond block
      final double dDiamond = ((x - 154).abs() * 0.92 + (y - 82).abs() * 1.15);
      if (dDiamond <= 60.0) {
        final double grad = 0.95 + 0.08 * (1.0 - dDiamond / 60.0);
        r = 54.0 * grad;
        g = 178.0 * grad;
        b = 136.0 * grad;
        depth = 0.56;
      }

      // Plane 3 (depth 0.76): Warm gold circle
      final double cDx = x - 142.0;
      final double cDy = y - 114.0;
      final double cDist2 = cDx * cDx + cDy * cDy;
      if (cDist2 <= 43.0 * 43.0) {
        final double shade = 1.0 - math.sqrt(cDist2) / 180.0;
        r = 232.0 * shade;
        g = 186.0 * shade;
        b = 72.0 * shade;
        depth = 0.76;
      }

      // Plane 4 (depth 0.94): Crisp ice-white foreground square
      if (x >= 50 && x <= 124 && y >= 78 && y <= 154) {
        final double shade = 1.0 - (x - 50) / 74.0 * 0.06 - (y - 78) / 76.0 * 0.05;
        r = 238.0 * shade;
        g = 244.0 * shade;
        b = 250.0 * shade;
        depth = 0.94;
      }

      _writePixel(rgb, idx, r, g, b);
      gtDepth[idx] = depth;
    }
  }

  final Float64List guidanceGray = _rgbToGray(rgb, n);
  final Float64List rawDepth = _corruptDepthMap(
    gtDepth,
    w,
    h,
    shiftX: 3,
    blurRadius: 4,
    noiseSigma: 0.095,
    outlierProb: 0.048,
    seed: 202502,
  );

  return SyntheticScene(
    id: SceneId.overlappingShapes,
    name: SceneId.overlappingShapes.fullName,
    subtitle: '4 Depth Planes (0.34 → 0.94)',
    depthHint: SceneId.overlappingShapes.depthHint,
    width: w,
    height: h,
    rgbGuidance: rgb,
    guidanceGray: guidanceGray,
    groundTruthDepth: gtDepth,
    rawNoisyDepth: rawDepth,
    defaultVirtualDepth: 0.66,
    defaultSphereCenterX: 0.50,
    defaultSphereCenterY: 0.54,
  );
}

void _writePixel(Uint8List rgba, int pixelIndex, double r, double g, double b) {
  final int base = pixelIndex * 4;
  rgba[base] = r.round().clamp(0, 255);
  rgba[base + 1] = g.round().clamp(0, 255);
  rgba[base + 2] = b.round().clamp(0, 255);
  rgba[base + 3] = 255;
}

Float64List _rgbToGray(Uint8List rgba, int n) {
  final Float64List gray = Float64List(n);
  for (int i = 0; i < n; i++) {
    final int base = i * 4;
    gray[i] = (0.299 * rgba[base] +
            0.587 * rgba[base + 1] +
            0.114 * rgba[base + 2]) /
        255.0;
  }
  return gray;
}

/// Simulates realistic noisy stereo/XR passthrough depth from ground truth:
/// 1. Horizontal disparity misalignment (+shiftX pixels)
/// 2. Two-pass O(1) box blur causing bleeding/halos across depth edges
/// 3. Zero-mean Gaussian sensor noise (Box-Muller)
/// 4. Salt-and-pepper disparity outliers (0.0 / 1.0 spikes)
Float64List _corruptDepthMap(
  Float64List gt,
  int w,
  int h, {
  required int shiftX,
  required int blurRadius,
  required double noiseSigma,
  required double outlierProb,
  required int seed,
}) {
  final int n = w * h;
  final Float64List shifted = Float64List(n);
  for (int y = 0; y < h; y++) {
    final int row = y * w;
    for (int x = 0; x < w; x++) {
      final int sx = (x - shiftX).clamp(0, w - 1);
      shifted[row + x] = gt[row + sx];
    }
  }

  Float64List blurred = boxFilter(shifted, w, h, blurRadius);
  blurred = boxFilter(blurred, w, h, blurRadius);

  final math.Random rng = math.Random(seed);
  final Float64List out = Float64List(n);

  for (int i = 0; i < n; i++) {
    final double u1 = math.max(1e-7, rng.nextDouble());
    final double u2 = rng.nextDouble();
    final double z0 = math.sqrt(-2.0 * math.log(u1)) * math.cos(2.0 * math.pi * u2);
    double v = blurred[i] + z0 * noiseSigma;

    if (rng.nextDouble() < outlierProb) {
      v = rng.nextBool() ? 1.0 : 0.0;
    }

    out[i] = v < 0.0 ? 0.0 : (v > 1.0 ? 1.0 : v);
  }

  return out;
}
