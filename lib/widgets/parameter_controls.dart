import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/scene_models.dart';

/// Interactive parameter panel exposing the paper's Guided Filter controls,
/// 3x3 median outlier switch, and virtual AR sphere depth slider.
class ParameterControlsPanel extends StatelessWidget {
  const ParameterControlsPanel({
    super.key,
    required this.viewMode,
    required this.sceneDepthHint,
    required this.virtualDepth,
    required this.params,
    required this.onVirtualDepthChanged,
    required this.onRadiusChanged,
    required this.onEpsilonChanged,
    required this.onIterationsChanged,
    required this.onMedianFilterChanged,
    required this.onResetDefaults,
  });

  final ViewMode viewMode;
  final String sceneDepthHint;
  final double virtualDepth;
  final FilterParams params;
  final ValueChanged<double> onVirtualDepthChanged;
  final ValueChanged<int> onRadiusChanged;
  final ValueChanged<double> onEpsilonChanged;
  final ValueChanged<int> onIterationsChanged;
  final ValueChanged<bool> onMedianFilterChanged;
  final VoidCallback onResetDefaults;

  static final double _logMinEps = math.log(0.0001) / math.ln10; // -4.0
  static final double _logMaxEps = math.log(0.5) / math.ln10; // -0.30103

  String _formatEpsilon(double eps) {
    if (eps >= 0.01) return eps.toStringAsFixed(3);
    if (eps >= 0.001) return eps.toStringAsFixed(4);
    return eps.toStringAsExponential(1);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final double logEps = (math.log(params.epsilon) / math.ln10)
        .clamp(_logMinEps, _logMaxEps);
    final int windowSide = 2 * params.radius + 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, size: 17, color: scheme.primary),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  'Guided Filter & XR Parameters',
                  style: TextStyle(
                    color: Color(0xFFE2E8F0),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: onResetDefaults,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.restart_alt_rounded, size: 16),
                label: const Text(
                  'Reset Defaults',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const Divider(height: 16, color: Color(0xFF1E293B)),

          // Slider 1: Virtual Object Depth (visible in AR Occlusion mode)
          if (viewMode == ViewMode.arOcclusion) ...[
            _SliderControl(
              label: 'Virtual Object Depth',
              subtitle: '0.0 = far · 1.0 = near ($sceneDepthHint)',
              valueBadge: virtualDepth.toStringAsFixed(2),
              accentColor: const Color(0xFF22D3EE),
              child: Slider(
                value: virtualDepth.clamp(0.0, 1.0),
                min: 0.0,
                max: 1.0,
                onChanged: onVirtualDepthChanged,
              ),
            ),
            const SizedBox(height: 6),
          ],

          // Slider 2: Window Radius (r)
          _SliderControl(
            label: 'Window Radius (r)',
            subtitle: 'O(1) Integral-Image box kernel — runtime stays constant',
            valueBadge: 'r = ${params.radius}  ($windowSide×$windowSide)',
            accentColor: const Color(0xFF38BDF8),
            child: Slider(
              value: params.radius.toDouble(),
              min: 1,
              max: 16,
              divisions: 15,
              onChanged: (double v) => onRadiusChanged(v.round()),
            ),
          ),
          const SizedBox(height: 6),

          // Slider 3: Regularization (ε) on logarithmic scale
          _SliderControl(
            label: 'Regularization (ε)',
            subtitle: 'Edge sensitivity (0.0001 sharp edges → 0.500 smooth)',
            valueBadge: 'ε = ${_formatEpsilon(params.epsilon)}',
            accentColor: const Color(0xFFA78BFA),
            child: Slider(
              value: logEps,
              min: _logMinEps,
              max: _logMaxEps,
              onChanged: (double logVal) {
                final double eps = math.pow(10.0, logVal).toDouble();
                onEpsilonChanged(eps.clamp(0.0001, 0.5));
              },
            ),
          ),
          const SizedBox(height: 6),

          // Slider 4: Iterative Refinement (N)
          _SliderControl(
            label: 'Iterations (N)',
            subtitle: 'Feeds filtered q back as p for sharper depth alignment',
            valueBadge: 'N = ${params.iterations}',
            accentColor: const Color(0xFF34D399),
            child: Slider(
              value: params.iterations.toDouble(),
              min: 1,
              max: 4,
              divisions: 3,
              onChanged: (double v) => onIterationsChanged(v.round()),
            ),
          ),
          const SizedBox(height: 4),

          // Switch: 3x3 Median Filter
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF0B1120),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '3×3 Median Filter (Outlier Removal)',
                        style: TextStyle(
                          color: Color(0xFFE2E8F0),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        params.useMedianFilter
                            ? 'Active — strips salt-and-pepper disparity spikes'
                            : 'Bypassed — raw outlier spikes bleed into box averages',
                        style: const TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: params.useMedianFilter,
                  onChanged: onMedianFilterChanged,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SliderControl extends StatelessWidget {
  const _SliderControl({
    required this.label,
    required this.subtitle,
    required this.valueBadge,
    required this.accentColor,
    required this.child,
  });

  final String label;
  final String subtitle;
  final String valueBadge;
  final Color accentColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFE2E8F0),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: accentColor.withValues(alpha: 0.4),
                ),
              ),
              child: Text(
                valueBadge,
                style: TextStyle(
                  color: accentColor,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 1),
        Text(
          subtitle,
          style: const TextStyle(
            color: Color(0xFF94A3B8),
            fontSize: 10.5,
          ),
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3.5,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            activeTrackColor: accentColor,
            thumbColor: accentColor,
            inactiveTrackColor: const Color(0xFF1E293B),
          ),
          child: child,
        ),
      ],
    );
  }
}
