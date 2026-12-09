import 'dart:math' as math;

/// Normalizes mouse-wheel and trackpad zoom input for Flutter Web PDF viewing
/// so each deliberate zoom step changes the scale by a controlled 10%
/// (`1.10x` zoom in, `0.90x` zoom out) within `[minScale, maxScale]`.
class WebPdfZoomController {
  /// Multiplicative factor applied for each zoom-in step (+10%).
  static const double zoomInFactor = 1.10;

  /// Multiplicative factor applied for each zoom-out step (-10%).
  static const double zoomOutFactor = 0.90;

  /// Minimum accumulated scroll delta (in logical pixels) required to trigger
  /// one zoom step. Filters out tiny trackpad micro-movements.
  static const double defaultScrollThreshold = 40.0;

  /// Minimum accumulated log-scale delta required to trigger one zoom step from
  /// [PointerScaleEvent] trackpad pinch events.
  static const double defaultScaleThreshold = 0.06;

  /// Minimum time between consecutive zoom steps so continuous trackpad
  /// gestures or high-frequency wheel bursts do not cause uncontrolled jumps.
  static const Duration defaultStepCooldown = Duration(milliseconds: 80);

  /// Inactivity window after which any sub-threshold accumulated delta resets.
  static const Duration defaultGestureResetTimeout = Duration(milliseconds: 250);

  final double minScale;
  final double maxScale;
  final double scrollThreshold;
  final double scaleThreshold;
  final Duration stepCooldown;
  final Duration gestureResetTimeout;
  final DateTime Function() _clock;

  double _accumulatedScrollDelta = 0.0;
  double _accumulatedScaleDelta = 0.0;
  DateTime? _lastEventTime;
  DateTime? _lastStepTime;

  WebPdfZoomController({
    this.minScale = 0.1,
    this.maxScale = 6.0,
    this.scrollThreshold = defaultScrollThreshold,
    this.scaleThreshold = defaultScaleThreshold,
    this.stepCooldown = defaultStepCooldown,
    this.gestureResetTimeout = defaultGestureResetTimeout,
    DateTime Function()? clock,
  })  : assert(minScale > 0 && maxScale >= minScale),
        assert(scrollThreshold > 0),
        assert(scaleThreshold > 0),
        _clock = clock ?? DateTime.now;

  /// Processes a scroll-wheel or trackpad delta and returns the next clamped
  /// zoom level when a full step is recognized, or `null` otherwise.
  double? handleScrollDelta({
    required double currentZoom,
    required double deltaX,
    required double deltaY,
  }) {
    final double delta = deltaY.abs() >= deltaX.abs() ? deltaY : deltaX;
    if (!delta.isFinite || delta == 0.0) return null;

    final now = _clock();
    _resetIfStale(now);

    if (_isInCooldown(now)) {
      return null;
    }

    if ((_accumulatedScrollDelta > 0 && delta < 0) ||
        (_accumulatedScrollDelta < 0 && delta > 0)) {
      _accumulatedScrollDelta = 0.0;
    }

    _accumulatedScrollDelta += delta;
    if (_accumulatedScrollDelta.abs() < scrollThreshold) {
      return null;
    }

    // Negative scroll delta (scrolling up) zooms in; positive zooms out.
    final bool zoomIn = _accumulatedScrollDelta < 0;
    _accumulatedScrollDelta = 0.0;
    _lastStepTime = now;

    return applyZoomStep(currentZoom: currentZoom, zoomIn: zoomIn);
  }

  /// Processes a [PointerScaleEvent] scale factor and returns the next clamped
  /// zoom level when a full step is recognized, or `null` otherwise.
  double? handleScaleFactor({
    required double currentZoom,
    required double scale,
  }) {
    if (!scale.isFinite || scale <= 0.0 || (scale - 1.0).abs() < 1e-6) {
      return null;
    }

    final now = _clock();
    _resetIfStale(now);

    if (_isInCooldown(now)) {
      return null;
    }

    final double logDelta = math.log(scale);
    if ((_accumulatedScaleDelta > 0 && logDelta < 0) ||
        (_accumulatedScaleDelta < 0 && logDelta > 0)) {
      _accumulatedScaleDelta = 0.0;
    }

    _accumulatedScaleDelta += logDelta;
    if (_accumulatedScaleDelta.abs() < scaleThreshold) {
      return null;
    }

    final bool zoomIn = _accumulatedScaleDelta > 0;
    _accumulatedScaleDelta = 0.0;
    _lastStepTime = now;

    return applyZoomStep(currentZoom: currentZoom, zoomIn: zoomIn);
  }

  /// Computes a single 10% multiplicative zoom step clamped to `[minScale, maxScale]`.
  /// Returns `null` if the zoom level is already at the boundary.
  double? applyZoomStep({
    required double currentZoom,
    required bool zoomIn,
  }) {
    final double safeCurrent = (!currentZoom.isFinite || currentZoom <= 0.0)
        ? 1.0
        : currentZoom.clamp(minScale, maxScale).toDouble();

    final double factor = zoomIn ? zoomInFactor : zoomOutFactor;
    final double nextZoom = (safeCurrent * factor).clamp(minScale, maxScale).toDouble();

    if (!nextZoom.isFinite || nextZoom <= 0.0 || (nextZoom - safeCurrent).abs() < 1e-6) {
      return null;
    }

    return nextZoom;
  }

  /// Clears any accumulated partial gesture state.
  void reset() {
    _accumulatedScrollDelta = 0.0;
    _accumulatedScaleDelta = 0.0;
    _lastEventTime = null;
    _lastStepTime = null;
  }

  void _resetIfStale(DateTime now) {
    if (_lastEventTime != null && now.difference(_lastEventTime!) > gestureResetTimeout) {
      _accumulatedScrollDelta = 0.0;
      _accumulatedScaleDelta = 0.0;
    }
    _lastEventTime = now;
  }

  bool _isInCooldown(DateTime now) {
    return _lastStepTime != null && now.difference(_lastStepTime!) < stepCooldown;
  }
}
