import '../entities/motion_activity.dart';

/// Debounce del aviso de voz.
///
/// Recibe la clasificación instantánea (que puede saltar de un estado a otro
/// por ruido) y solo deja pasar un estado cuando:
/// 1. se ha mantenido igual, sin interrupciones, durante [holdTime], y
/// 2. es distinto del último estado que ya se anunció.
///
/// Si en medio aparece otro estado, el contador vuelve a empezar. Así un
/// tropiezo, un golpe al teléfono o una pausa breve no generan avisos.
class ActivityDebouncer {
  ActivityDebouncer({required this.holdTime});

  final Duration holdTime;

  MotionActivity? _candidate;
  DateTime? _candidateSince;
  MotionActivity? _lastAnnounced;

  MotionActivity? get lastAnnounced => _lastAnnounced;

  /// Devuelve el estado que hay que anunciar ahora, o null si no toca hablar.
  MotionActivity? add(MotionActivity state, DateTime now) {
    if (state != _candidate) {
      _candidate = state;
      _candidateSince = now;
      return null;
    }
    if (state == _lastAnnounced) return null;
    if (now.difference(_candidateSince!) >= holdTime) {
      _lastAnnounced = state;
      return state;
    }
    return null;
  }

  void reset() {
    _candidate = null;
    _candidateSince = null;
    _lastAnnounced = null;
  }
}
