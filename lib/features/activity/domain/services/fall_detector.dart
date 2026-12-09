import '../entities/detection_config.dart';
import 'signal_stats.dart';

enum _FallPhase { idle, armed, postImpact }

/// Detecta caídas con la magnitud del acelerómetro (gravedad incluida).
///
/// Una caída real sigue un patrón de tres fases, y se exigen las tres para
/// reducir falsos positivos de un pico aislado:
///
/// 1. **Caída libre**: la magnitud baja de [DetectionConfig.freeFallThreshold]
///    durante al menos [DetectionConfig.freeFallMinDuration] (el cuerpo y el
///    teléfono "pierden peso" mientras caen).
/// 2. **Impacto**: en menos de [DetectionConfig.impactWindow], la magnitud
///    supera [DetectionConfig.impactThreshold] al chocar con el suelo.
/// 3. **Confirmación**: tras ignorar el rebote, la señal se mantiene
///    relativamente estable ([DetectionConfig.postImpactMaxStdDev]). Si la
///    persona sigue corriendo o saltando, la variación es alta y se descarta.
///
/// Tras una caída se aplica un tiempo de espera ([DetectionConfig.fallCooldown])
/// para no lanzar varias alertas por el mismo evento.
class FallDetector {
  FallDetector(this.config);

  DetectionConfig config;

  _FallPhase _phase = _FallPhase.idle;
  DateTime? _freeFallStart;
  DateTime? _armedAt;
  DateTime? _impactAt;
  final List<double> _postImpact = [];
  DateTime? _lastFallAt;

  /// Procesa una muestra. Devuelve true en el instante en que se confirma
  /// una caída.
  bool add(DateTime t, double magnitude) {
    final lastFall = _lastFallAt;
    if (lastFall != null && t.difference(lastFall) < config.fallCooldown) {
      return false;
    }

    switch (_phase) {
      case _FallPhase.idle:
        if (magnitude < config.freeFallThreshold) {
          _freeFallStart ??= t;
          if (t.difference(_freeFallStart!) >= config.freeFallMinDuration) {
            _phase = _FallPhase.armed;
            _armedAt = t;
          }
        } else {
          _freeFallStart = null;
        }
        return false;

      case _FallPhase.armed:
        if (magnitude >= config.impactThreshold) {
          _phase = _FallPhase.postImpact;
          _impactAt = t;
          _postImpact.clear();
        } else if (t.difference(_armedAt!) > config.impactWindow) {
          _resetPhase();
        }
        return false;

      case _FallPhase.postImpact:
        final sinceImpact = t.difference(_impactAt!);
        if (sinceImpact < config.postImpactSettle) return false;
        if (sinceImpact < config.postImpactWindow) {
          _postImpact.add(magnitude);
          return false;
        }
        final stats = SignalStats.of(_postImpact);
        final confirmed = _postImpact.isNotEmpty &&
            stats.stdDev <= config.postImpactMaxStdDev;
        _resetPhase();
        if (confirmed) {
          _lastFallAt = t;
          return true;
        }
        return false;
    }
  }

  void _resetPhase() {
    _phase = _FallPhase.idle;
    _freeFallStart = null;
    _armedAt = null;
    _impactAt = null;
    _postImpact.clear();
  }

  void reset() {
    _resetPhase();
    _lastFallAt = null;
  }
}
