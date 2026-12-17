import 'dart:typed_data';

/// Built-in procedural test scenes for XR/AR depth refinement.
enum SceneId {
  xrDesk(
    label: 'Scene 1: XR Desk',
    fullName: 'XR Desk Occlusion',
    depthHint: 'Wall 0.20 · Stand 0.55 · Cup 0.85',
  ),
  overlappingShapes(
    label: 'Scene 2: Shapes',
    fullName: 'Overlapping Shapes',
    depthHint: 'Planes: 0.34 · 0.56 · 0.76 · 0.94',
  );

  const SceneId({
    required this.label,
    required this.fullName,
    required this.depthHint,
  });

  final String label;
  final String fullName;
  final String depthHint;
}

/// Interactive visualization tabs in the lab UI.
enum ViewMode {
  arOcclusion(label: 'AR Occlusion'),
  depthMap(label: 'Depth Map'),
  guidanceRgb(label: 'Guidance RGB');

  const ViewMode({required this.label});

  final String label;
}

/// Colormaps available for visualizing normalized [0, 1] depth maps.
enum DepthColormap {
  turbo(label: 'Turbo'),
  grayscale(label: 'Grayscale');

  const DepthColormap({required this.label});

  final String label;
}

/// Procedural synthetic scene containing sharp RGB guidance, exact ground-truth
/// depth, and simulated noisy/misaligned stereo passthrough raw depth.
class SyntheticScene {
  const SyntheticScene({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.depthHint,
    required this.width,
    required this.height,
    required this.rgbGuidance,
    required this.guidanceGray,
    required this.groundTruthDepth,
    required this.rawNoisyDepth,
    required this.defaultVirtualDepth,
    required this.defaultSphereCenterX,
    required this.defaultSphereCenterY,
  });

  final SceneId id;
  final String name;
  final String subtitle;
  final String depthHint;
  final int width;
  final int height;
  final Uint8List rgbGuidance;
  final Float64List guidanceGray;
  final Float64List groundTruthDepth;
  final Float64List rawNoisyDepth;
  final double defaultVirtualDepth;
  final double defaultSphereCenterX;
  final double defaultSphereCenterY;
}

/// Tunable parameters for the O(1) Guided Image Filter & refinement pipeline.
class FilterParams {
  const FilterParams({
    this.radius = 6,
    this.epsilon = 0.002,
    this.iterations = 2,
    this.useMedianFilter = true,
  });

  static const FilterParams defaults = FilterParams();

  final int radius;
  final double epsilon;
  final int iterations;
  final bool useMedianFilter;

  FilterParams copyWith({
    int? radius,
    double? epsilon,
    int? iterations,
    bool? useMedianFilter,
  }) {
    return FilterParams(
      radius: radius ?? this.radius,
      epsilon: epsilon ?? this.epsilon,
      iterations: iterations ?? this.iterations,
      useMedianFilter: useMedianFilter ?? this.useMedianFilter,
    );
  }
}

/// Isolate payload for full depth refinement, metric computation, and image rendering.
class RefinementRequest {
  const RefinementRequest({
    required this.width,
    required this.height,
    required this.guidanceGray,
    required this.rawNoisyDepth,
    required this.groundTruthDepth,
    required this.rgbGuidance,
    required this.params,
    required this.virtualDepth,
    required this.sphereCenterX,
    required this.sphereCenterY,
    required this.colormap,
  });

  final int width;
  final int height;
  final Float64List guidanceGray;
  final Float64List rawNoisyDepth;
  final Float64List groundTruthDepth;
  final Uint8List rgbGuidance;
  final FilterParams params;
  final double virtualDepth;
  final double sphereCenterX;
  final double sphereCenterY;
  final DepthColormap colormap;
}

/// Isolate response containing refined depth buffer, metrics, and RGBA textures.
class RefinementResult {
  const RefinementResult({
    required this.refinedDepth,
    required this.rawRmse,
    required this.refinedRmse,
    required this.rawPsnr,
    required this.refinedPsnr,
    required this.processingTimeMs,
    required this.rawDepthRgba,
    required this.refinedDepthRgba,
    required this.groundTruthDepthRgba,
    required this.arRawOcclusionRgba,
    required this.arRefinedOcclusionRgba,
  });

  final Float64List refinedDepth;
  final double rawRmse;
  final double refinedRmse;
  final double rawPsnr;
  final double refinedPsnr;
  final double processingTimeMs;
  final Uint8List rawDepthRgba;
  final Uint8List refinedDepthRgba;
  final Uint8List groundTruthDepthRgba;
  final Uint8List arRawOcclusionRgba;
  final Uint8List arRefinedOcclusionRgba;
}

/// Lightweight isolate payload for real-time AR sphere depth compositing.
class ArCompositeRequest {
  const ArCompositeRequest({
    required this.width,
    required this.height,
    required this.rgbGuidance,
    required this.rawNoisyDepth,
    required this.refinedDepth,
    required this.virtualDepth,
    required this.sphereCenterX,
    required this.sphereCenterY,
  });

  final int width;
  final int height;
  final Uint8List rgbGuidance;
  final Float64List rawNoisyDepth;
  final Float64List refinedDepth;
  final double virtualDepth;
  final double sphereCenterX;
  final double sphereCenterY;
}

/// Lightweight isolate result for AR occlusion compositing.
class ArCompositeResult {
  const ArCompositeResult({
    required this.arRawOcclusionRgba,
    required this.arRefinedOcclusionRgba,
  });

  final Uint8List arRawOcclusionRgba;
  final Uint8List arRefinedOcclusionRgba;
}

/// Lightweight isolate payload for re-colorizing depth maps on colormap switch.
class ColorizeRequest {
  const ColorizeRequest({
    required this.width,
    required this.height,
    required this.rawNoisyDepth,
    required this.refinedDepth,
    required this.groundTruthDepth,
    required this.colormap,
  });

  final int width;
  final int height;
  final Float64List rawNoisyDepth;
  final Float64List refinedDepth;
  final Float64List groundTruthDepth;
  final DepthColormap colormap;
}

/// Lightweight isolate result containing re-colorized depth RGBA buffers.
class ColorizeResult {
  const ColorizeResult({
    required this.rawDepthRgba,
    required this.refinedDepthRgba,
    required this.groundTruthDepthRgba,
  });

  final Uint8List rawDepthRgba;
  final Uint8List refinedDepthRgba;
  final Uint8List groundTruthDepthRgba;
}
