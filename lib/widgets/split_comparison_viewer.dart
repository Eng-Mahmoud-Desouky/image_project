import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Interactive Before/After split-screen canvas comparing [leftImage] vs
/// [rightImage] with a draggable neon divider line.
class SplitComparisonViewer extends StatelessWidget {
  const SplitComparisonViewer({
    super.key,
    required this.leftImage,
    required this.rightImage,
    required this.leftLabel,
    required this.rightLabel,
    required this.splitPosition,
    required this.onSplitChanged,
    this.isProcessing = false,
    this.cornerOverlay,
    this.bottomCaption,
  });

  final ui.Image? leftImage;
  final ui.Image? rightImage;
  final String leftLabel;
  final String rightLabel;
  final double splitPosition;
  final ValueChanged<double> onSplitChanged;
  final bool isProcessing;
  final Widget? cornerOverlay;
  final String? bottomCaption;

  void _updateFromLocalX(double localX, double width) {
    if (width <= 0) return;
    final double clamped = (localX / width).clamp(0.04, 0.96);
    onSplitChanged(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0A0F18),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF1E293B),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double w = constraints.maxWidth;
              final double dividerX = w * splitPosition;

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (DragUpdateDetails d) =>
                    _updateFromLocalX(d.localPosition.dx, w),
                onTapDown: (TapDownDetails d) =>
                    _updateFromLocalX(d.localPosition.dx, w),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Right layer (Refined / After)
                    if (rightImage != null)
                      RawImage(
                        image: rightImage,
                        fit: BoxFit.fill,
                        filterQuality: FilterQuality.low,
                      )
                    else
                      const Center(
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),

                    // Left layer clipped at splitPosition (Raw / Before)
                    if (leftImage != null)
                      ClipRect(
                        clipper: _LeftFractionClipper(splitPosition),
                        child: RawImage(
                          image: leftImage,
                          fit: BoxFit.fill,
                          filterQuality: FilterQuality.low,
                        ),
                      ),

                    // Neon cyan vertical split line
                    Positioned(
                      left: dividerX - 1.25,
                      top: 0,
                      bottom: 0,
                      width: 2.5,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          boxShadow: [
                            BoxShadow(
                              color: scheme.primary.withValues(alpha: 0.7),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Circular drag handle
                    Positioned(
                      left: dividerX - 16,
                      top: constraints.maxHeight * 0.5 - 16,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xE60F172A),
                          border: Border.all(
                            color: scheme.primary,
                            width: 1.8,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: scheme.primary.withValues(alpha: 0.45),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.code,
                          size: 16,
                          color: scheme.primary,
                        ),
                      ),
                    ),

                    // Top-left badge (Before / Raw)
                    Positioned(
                      left: 10,
                      top: 10,
                      child: _GlassBadge(
                        text: leftLabel,
                        accentColor: const Color(0xFFF59E0B),
                      ),
                    ),

                    // Top-right badge (After / Refined)
                    Positioned(
                      right: 10,
                      top: 10,
                      child: _GlassBadge(
                        text: rightLabel,
                        accentColor: const Color(0xFF34D399),
                      ),
                    ),

                    // Optional PiP thumbnail or colormap toggle in bottom-right
                    if (cornerOverlay != null)
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: cornerOverlay!,
                      ),

                    // Optional caption pill in bottom-left
                    if (bottomCaption != null)
                      Positioned(
                        left: 10,
                        bottom: 10,
                        child: _GlassBadge(
                          text: bottomCaption!,
                          accentColor: scheme.primary,
                        ),
                      ),

                    // Subtle compute indicator
                    if (isProcessing)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          color: scheme.primary,
                          backgroundColor: Colors.transparent,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _LeftFractionClipper extends CustomClipper<Rect> {
  const _LeftFractionClipper(this.fraction);

  final double fraction;

  @override
  Rect getClip(Size size) {
    return Rect.fromLTRB(0, 0, size.width * fraction, size.height);
  }

  @override
  bool shouldReclip(_LeftFractionClipper oldClipper) {
    return oldClipper.fraction != fraction;
  }
}

class _GlassBadge extends StatelessWidget {
  const _GlassBadge({
    required this.text,
    required this.accentColor,
  });

  final String text;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xCC0B1120),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.65),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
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
          Text(
            text,
            style: const TextStyle(
              color: Color(0xFFF1F5F9),
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}
