import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Servicio de avisos por voz.
abstract class VoiceAnnouncer {
  /// Idioma que se configuró (null si aún no se inicializa).
  String? get language;

  Future<void> init();
  Future<void> speak(String text);
  Future<void> stop();
}

/// Implementación con el plugin flutter_tts (usa el motor TTS del sistema).
class FlutterTtsAnnouncer implements VoiceAnnouncer {
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  String? _language;

  /// Variantes de español en orden de preferencia: no todos los teléfonos
  /// traen la misma voz instalada.
  static const _spanishCandidates = ['es-ES', 'es-MX', 'es-US', 'es-419', 'es'];

  @override
  String? get language => _language;

  @override
  Future<void> init() async {
    if (_ready) return;

    for (final lang in _spanishCandidates) {
      try {
        final available = await _tts.isLanguageAvailable(lang);
        if (available == true || available == 1) {
          await _tts.setLanguage(lang);
          _language = lang;
          break;
        }
      } catch (e) {
        debugPrint('TTS: no se pudo comprobar $lang: $e');
      }
    }
    if (_language == null) {
      // Si el motor no informa disponibilidad, se intenta igualmente.
      await _tts.setLanguage('es-ES');
      _language = 'es-ES';
    }

    await _tts.setSpeechRate(0.5);
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);
    // No esperar a que termine de hablar: el detector no debe bloquearse.
    await _tts.awaitSpeakCompletion(false);
    _ready = true;
  }

  @override
  Future<void> speak(String text) async {
    if (!_ready) await init();
    // Cortar el aviso anterior: siempre importa el estado más reciente.
    await _tts.stop();
    await _tts.speak(text);
  }

  @override
  Future<void> stop() => _tts.stop();
}
