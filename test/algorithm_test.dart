import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_project/algorithms/guided_filter.dart';
import 'package:image_project/algorithms/pipeline.dart';
import 'package:image_project/algorithms/scene_generator.dart';
import 'package:image_project/algorithms/visualization.dart';
import 'package:image_project/models/scene_models.dart';

Float64List _naiveBoxFilter(Float64List src, int w, int h, int r) {
  final Float64List dst = Float64List(w * h);
  for (int y = 0; y < h; y++) {
    final int y0 = math.max(0, y - r);
    final int y1 = math.min(h - 1, y + r);
    for (int x = 0; x < w; x++) {
      final int x0 = math.max(0, x - r);
      final int x1 = math.min(w - 1, x + r);
      double sum = 0.0;
      int count = 0;
      for (int yy = y0; yy <= y1; yy++) {
        for (int xx = x0; xx <= x1; xx++) {
          sum += src[yy * w + xx];
          count++;
        }
      }
      dst[y * w + x] = sum / count;
    }
  }
  return dst;
}

void main() {
  group('O(1) Integral-Image boxFilter', () {
    test('matches naive O(r^2) box filter for multiple radii', () {
      const int w = 24;
      const int h = 18;
      final math.Random rng = math.Random(42);
      final Float64List src = Float64List.fromList(
        List<double>.generate(w * h, (_) => rng.nextDouble()),
      );

      for (final int r in [1, 3, 7, 16]) {
        final Float64List fast = boxFilter(src, w, h, r);
        final Float64List ref = _naiveBoxFilter(src, w, h, r);

        expect(fast.length, ref.length);
        for (int i = 0; i < fast.length; i++) {
          expect(fast[i], closeTo(ref[i], 1e-9));
        }
      }
    });
  });

  group('3x3 Median Filter', () {
    test('removes isolated salt-and-pepper outliers cleanly', () {
      const int w = 11;
      const int h = 11;
      final Float64List src = Float64List.fromList(
        List<double>.filled(w * h, 0.5),
      );
      src[3 * w + 3] = 1.0;
      src[7 * w + 6] = 0.0;
      src[0] = 1.0;

      final Float64List filtered = medianFilter3x3(src, w, h);
      for (int i = 0; i < filtered.length; i++) {
        expect(filtered[i], closeTo(0.5, 1e-12));
      }
    });
  });

  group('Refinement Pipeline on Synthetic Scenes', () {
    test('achieves > 8 dB PSNR improvement and lower RMSE on both scenes', () {
      final Map<SceneId, SyntheticScene> scenes = buildAllSyntheticScenes();

      for (final SyntheticScene scene in scenes.values) {
        final RefinementResult res = runDepthRefinementPipeline(
          RefinementRequest(
            width: scene.width,
            height: scene.height,
            guidanceGray: scene.guidanceGray,
            rawNoisyDepth: scene.rawNoisyDepth,
            groundTruthDepth: scene.groundTruthDepth,
            rgbGuidance: scene.rgbGuidance,
            params: FilterParams.defaults,
            virtualDepth: scene.defaultVirtualDepth,
            sphereCenterX: scene.defaultSphereCenterX,
            sphereCenterY: scene.defaultSphereCenterY,
            colormap: DepthColormap.turbo,
          ),
        );

        expect(res.refinedRmse, lessThan(res.rawRmse));
        expect(res.refinedPsnr, greaterThan(res.rawPsnr + 8.0));
        expect(res.processingTimeMs, greaterThanOrEqualTo(0.0));
      }
    });
  });

  group('AR Occlusion Compositing', () {
    test('occludes virtual sphere where sceneDepth > virtualDepth', () {
      const int w = 100;
      const int h = 100;
      final Uint8List rgb = Uint8List(w * h * 4);
      final Float64List depth = Float64List(w * h);

      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          final int idx = y * w + x;
          final int base = idx * 4;
          rgb[base] = 30;
          rgb[base + 1] = 40;
          rgb[base + 2] = 50;
          rgb[base + 3] = 255;
          // Left half is foreground (0.90), right half is background (0.20).
          depth[idx] = x < 50 ? 0.90 : 0.20;
        }
      }

      final Uint8List out = compositeArOcclusion(
        rgbGuidance: rgb,
        sceneDepth: depth,
        width: w,
        height: h,
        virtualDepth: 0.60,
        sphereCenterX: 0.50,
        sphereCenterY: 0.50,
      );

      // Pixel at (40, 50) is inside sphere radius and occluded by 0.90 > 0.60.
      final int occludedBase = (50 * w + 40) * 4;
      expect(out[occludedBase], 30);
      expect(out[occludedBase + 1], 40);
      expect(out[occludedBase + 2], 50);

      // Pixel at (60, 50) is inside sphere radius and in front of 0.20 <= 0.60.
      final int visibleBase = (50 * w + 60) * 4;
      expect(out[visibleBase + 2], greaterThan(100));
    });
  });
}
