import 'dart:collection';

import '../entities/detection_config.dart';
import '../entities/motion_activity.dart';
import 'signal_stats.dart';

/// Resultado de una clasificación.
class ActivityReading {
  final MotionActivity activity;
  final double mean;
  final double stdDev;

  const ActivityReading(this.activity, this.mean, this.stdDev);
}

/// Clasifica la actividad a partir de la magnitud del acelerómetro.
///
/// Guarda una ventana deslizante de [DetectionConfig.classificationWindow] y
/// mide cuánto varía la magnitud (desviación estándar):
/// - quieto: la magnitud apenas se mueve de 9,8 m/s²  → σ baja
/// - caminando: cada paso produce una oscilación moderada → σ media
/// - corriendo: impactos y fase de vuelo más fuertes      → σ alta
///
/// La desviación estándar no depende de la orientación del teléfono ni de la
/// gravedad (que solo desplaza la media), por eso es una medida robusta.
class ActivityClassifier {
  ActivityClassifier(this.config);

  DetectionConfig config;

  final Queue<_Point> _window = Queue<_Point>();

  void add(DateTime timestamp, double magnitude) {
    _window.addLast(_Point(timestamp, magnitude));
    final cutoff = timestamp.subtract(config.classificationWindow);
    while (_window.isNotEmpty && _window.first.time.isBefore(cutoff)) {
      _window.removeFirst();
    }
  }

  /// Clasifica la ventana actual, o null si aún no hay muestras suficientes.
  ActivityReading? classify() {
    if (_window.length < config.minSamplesPerWindow) return null;

    final stats = SignalStats.of(_window.map((p) => p.magnitude));
    final MotionActivity activity;
    if (stats.stdDev < config.stillMaxStdDev) {
      activity = MotionActivity.still;
    } else if (stats.stdDev < config.walkingMaxStdDev) {
      activity = MotionActivity.walking;
    } else {
      activity = MotionActivity.running;
    }
    return ActivityReading(activity, stats.mean, stats.stdDev);
  }

  void reset() => _window.clear();
}

class _Point {
  final DateTime time;
  final double magnitude;

  const _Point(this.time, this.magnitude);
}
