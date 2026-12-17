import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'algorithms/pipeline.dart';
import 'algorithms/scene_generator.dart';
import 'models/scene_models.dart';
import 'utils/image_decoder.dart';
import 'widgets/metrics_dashboard.dart';
import 'widgets/parameter_controls.dart';
import 'widgets/split_comparison_viewer.dart';

void main() {
  runApp(const DepthLabApp());
}

class DepthLabApp extends StatelessWidget {
  const DepthLabApp({super.key});

  @override
  Widget build(BuildContext context) {
    const Color cyanPrimary = Color(0xFF22D3EE);
    const Color emeraldSecondary = Color(0xFF34D399);
    const Color scaffoldBg = Color(0xFF0B0F17);
    const Color cardSurface = Color(0xFF131A26);

    final ColorScheme darkScheme = ColorScheme.fromSeed(
      seedColor: cyanPrimary,
      brightness: Brightness.dark,
    ).copyWith(
      primary: cyanPrimary,
      onPrimary: const Color(0xFF05131A),
      secondary: emeraldSecondary,
      surface: cardSurface,
      surfaceContainerHighest: const Color(0xFF1B2434),
      outline: const Color(0xFF263348),
    );

    return MaterialApp(
      title: 'XR Depth Refinement Lab',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: darkScheme,
        scaffoldBackgroundColor: scaffoldBg,
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0E1420),
          foregroundColor: Color(0xFFF1F5F9),
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        chipTheme: ChipThemeData(
          backgroundColor: const Color(0xFF131A26),
          selectedColor: cyanPrimary.withValues(alpha: 0.2),
          side: const BorderSide(color: Color(0xFF263348)),
          labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
        ),
      ),
      home: const DepthLabHomePage(),
    );
  }
}

class DepthLabHomePage extends StatefulWidget {
  const DepthLabHomePage({super.key});

  @override
  State<DepthLabHomePage> createState() => _DepthLabHomePageState();
}

class _DepthLabHomePageState extends State<DepthLabHomePage> {
  late final Map<SceneId, SyntheticScene> _scenes;
  SceneId _selectedSceneId = SceneId.xrDesk;
  ViewMode _viewMode = ViewMode.arOcclusion;
  DepthColormap _colormap = DepthColormap.turbo;

  FilterParams _params = FilterParams.defaults;
  late double _virtualDepth;
  double _splitPosition = 0.5;

  Timer? _debounceTimer;
  int _pipelineVersion = 0;
  int _arVersion = 0;
  int _colorizeVersion = 0;
  bool _isRefining = false;
  bool _isArUpdating = false;
  bool _arPending = false;

  Float64List? _latestRefinedDepth;
  double? _rawPsnr;
  double? _refinedPsnr;
  double? _rawRmse;
  double? _refinedRmse;
  double? _processingTimeMs;

  ui.Image? _rgbGuidanceImage;
  ui.Image? _rawDepthImage;
  ui.Image? _refinedDepthImage;
  ui.Image? _gtDepthImage;
  ui.Image? _arRawImage;
  ui.Image? _arRefinedImage;

  SyntheticScene get _scene => _scenes[_selectedSceneId]!;

  @override
  void initState() {
    super.initState();
    _scenes = buildAllSyntheticScenes();
    _virtualDepth = _scene.defaultVirtualDepth;
    _decodeGuidanceForCurrentScene();
    _runFullRefinement();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _rgbGuidanceImage?.dispose();
    _rawDepthImage?.dispose();
    _refinedDepthImage?.dispose();
    _gtDepthImage?.dispose();
    _arRawImage?.dispose();
    _arRefinedImage?.dispose();
    super.dispose();
  }

  Future<void> _decodeGuidanceForCurrentScene() async {
    final SyntheticScene scene = _scene;
    final int version = ++_pipelineVersion;
    final ui.Image guidanceImg = await decodeRgbaImage(
      scene.rgbGuidance,
      scene.width,
      scene.height,
    );
    if (!mounted || version != _pipelineVersion) {
      guidanceImg.dispose();
      return;
    }
    final ui.Image? old = _rgbGuidanceImage;
    setState(() {
      _rgbGuidanceImage = guidanceImg;
    });
    safeDisposeImages([old]);
  }

  void _scheduleFullRefinement({bool immediate = false}) {
    _debounceTimer?.cancel();
    if (immediate) {
      _runFullRefinement();
      return;
    }
    _debounceTimer = Timer(const Duration(milliseconds: 35), _runFullRefinement);
  }

  Future<void> _runFullRefinement() async {
    final SyntheticScene scene = _scene;
    final int version = ++_pipelineVersion;
    // Invalidate in-flight AR/colorize updates so they don't overwrite newer textures.
    _arVersion++;
    _colorizeVersion++;

    if (mounted) {
      setState(() => _isRefining = true);
    }

    final RefinementRequest req = RefinementRequest(
      width: scene.width,
      height: scene.height,
      guidanceGray: scene.guidanceGray,
      rawNoisyDepth: scene.rawNoisyDepth,
      groundTruthDepth: scene.groundTruthDepth,
      rgbGuidance: scene.rgbGuidance,
      params: _params,
      virtualDepth: _virtualDepth,
      sphereCenterX: scene.defaultSphereCenterX,
      sphereCenterY: scene.defaultSphereCenterY,
      colormap: _colormap,
    );

    final RefinementResult res = await compute(runDepthRefinementPipeline, req);
    if (!mounted || version != _pipelineVersion) return;

    final List<ui.Image> decoded = await Future.wait([
      decodeRgbaImage(res.rawDepthRgba, scene.width, scene.height),
      decodeRgbaImage(res.refinedDepthRgba, scene.width, scene.height),
      decodeRgbaImage(res.groundTruthDepthRgba, scene.width, scene.height),
      decodeRgbaImage(res.arRawOcclusionRgba, scene.width, scene.height),
      decodeRgbaImage(res.arRefinedOcclusionRgba, scene.width, scene.height),
      if (_rgbGuidanceImage == null)
        decodeRgbaImage(scene.rgbGuidance, scene.width, scene.height),
    ]);

    if (!mounted || version != _pipelineVersion) {
      for (final ui.Image img in decoded) {
        img.dispose();
      }
      return;
    }

    final List<ui.Image?> oldImages = [
      _rawDepthImage,
      _refinedDepthImage,
      _gtDepthImage,
      _arRawImage,
      _arRefinedImage,
      if (decoded.length == 6) _rgbGuidanceImage,
    ];

    setState(() {
      _latestRefinedDepth = res.refinedDepth;
      _rawPsnr = res.rawPsnr;
      _refinedPsnr = res.refinedPsnr;
      _rawRmse = res.rawRmse;
      _refinedRmse = res.refinedRmse;
      _processingTimeMs = res.processingTimeMs;

      _rawDepthImage = decoded[0];
      _refinedDepthImage = decoded[1];
      _gtDepthImage = decoded[2];
      _arRawImage = decoded[3];
      _arRefinedImage = decoded[4];
      if (decoded.length == 6) {
        _rgbGuidanceImage = decoded[5];
      }
      _isRefining = false;
    });

    safeDisposeImages(oldImages);
  }

  Future<void> _runArRecomposite() async {
    final Float64List? refined = _latestRefinedDepth;
    if (refined == null) return;

    if (_isArUpdating) {
      _arPending = true;
      return;
    }

    _isArUpdating = true;
    final int version = ++_arVersion;
    final int pipelineAtStart = _pipelineVersion;
    final SyntheticScene scene = _scene;

    try {
      final ArCompositeResult res = await compute(
        runArOcclusionComposite,
        ArCompositeRequest(
          width: scene.width,
          height: scene.height,
          rgbGuidance: scene.rgbGuidance,
          rawNoisyDepth: scene.rawNoisyDepth,
          refinedDepth: refined,
          virtualDepth: _virtualDepth,
          sphereCenterX: scene.defaultSphereCenterX,
          sphereCenterY: scene.defaultSphereCenterY,
        ),
      );

      if (!mounted ||
          version != _arVersion ||
          pipelineAtStart != _pipelineVersion) {
        return;
      }

      final List<ui.Image> imgs = await Future.wait([
        decodeRgbaImage(res.arRawOcclusionRgba, scene.width, scene.height),
        decodeRgbaImage(res.arRefinedOcclusionRgba, scene.width, scene.height),
      ]);

      if (!mounted ||
          version != _arVersion ||
          pipelineAtStart != _pipelineVersion) {
        for (final ui.Image img in imgs) {
          img.dispose();
        }
        return;
      }

      final List<ui.Image?> old = [_arRawImage, _arRefinedImage];
      setState(() {
        _arRawImage = imgs[0];
        _arRefinedImage = imgs[1];
      });
      safeDisposeImages(old);
    } finally {
      _isArUpdating = false;
      if (_arPending && mounted) {
        _arPending = false;
        _runArRecomposite();
      }
    }
  }

  Future<void> _runColormapSwitch() async {
    final Float64List? refined = _latestRefinedDepth;
    if (refined == null) return;

    final int version = ++_colorizeVersion;
    final int pipelineAtStart = _pipelineVersion;
    final SyntheticScene scene = _scene;

    final ColorizeResult res = await compute(
      runDepthColorize,
      ColorizeRequest(
        width: scene.width,
        height: scene.height,
        rawNoisyDepth: scene.rawNoisyDepth,
        refinedDepth: refined,
        groundTruthDepth: scene.groundTruthDepth,
        colormap: _colormap,
      ),
    );

    if (!mounted ||
        version != _colorizeVersion ||
        pipelineAtStart != _pipelineVersion) {
      return;
    }

    final List<ui.Image> imgs = await Future.wait([
      decodeRgbaImage(res.rawDepthRgba, scene.width, scene.height),
      decodeRgbaImage(res.refinedDepthRgba, scene.width, scene.height),
      decodeRgbaImage(res.groundTruthDepthRgba, scene.width, scene.height),
    ]);

    if (!mounted ||
        version != _colorizeVersion ||
        pipelineAtStart != _pipelineVersion) {
      for (final ui.Image img in imgs) {
        img.dispose();
      }
      return;
    }

    final List<ui.Image?> old = [_rawDepthImage, _refinedDepthImage, _gtDepthImage];
    setState(() {
      _rawDepthImage = imgs[0];
      _refinedDepthImage = imgs[1];
      _gtDepthImage = imgs[2];
    });
    safeDisposeImages(old);
  }

  void _onSceneSelected(SceneId id) {
    if (id == _selectedSceneId) return;
    final ui.Image? oldGuidance = _rgbGuidanceImage;
    setState(() {
      _selectedSceneId = id;
      _virtualDepth = _scenes[id]!.defaultVirtualDepth;
      _rgbGuidanceImage = null;
      _latestRefinedDepth = null;
    });
    safeDisposeImages([oldGuidance]);
    _decodeGuidanceForCurrentScene();
    _scheduleFullRefinement(immediate: true);
  }

  void _onResetDefaults() {
    setState(() {
      _params = FilterParams.defaults;
      _virtualDepth = _scene.defaultVirtualDepth;
      _splitPosition = 0.5;
    });
    _scheduleFullRefinement(immediate: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 52,
        titleSpacing: 14,
        title: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
                ),
              ),
              child: Icon(
                Icons.layers_rounded,
                size: 17,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'XR Depth Refinement Lab',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.1,
                    ),
                  ),
                  Text(
                    'O(1) Guided Filter · ASW Stereo 2025 · 240×180',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool isWide = constraints.maxWidth >= 860;
            final Widget topSelectors = _buildTopSelectors();
            final Widget stage = _buildStageArea();
            final Widget metrics = MetricsDashboard(
              rawPsnr: _rawPsnr,
              refinedPsnr: _refinedPsnr,
              rawRmse: _rawRmse,
              refinedRmse: _refinedRmse,
              processingTimeMs: _processingTimeMs,
            );
            final Widget controls = ParameterControlsPanel(
              viewMode: _viewMode,
              sceneDepthHint: _scene.depthHint,
              virtualDepth: _virtualDepth,
              params: _params,
              onVirtualDepthChanged: (double v) {
                setState(() => _virtualDepth = v);
                _runArRecomposite();
              },
              onRadiusChanged: (int r) {
                if (r == _params.radius) return;
                setState(() => _params = _params.copyWith(radius: r));
                _scheduleFullRefinement();
              },
              onEpsilonChanged: (double eps) {
                setState(() => _params = _params.copyWith(epsilon: eps));
                _scheduleFullRefinement();
              },
              onIterationsChanged: (int n) {
                if (n == _params.iterations) return;
                setState(() => _params = _params.copyWith(iterations: n));
                _scheduleFullRefinement();
              },
              onMedianFilterChanged: (bool enabled) {
                setState(
                  () => _params = _params.copyWith(useMedianFilter: enabled),
                );
                _scheduleFullRefinement(immediate: true);
              },
              onResetDefaults: _onResetDefaults,
            );

            if (isWide) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                child: Column(
                  children: [
                    topSelectors,
                    const SizedBox(height: 10),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 7,
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  stage,
                                  const SizedBox(height: 10),
                                  metrics,
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            flex: 5,
                            child: SingleChildScrollView(child: controls),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  topSelectors,
                  const SizedBox(height: 10),
                  stage,
                  const SizedBox(height: 10),
                  metrics,
                  const SizedBox(height: 10),
                  controls,
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopSelectors() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: SceneId.values.map((SceneId id) {
            final bool selected = id == _selectedSceneId;
            return ChoiceChip(
              selected: selected,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              avatar: Icon(
                id == SceneId.xrDesk
                    ? Icons.view_in_ar_rounded
                    : Icons.category_rounded,
                size: 15,
                color: selected
                    ? Theme.of(context).colorScheme.primary
                    : const Color(0xFF94A3B8),
              ),
              label: Text(id.label),
              onSelected: (_) => _onSceneSelected(id),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        SegmentedButton<ViewMode>(
          showSelectedIcon: false,
          style: ButtonStyle(
            visualDensity: VisualDensity.compact,
            textStyle: WidgetStateProperty.all(
              const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          segments: ViewMode.values
              .map(
                (ViewMode mode) => ButtonSegment<ViewMode>(
                  value: mode,
                  label: Text(
                    mode.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          selected: {_viewMode},
          onSelectionChanged: (Set<ViewMode> next) {
            if (next.isNotEmpty) {
              setState(() => _viewMode = next.first);
            }
          },
        ),
      ],
    );
  }

  Widget _buildStageArea() {
    switch (_viewMode) {
      case ViewMode.arOcclusion:
        return SplitComparisonViewer(
          leftImage: _arRawImage,
          rightImage: _arRefinedImage,
          leftLabel: 'Raw Depth Occlusion',
          rightLabel: 'Refined Depth Occlusion',
          splitPosition: _splitPosition,
          onSplitChanged: (double v) => setState(() => _splitPosition = v),
          isProcessing: _isRefining,
          bottomCaption: 'Sphere z = ${_virtualDepth.toStringAsFixed(2)}',
        );

      case ViewMode.depthMap:
        return SplitComparisonViewer(
          leftImage: _rawDepthImage,
          rightImage: _refinedDepthImage,
          leftLabel: 'Raw Noisy Depth',
          rightLabel: 'Refined Depth',
          splitPosition: _splitPosition,
          onSplitChanged: (double v) => setState(() => _splitPosition = v),
          isProcessing: _isRefining,
          bottomCaption: 'Drag divider to compare',
          cornerOverlay: _buildDepthMapOverlay(),
        );

      case ViewMode.guidanceRgb:
        return _buildGuidanceAndGtStage();
    }
  }

  Widget _buildDepthMapOverlay() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Colormap toggle chip
        Material(
          color: const Color(0xCC0B1120),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(7),
            side: const BorderSide(color: Color(0xFF334155)),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(7),
            onTap: () {
              setState(() {
                _colormap = _colormap == DepthColormap.turbo
                    ? DepthColormap.grayscale
                    : DepthColormap.turbo;
              });
              _runColormapSwitch();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.palette_outlined,
                    size: 13,
                    color: Color(0xFF22D3EE),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _colormap.label,
                    style: const TextStyle(
                      color: Color(0xFFE2E8F0),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        // Small RGB Guidance thumbnail PiP
        Container(
          width: 84,
          decoration: BoxDecoration(
            color: const Color(0xE60B1120),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.7),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 8,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(6.5),
                ),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: _rgbGuidanceImage != null
                      ? RawImage(
                          image: _rgbGuidanceImage,
                          fit: BoxFit.fill,
                          filterQuality: FilterQuality.low,
                        )
                      : const SizedBox.shrink(),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  'RGB Guidance',
                  style: TextStyle(
                    color: Color(0xFFCBD5E1),
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGuidanceAndGtStage() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0F18),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF1E293B), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _LabeledImageTile(
                  image: _rgbGuidanceImage,
                  title: 'RGB Guidance (I)',
                  accentColor: const Color(0xFF38BDF8),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _LabeledImageTile(
                  image: _gtDepthImage,
                  title: 'Ground Truth Depth',
                  accentColor: const Color(0xFF34D399),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text(
                'Far (0.0)',
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  height: 7,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: LinearGradient(
                      colors: _colormap == DepthColormap.turbo
                          ? const [
                              Color(0xFF30123B),
                              Color(0xFF3E9BFE),
                              Color(0xFF46F884),
                              Color(0xFFFABA39),
                              Color(0xFF7A0403),
                            ]
                          : const [
                              Color(0xFF000000),
                              Color(0xFF808080),
                              Color(0xFFFFFFFF),
                            ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Near (1.0)',
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LabeledImageTile extends StatelessWidget {
  const _LabeledImageTile({
    required this.image,
    required this.title,
    required this.accentColor,
  });

  final ui.Image? image;
  final String title;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accentColor.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(9)),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: image != null
                  ? RawImage(
                      image: image,
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.low,
                    )
                  : const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: accentColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFE2E8F0),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
