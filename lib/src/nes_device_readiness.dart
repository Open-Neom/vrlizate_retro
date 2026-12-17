import 'dart:collection';

enum NesReadinessStatus { measuring, suitable, constrained }

/// Measurements describe this live NES session, never the device model or RAM.
/// Native execution and Flutter presentation have separate moving windows.
class NesDeviceReadiness {
  final int windowSize;
  final int warmupFrames;
  final Queue<double> _nativeMs = Queue<double>();
  final Queue<double> _presentationMs = Queue<double>();
  final Queue<double> _cadenceMs = Queue<double>();
  double targetFps = 60.0988;

  NesDeviceReadiness({this.windowSize = 600, this.warmupFrames = 300}) {
    if (windowSize < 1 || warmupFrames < 1 || warmupFrames > windowSize) {
      throw ArgumentError('Invalid NES measurement window.');
    }
  }

  void reset() {
    _nativeMs.clear();
    _presentationMs.clear();
    _cadenceMs.clear();
  }

  void recordNativeFrame({
    required Duration execution,
    required Duration interval,
  }) {
    _add(_nativeMs, execution.inMicroseconds / 1000);
    if (interval > Duration.zero) {
      _add(_cadenceMs, interval.inMicroseconds / 1000);
    }
  }

  void acceptRenderFrame(Duration totalSpan) =>
      _add(_presentationMs, totalSpan.inMicroseconds / 1000);

  void _add(Queue<double> samples, double value) {
    if (!value.isFinite || value < 0) return;
    samples.add(value);
    if (samples.length > windowSize) samples.removeFirst();
  }

  double _p95(Queue<double> values) {
    if (values.isEmpty) return 0;
    final ordered = values.toList()..sort();
    return ordered[((ordered.length - 1) * 0.95).ceil()];
  }

  double get frameBudgetMs => 1000 / targetFps;
  double get nativeP95Ms => _p95(_nativeMs);
  double get presentationP95Ms => _p95(_presentationMs);
  int get nativeSamples => _nativeMs.length;
  int get presentationSamples => _presentationMs.length;
  double get emulationFps => _cadenceMs.isEmpty
      ? 0
      : 1000 * _cadenceMs.length / _cadenceMs.fold<double>(0, (a, b) => a + b);
  double get nativeHeadroom =>
      (1 - nativeP95Ms / frameBudgetMs).clamp(0.0, 1.0);
  bool get warmedUp =>
      nativeSamples >= warmupFrames &&
      presentationSamples >= warmupFrames &&
      _cadenceMs.length >= warmupFrames;

  NesReadinessStatus get status {
    if (!warmedUp) return NesReadinessStatus.measuring;
    // Keep at least half the emulation budget free for scheduling/compositing.
    if (nativeP95Ms > frameBudgetMs * 0.5 ||
        presentationP95Ms > frameBudgetMs * 1.15 ||
        emulationFps < targetFps * 0.95) {
      return NesReadinessStatus.constrained;
    }
    return NesReadinessStatus.suitable;
  }

  /// Begin conservatively; reduce room decoration/capture frequency under load.
  /// Never change emulation speed or the game's original refresh rate.
  bool get lightweightPresentation => status != NesReadinessStatus.suitable;
  bool get recommendPause => warmedUp && emulationFps < targetFps * 0.8;
  String get statusText => switch (status) {
    NesReadinessStatus.measuring => 'Midiendo fluidez de esta sesión…',
    NesReadinessStatus.suitable => 'Esta sesión mantiene margen de rendimiento',
    NesReadinessStatus.constrained => 'Margen limitado · presentación ligera',
  };
  String get metrics => nativeSamples == 0
      ? 'Esperando mediciones reales'
      : 'NES ${emulationFps.toStringAsFixed(1)} fps · motor p95 ${nativeP95Ms.toStringAsFixed(1)} ms · '
            'vista p95 ${presentationP95Ms.toStringAsFixed(1)} ms';
}
