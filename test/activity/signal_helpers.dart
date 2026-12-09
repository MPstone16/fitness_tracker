import 'dart:math' as math;

/// Genera magnitudes sintéticas a 50 Hz (una muestra cada 20 ms).
const sampleStep = Duration(milliseconds: 20);

/// Señal periódica alrededor de la gravedad: [amplitude] controla la σ
/// (σ de una senoide = amplitud / √2) y [hz] la cadencia de pasos.
List<double> periodic({
  required Duration duration,
  required double amplitude,
  double hz = 2,
}) {
  final n = duration.inMilliseconds ~/ sampleStep.inMilliseconds;
  return List.generate(
    n,
    (i) => 9.81 + amplitude * math.sin(2 * math.pi * hz * i * 0.02),
  );
}

List<double> constant(Duration duration, double value) {
  final n = duration.inMilliseconds ~/ sampleStep.inMilliseconds;
  return List.filled(n, value);
}
