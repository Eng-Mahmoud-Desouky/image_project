import 'package:flutter/material.dart';

/// Compact live metrics row showing Raw vs Refined PSNR (dB), RMSE,
/// and O(1) Guided Filter execution time in milliseconds.
class MetricsDashboard extends StatelessWidget {
  const MetricsDashboard({
    super.key,
    required this.rawPsnr,
    required this.refinedPsnr,
    required this.rawRmse,
    required this.refinedRmse,
    required this.processingTimeMs,
  });

  final double? rawPsnr;
  final double? refinedPsnr;
  final double? rawRmse;
  final double? refinedRmse;
  final double? processingTimeMs;

  @override
  Widget build(BuildContext context) {
    final bool ready = rawPsnr != null && refinedPsnr != null;
    final double psnrDelta = ready ? (refinedPsnr! - rawPsnr!) : 0.0;
    final String psnrMain = ready
        ? '${rawPsnr!.toStringAsFixed(1)} → ${refinedPsnr!.toStringAsFixed(1)} dB'
        : '-- → -- dB';
    final String rmseMain = ready
        ? '${rawRmse!.toStringAsFixed(3)} → ${refinedRmse!.toStringAsFixed(3)}'
        : '-- → --';
    final String timeMain = processingTimeMs != null
        ? '${processingTimeMs!.toStringAsFixed(2)} ms'
        : '-- ms';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: _MetricTile(
              label: 'PSNR',
              value: psnrMain,
              highlightColor: const Color(0xFF34D399),
              badgeText: ready
                  ? '${psnrDelta >= 0 ? '+' : ''}${psnrDelta.toStringAsFixed(1)} dB'
                  : null,
            ),
          ),
          const _VerticalDivider(),
          Expanded(
            flex: 4,
            child: _MetricTile(
              label: 'RMSE',
              value: rmseMain,
              highlightColor: const Color(0xFF38BDF8),
            ),
          ),
          const _VerticalDivider(),
          Expanded(
            flex: 4,
            child: _MetricTile(
              label: 'Runtime',
              value: timeMain,
              highlightColor: const Color(0xFF22D3EE),
              badgeText: 'O(1) SAT',
            ),
          ),
        ],
      ),
    );
  }
}

class _VerticalDivider extends StatelessWidget {
  const _VerticalDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 36,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: const Color(0xFF1E293B),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.highlightColor,
    this.badgeText,
  });

  final String label;
  final String value;
  final Color highlightColor;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                style: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (badgeText != null) ...[
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: highlightColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: highlightColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    badgeText!,
                    style: TextStyle(
                      color: highlightColor,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              color: highlightColor,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
