import 'dart:math' as math;

/// Media y desviación estándar de una serie de valores.
class SignalStats {
  final double mean;
  final double stdDev;

  const SignalStats(this.mean, this.stdDev);

  static SignalStats of(Iterable<double> values) {
    var count = 0;
    var sum = 0.0;
    for (final v in values) {
      sum += v;
      count++;
    }
    if (count == 0) return const SignalStats(0, 0);
    final mean = sum / count;

    var squares = 0.0;
    for (final v in values) {
      squares += (v - mean) * (v - mean);
    }
    return SignalStats(mean, math.sqrt(squares / count));
  }
}
