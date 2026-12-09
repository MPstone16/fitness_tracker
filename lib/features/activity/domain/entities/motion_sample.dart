import 'dart:math' as math;

/// Una lectura del acelerómetro (m/s², gravedad incluida).
class MotionSample {
  final double x;
  final double y;
  final double z;
  final DateTime timestamp;

  const MotionSample(this.x, this.y, this.z, this.timestamp);

  /// Magnitud resultante de los tres ejes: √(x² + y² + z²).
  ///
  /// No depende de cómo esté orientado el teléfono (bolsillo, mano, bolso):
  /// en reposo vale ≈ 9,8 m/s² (la gravedad), en caída libre tiende a 0 y en
  /// un impacto sube bruscamente.
  double get magnitude => math.sqrt(x * x + y * y + z * z);
}
