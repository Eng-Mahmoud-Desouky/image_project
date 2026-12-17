import 'dart:math' as math;
import 'dart:typed_data';

import '../models/scene_models.dart';

/// Computes an exact O(1)-per-pixel box filter using a 2D Integral Image
/// (Summed-Area Table), independent of window radius [r].
///
/// At image borders, the box window `[x - r, x + r] x [y - r, y + r]` is clamped
/// to `[0, w - 1] x [0, h - 1]` and normalized by the exact clamped pixel count.
Float64List boxFilter(Float64List src, int w, int h, int r) {
  final int stride = w + 1;
  final Float64List sat = Float64List(stride * (h + 1));

  // Build 1-indexed zero-padded summed-area table.
  for (int y = 0; y < h; y++) {
    final int srcRow = y * w;
    final int satRow = (y + 1) * stride;
    final int satPrevRow = y * stride;
    double rowSum = 0.0;
    for (int x = 0; x < w; x++) {
      rowSum += src[srcRow + x];
      sat[satRow + x + 1] = sat[satPrevRow + x + 1] + rowSum;
    }
  }

  final Float64List dst = Float64List(w * h);
  for (int y = 0; y < h; y++) {
    final int y0 = y - r < 0 ? 0 : y - r;
    final int y1 = y + r >= h ? h - 1 : y + r;
    final int satY0 = y0 * stride;
    final int satY1 = (y1 + 1) * stride;
    final int dy = y1 - y0 + 1;
    final int dstRow = y * w;

    for (int x = 0; x < w; x++) {
      final int x0 = x - r < 0 ? 0 : x - r;
      final int x1 = x + r >= w ? w - 1 : x + r;
      final double sum = sat[satY1 + x1 + 1] -
          sat[satY0 + x1 + 1] -
          sat[satY1 + x0] +
          sat[satY0 + x0];
      final int area = dy * (x1 - x0 + 1);
      dst[dstRow + x] = sum / area;
    }
  }

  return dst;
}

/// Fast zero-allocation 3x3 median filter to strip salt-and-pepper disparity
/// outliers before or after linear guided filtering.
Float64List medianFilter3x3(Float64List src, int w, int h) {
  final Float64List dst = Float64List(w * h);
  final Float64List win = Float64List(9);

  for (int y = 0; y < h; y++) {
    final int ym1 = y > 0 ? y - 1 : 0;
    final int yp1 = y + 1 < h ? y + 1 : h - 1;
    final int row0 = ym1 * w;
    final int row1 = y * w;
    final int row2 = yp1 * w;

    for (int x = 0; x < w; x++) {
      final int xm1 = x > 0 ? x - 1 : 0;
      final int xp1 = x + 1 < w ? x + 1 : w - 1;

      win[0] = src[row0 + xm1];
      win[1] = src[row0 + x];
      win[2] = src[row0 + xp1];
      win[3] = src[row1 + xm1];
      win[4] = src[row1 + x];
      win[5] = src[row1 + xp1];
      win[6] = src[row2 + xm1];
      win[7] = src[row2 + x];
      win[8] = src[row2 + xp1];

      // Insertion sort 9 elements in-place; median lands at win[4].
      for (int i = 1; i < 9; i++) {
        final double key = win[i];
        int j = i - 1;
        while (j >= 0 && win[j] > key) {
          win[j + 1] = win[j];
          j--;
        }
        win[j + 1] = key;
      }

      dst[row1 + x] = win[4];
    }
  }

  return dst;
}

/// Single pass of the O(1) Guided Image Filter (He et al. / 2025 ASW-Stereo).
///
/// Uses normalized grayscale guidance [guidanceI] in [0, 1] and input depth
/// [inputP] in [0, 1] with box radius [r] and regularization [eps].
Float64List guidedFilterPass(
  Float64List guidanceI,
  Float64List inputP,
  int w,
  int h,
  int r,
  double eps,
) {
  final int n = w * h;
  final Float64List ii = Float64List(n);
  final Float64List ip = Float64List(n);

  for (int i = 0; i < n; i++) {
    final double g = guidanceI[i];
    ii[i] = g * g;
    ip[i] = g * inputP[i];
  }

  final Float64List meanI = boxFilter(guidanceI, w, h, r);
  final Float64List meanP = boxFilter(inputP, w, h, r);
  final Float64List corrI = boxFilter(ii, w, h, r);
  final Float64List corrIp = boxFilter(ip, w, h, r);

  final Float64List a = Float64List(n);
  final Float64List b = Float64List(n);

  for (int i = 0; i < n; i++) {
    final double mI = meanI[i];
    final double mP = meanP[i];
    final double varI = math.max(0.0, corrI[i] - mI * mI);
    final double covIp = corrIp[i] - mI * mP;
    final double ai = covIp / (varI + eps);
    a[i] = ai;
    b[i] = mP - ai * mI;
  }

  final Float64List meanA = boxFilter(a, w, h, r);
  final Float64List meanB = boxFilter(b, w, h, r);

  final Float64List q = Float64List(n);
  for (int i = 0; i < n; i++) {
    final double val = meanA[i] * guidanceI[i] + meanB[i];
    q[i] = val < 0.0 ? 0.0 : (val > 1.0 ? 1.0 : val);
  }

  return q;
}

/// Runs the iterative Guided Image Filter pipeline (optionally preceded by a
/// 3x3 median outlier-removal pass) and measures execution time via [Stopwatch].
({Float64List depth, double elapsedMs}) refineDepthIterative(
  Float64List guidanceI,
  Float64List rawDepth,
  int w,
  int h,
  FilterParams params,
) {
  final Stopwatch sw = Stopwatch()..start();

  Float64List current = params.useMedianFilter
      ? medianFilter3x3(rawDepth, w, h)
      : Float64List.fromList(rawDepth);

  for (int iter = 0; iter < params.iterations; iter++) {
    current = guidedFilterPass(
      guidanceI,
      current,
      w,
      h,
      params.radius,
      params.epsilon,
    );
  }

  sw.stop();
  return (
    depth: current,
    elapsedMs: sw.elapsedMicroseconds / 1000.0,
  );
}

/// Computes Root Mean Squared Error (RMSE) and Peak Signal-to-Noise Ratio
/// (PSNR in dB, peak = 1.0) against [groundTruth].
({double rmse, double psnr}) computeDepthMetrics(
  Float64List estimate,
  Float64List groundTruth,
) {
  final int n = estimate.length;
  double sumSq = 0.0;
  for (int i = 0; i < n; i++) {
    final double diff = estimate[i] - groundTruth[i];
    sumSq += diff * diff;
  }
  final double mse = sumSq / n;
  final double rmse = math.sqrt(mse);
  final double psnr = mse <= 1e-12 ? 99.9 : 10.0 * math.log(1.0 / mse) / math.ln10;
  return (rmse: rmse, psnr: psnr);
}
