import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_project/main.dart';

void main() {
  testWidgets('DepthLabApp renders modes, scenes, metrics, and controls', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await tester.pumpWidget(const DepthLabApp());
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();

    // Title & scene chips
    expect(find.text('XR Depth Refinement Lab'), findsOneWidget);
    expect(find.text('Scene 1: XR Desk'), findsOneWidget);
    expect(find.text('Scene 2: Shapes'), findsOneWidget);

    // 3 View Mode tabs
    expect(find.text('AR Occlusion'), findsOneWidget);
    expect(find.text('Depth Map'), findsOneWidget);
    expect(find.text('Guidance RGB'), findsOneWidget);

    // Metrics & controls
    expect(find.text('PSNR'), findsOneWidget);
    expect(find.text('RMSE'), findsOneWidget);
    expect(find.text('Runtime'), findsOneWidget);
    expect(find.text('Virtual Object Depth'), findsOneWidget);
    expect(find.text('Window Radius (r)'), findsOneWidget);
    expect(find.text('Regularization (ε)'), findsOneWidget);
    expect(find.text('Iterations (N)'), findsOneWidget);
    expect(find.text('3×3 Median Filter (Outlier Removal)'), findsOneWidget);
    expect(find.text('Reset Defaults'), findsOneWidget);

    // Switch to Depth Map tab
    await tester.tap(find.text('Depth Map'));
    await tester.pump();
    expect(find.text('Raw Noisy Depth'), findsOneWidget);
    expect(find.text('Refined Depth'), findsOneWidget);
    expect(find.text('Virtual Object Depth'), findsNothing);

    // Switch to Guidance RGB tab
    await tester.tap(find.text('Guidance RGB'));
    await tester.pump();
    expect(find.text('RGB Guidance (I)'), findsOneWidget);
    expect(find.text('Ground Truth Depth'), findsOneWidget);

    // Switch to Scene 2
    await tester.runAsync(() async {
      await tester.tap(find.text('Scene 2: Shapes'));
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();
    expect(find.text('RGB Guidance (I)'), findsOneWidget);
  });
}
