import 'dart:typed_data';

import '../models/scene_models.dart';
import 'guided_filter.dart';
import 'visualization.dart';

/// Top-level isolate entry point for full depth refinement, quantitative
/// evaluation, depth colorization, and AR occlusion compositing.
RefinementResult runDepthRefinementPipeline(RefinementRequest req) {
  final ({Float64List depth, double elapsedMs}) refined = refineDepthIterative(
    req.guidanceGray,
    req.rawNoisyDepth,
    req.width,
    req.height,
    req.params,
  );

  final rawMetrics = computeDepthMetrics(
    req.rawNoisyDepth,
    req.groundTruthDepth,
  );
  final refinedMetrics = computeDepthMetrics(
    refined.depth,
    req.groundTruthDepth,
  );

  final rawDepthRgba = depthToRgba(
    req.rawNoisyDepth,
    req.width,
    req.height,
    req.colormap,
  );
  final refinedDepthRgba = depthToRgba(
    refined.depth,
    req.width,
    req.height,
    req.colormap,
  );
  final gtDepthRgba = depthToRgba(
    req.groundTruthDepth,
    req.width,
    req.height,
    req.colormap,
  );

  final arRawRgba = compositeArOcclusion(
    rgbGuidance: req.rgbGuidance,
    sceneDepth: req.rawNoisyDepth,
    width: req.width,
    height: req.height,
    virtualDepth: req.virtualDepth,
    sphereCenterX: req.sphereCenterX,
    sphereCenterY: req.sphereCenterY,
  );
  final arRefinedRgba = compositeArOcclusion(
    rgbGuidance: req.rgbGuidance,
    sceneDepth: refined.depth,
    width: req.width,
    height: req.height,
    virtualDepth: req.virtualDepth,
    sphereCenterX: req.sphereCenterX,
    sphereCenterY: req.sphereCenterY,
  );

  return RefinementResult(
    refinedDepth: refined.depth,
    rawRmse: rawMetrics.rmse,
    refinedRmse: refinedMetrics.rmse,
    rawPsnr: rawMetrics.psnr,
    refinedPsnr: refinedMetrics.psnr,
    processingTimeMs: refined.elapsedMs,
    rawDepthRgba: rawDepthRgba,
    refinedDepthRgba: refinedDepthRgba,
    groundTruthDepthRgba: gtDepthRgba,
    arRawOcclusionRgba: arRawRgba,
    arRefinedOcclusionRgba: arRefinedRgba,
  );
}

/// Top-level isolate entry point for updating AR occlusion compositing when
/// only `virtualDepth` changes (without re-running the Guided Filter).
ArCompositeResult runArOcclusionComposite(ArCompositeRequest req) {
  final arRawRgba = compositeArOcclusion(
    rgbGuidance: req.rgbGuidance,
    sceneDepth: req.rawNoisyDepth,
    width: req.width,
    height: req.height,
    virtualDepth: req.virtualDepth,
    sphereCenterX: req.sphereCenterX,
    sphereCenterY: req.sphereCenterY,
  );
  final arRefinedRgba = compositeArOcclusion(
    rgbGuidance: req.rgbGuidance,
    sceneDepth: req.refinedDepth,
    width: req.width,
    height: req.height,
    virtualDepth: req.virtualDepth,
    sphereCenterX: req.sphereCenterX,
    sphereCenterY: req.sphereCenterY,
  );

  return ArCompositeResult(
    arRawOcclusionRgba: arRawRgba,
    arRefinedOcclusionRgba: arRefinedRgba,
  );
}

/// Top-level isolate entry point for switching depth colormap (Turbo/Grayscale).
ColorizeResult runDepthColorize(ColorizeRequest req) {
  return ColorizeResult(
    rawDepthRgba: depthToRgba(
      req.rawNoisyDepth,
      req.width,
      req.height,
      req.colormap,
    ),
    refinedDepthRgba: depthToRgba(
      req.refinedDepth,
      req.width,
      req.height,
      req.colormap,
    ),
    groundTruthDepthRgba: depthToRgba(
      req.groundTruthDepth,
      req.width,
      req.height,
      req.colormap,
    ),
  );
}
