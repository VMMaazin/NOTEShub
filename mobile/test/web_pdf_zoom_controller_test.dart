import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/pdf_viewer/logic/web_pdf_zoom_controller.dart';

void main() {
  group('WebPdfZoomController', () {
    late DateTime now;
    late WebPdfZoomController controller;

    setUp(() {
      now = DateTime(2026, 12, 9, 10, 0, 0);
      controller = WebPdfZoomController(
        minScale: 0.1,
        maxScale: 6.0,
        clock: () => now,
      );
    });

    void advanceMs(int ms) {
      now = now.add(Duration(milliseconds: ms));
    }

    test('zooms in by 10% per recognized upward scroll step (100% -> 110% -> 121% -> 133.1%)', () {
      double zoom = 1.0;

      final step1 = controller.handleScrollDelta(currentZoom: zoom, deltaX: 0, deltaY: -120);
      expect(step1, isNotNull);
      expect(step1!, closeTo(1.10, 1e-6));
      zoom = step1;

      advanceMs(100);
      final step2 = controller.handleScrollDelta(currentZoom: zoom, deltaX: 0, deltaY: -120);
      expect(step2, isNotNull);
      expect(step2!, closeTo(1.21, 1e-6));
      zoom = step2;

      advanceMs(100);
      final step3 = controller.handleScrollDelta(currentZoom: zoom, deltaX: 0, deltaY: -120);
      expect(step3, isNotNull);
      expect(step3!, closeTo(1.331, 1e-6));
    });

    test('zooms out by 10% per recognized downward scroll step (100% -> 90% -> 81% -> 72.9%)', () {
      double zoom = 1.0;

      final step1 = controller.handleScrollDelta(currentZoom: zoom, deltaX: 0, deltaY: 120);
      expect(step1, isNotNull);
      expect(step1!, closeTo(0.90, 1e-6));
      zoom = step1;

      advanceMs(100);
      final step2 = controller.handleScrollDelta(currentZoom: zoom, deltaX: 0, deltaY: 120);
      expect(step2, isNotNull);
      expect(step2!, closeTo(0.81, 1e-6));
      zoom = step2;

      advanceMs(100);
      final step3 = controller.handleScrollDelta(currentZoom: zoom, deltaX: 0, deltaY: 120);
      expect(step3, isNotNull);
      expect(step3!, closeTo(0.729, 1e-6));
    });

    test('large single scroll delta only triggers one controlled 10% step', () {
      final next = controller.handleScrollDelta(currentZoom: 1.0, deltaX: 0, deltaY: -480);
      expect(next, isNotNull);
      expect(next!, closeTo(1.10, 1e-6));

      // Immediate follow-up event within cooldown is ignored rather than jumping.
      advanceMs(20);
      final burst = controller.handleScrollDelta(currentZoom: next, deltaX: 0, deltaY: -480);
      expect(burst, isNull);
    });

    test('accumulates small trackpad movements smoothly without premature or excessive steps', () {
      double zoom = 1.0;

      // Three small -12px events (-36 total) stay below 40px threshold.
      for (var i = 0; i < 3; i++) {
        advanceMs(16);
        final res = controller.handleScrollDelta(currentZoom: zoom, deltaX: 0, deltaY: -12);
        expect(res, isNull);
      }

      // Fourth -12px event (-48 total) crosses threshold and triggers exactly one 10% step.
      advanceMs(16);
      final triggered = controller.handleScrollDelta(currentZoom: zoom, deltaX: 0, deltaY: -12);
      expect(triggered, isNotNull);
      expect(triggered!, closeTo(1.10, 1e-6));
    });

    test('normalizes PointerScaleEvent trackpad pinch deltas to 10% steps with cooldown', () {
      double zoom = 1.0;

      // Small pinch deltas below scaleThreshold (0.06) accumulate.
      expect(controller.handleScaleFactor(currentZoom: zoom, scale: 1.02), isNull);
      advanceMs(16);
      expect(controller.handleScaleFactor(currentZoom: zoom, scale: 1.02), isNull);
      advanceMs(16);

      // Crossing threshold triggers one +10% step.
      final step1 = controller.handleScaleFactor(currentZoom: zoom, scale: 1.03);
      expect(step1, isNotNull);
      expect(step1!, closeTo(1.10, 1e-6));
      zoom = step1;

      // Rapid pinch event inside cooldown is suppressed.
      advanceMs(16);
      expect(controller.handleScaleFactor(currentZoom: zoom, scale: 1.15), isNull);

      // Pinching in after cooldown triggers one -10% step.
      advanceMs(100);
      final step2 = controller.handleScaleFactor(currentZoom: zoom, scale: 0.90);
      expect(step2, isNotNull);
      expect(step2!, closeTo(0.99, 1e-6));
    });

    test('resets accumulated delta on direction reversal and gesture timeout', () {
      // Partial upward delta (-30).
      expect(controller.handleScrollDelta(currentZoom: 1.0, deltaX: 0, deltaY: -30), isNull);

      // Reversing direction should clear -30 so +45 immediately triggers zoom out.
      advanceMs(20);
      final reversed = controller.handleScrollDelta(currentZoom: 1.0, deltaX: 0, deltaY: 45);
      expect(reversed, isNotNull);
      expect(reversed!, closeTo(0.90, 1e-6));

      // Partial delta after cooldown, then wait past gestureResetTimeout (250ms).
      advanceMs(100);
      expect(controller.handleScrollDelta(currentZoom: 1.0, deltaX: 0, deltaY: -30), isNull);
      advanceMs(300);
      // After timeout, -20 should not combine with stale -30.
      expect(controller.handleScrollDelta(currentZoom: 1.0, deltaX: 0, deltaY: -20), isNull);
    });

    test('enforces minScale and maxScale boundaries', () {
      // Near maxScale (6.0), zoom in clamps to 6.0.
      final clampedMax = controller.handleScrollDelta(currentZoom: 5.8, deltaX: 0, deltaY: -120);
      expect(clampedMax, equals(6.0));

      // Already at maxScale returns null.
      advanceMs(100);
      expect(controller.handleScrollDelta(currentZoom: 6.0, deltaX: 0, deltaY: -120), isNull);

      // Near minScale (0.1), zoom out clamps to 0.1.
      advanceMs(100);
      final clampedMin = controller.handleScrollDelta(currentZoom: 0.105, deltaX: 0, deltaY: 120);
      expect(clampedMin, equals(0.1));

      // Already at minScale returns null.
      advanceMs(100);
      expect(controller.handleScrollDelta(currentZoom: 0.1, deltaX: 0, deltaY: 120), isNull);
    });

    test('guards against invalid, zero, negative, NaN, and infinite zoom levels', () {
      expect(controller.applyZoomStep(currentZoom: 0.0, zoomIn: true), closeTo(1.10, 1e-6));
      expect(controller.applyZoomStep(currentZoom: -2.0, zoomIn: false), closeTo(0.90, 1e-6));
      expect(controller.applyZoomStep(currentZoom: double.nan, zoomIn: true), closeTo(1.10, 1e-6));
      expect(controller.applyZoomStep(currentZoom: double.infinity, zoomIn: false), closeTo(0.90, 1e-6));
      expect(controller.handleScrollDelta(currentZoom: 1.0, deltaX: 0, deltaY: double.nan), isNull);
      expect(controller.handleScaleFactor(currentZoom: 1.0, scale: -1.0), isNull);
    });
  });

  group('Toolbar button zoom steps (applyZoomStep)', () {
    late WebPdfZoomController controller;

    setUp(() {
      controller = WebPdfZoomController(minScale: 0.1, maxScale: 6.0);
    });

    test('zooms in by 10% per click without 2x stops (100% -> 110% -> 121% -> 133.1% -> 146.41%)', () {
      double zoom = 1.0;

      final expectedSteps = [1.10, 1.21, 1.331, 1.4641];
      final expectedPercents = [110, 121, 133, 146];

      for (var i = 0; i < expectedSteps.length; i++) {
        final next = controller.applyZoomStep(currentZoom: zoom, zoomIn: true);
        expect(next, isNotNull);
        expect(next!, closeTo(expectedSteps[i], 1e-6));
        expect((next * 100).round(), equals(expectedPercents[i]));
        // Never jumps by ~97% or ~200%
        expect(next - zoom, lessThan(zoom * 0.15));
        zoom = next;
      }
    });

    test('zooms out by 10% per click (100% -> 90% -> 81% -> 72.9%)', () {
      double zoom = 1.0;

      final expectedSteps = [0.90, 0.81, 0.729];
      final expectedPercents = [90, 81, 73];

      for (var i = 0; i < expectedSteps.length; i++) {
        final next = controller.applyZoomStep(currentZoom: zoom, zoomIn: false);
        expect(next, isNotNull);
        expect(next!, closeTo(expectedSteps[i], 1e-6));
        expect((next * 100).round(), equals(expectedPercents[i]));
        zoom = next;
      }
    });

    test('rapid successive clicks apply cumulative 10% steps without cooldown loss', () {
      double zoom = 1.0;
      for (var i = 0; i < 5; i++) {
        final next = controller.applyZoomStep(currentZoom: zoom, zoomIn: true);
        expect(next, isNotNull);
        zoom = next!;
      }
      expect(zoom, closeTo(1.61051, 1e-5));
      expect((zoom * 100).round(), equals(161));
    });

    test('respects minScale and maxScale boundaries for toolbar buttons', () {
      expect(controller.applyZoomStep(currentZoom: 5.9, zoomIn: true), equals(6.0));
      expect(controller.applyZoomStep(currentZoom: 6.0, zoomIn: true), isNull);

      expect(controller.applyZoomStep(currentZoom: 0.105, zoomIn: false), equals(0.1));
      expect(controller.applyZoomStep(currentZoom: 0.1, zoomIn: false), isNull);
    });
  });
}
