import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/datasources/activity_permission.dart';
import '../../data/datasources/motion_sensor_datasource.dart';
import '../../data/datasources/voice_announcer.dart';
import '../../domain/entities/detection_config.dart';
import '../../domain/entities/motion_activity.dart';
import '../../domain/entities/motion_sample.dart';
import '../../domain/services/activity_classifier.dart';
import '../../domain/services/activity_debouncer.dart';
import '../../domain/services/fall_detector.dart';

class ActivityMonitorState extends Equatable {
  final bool isMonitoring;
  final bool isStarting;

  /// Clasificación instantánea (sin debounce): sirve para calibrar.
  final MotionActivity? currentReading;

  /// Último estado confirmado y anunciado por voz.
  final MotionActivity? announcedActivity;

  final double stdDev;
  final double magnitude;

  /// Se incrementa con cada caída detectada (la UI abre el diálogo).
  final int fallCount;
  final bool fallAlertActive;

  final String statusMessage;
  final String? voiceLanguage;
  final DetectionConfig config;

  const ActivityMonitorState({
    this.isMonitoring = false,
    this.isStarting = false,
    this.currentReading,
    this.announcedActivity,
    this.stdDev = 0,
    this.magnitude = 0,
    this.fallCount = 0,
    this.fallAlertActive = false,
    this.statusMessage = 'Presiona Iniciar',
    this.voiceLanguage,
    this.config = const DetectionConfig(),
  });

  ActivityMonitorState copyWith({
    bool? isMonitoring,
    bool? isStarting,
    MotionActivity? currentReading,
    MotionActivity? announcedActivity,
    bool clearActivity = false,
    double? stdDev,
    double? magnitude,
    int? fallCount,
    bool? fallAlertActive,
    String? statusMessage,
    String? voiceLanguage,
    DetectionConfig? config,
  }) {
    return ActivityMonitorState(
      isMonitoring: isMonitoring ?? this.isMonitoring,
      isStarting: isStarting ?? this.isStarting,
      currentReading:
          clearActivity ? null : currentReading ?? this.currentReading,
      announcedActivity:
          clearActivity ? null : announcedActivity ?? this.announcedActivity,
      stdDev: stdDev ?? this.stdDev,
      magnitude: magnitude ?? this.magnitude,
      fallCount: fallCount ?? this.fallCount,
      fallAlertActive: fallAlertActive ?? this.fallAlertActive,
      statusMessage: statusMessage ?? this.statusMessage,
      voiceLanguage: voiceLanguage ?? this.voiceLanguage,
      config: config ?? this.config,
    );
  }

  @override
  List<Object?> get props => [
        isMonitoring,
        isStarting,
        currentReading,
        announcedActivity,
        stdDev,
        magnitude,
        fallCount,
        fallAlertActive,
        statusMessage,
        voiceLanguage,
        config,
      ];
}

/// Une el sensor, el clasificador, el debounce, el detector de caídas y la
/// voz. Toda la lógica de decisión vive en las clases de `domain/services`,
/// que se prueban sin dispositivo.
class ActivityMonitorCubit extends Cubit<ActivityMonitorState> {
  ActivityMonitorCubit({
    required this._sensor,
    required this._voice,
    required this._requestPermission,
    DetectionConfig config = const DetectionConfig(),
  })  : _classifier = ActivityClassifier(config),
        _debouncer = ActivityDebouncer(holdTime: config.debounceDuration),
        _fallDetector = FallDetector(config),
        super(ActivityMonitorState(config: config));

  final MotionSensorDataSource _sensor;
  final VoiceAnnouncer _voice;
  final PermissionRequester _requestPermission;
  final ActivityClassifier _classifier;
  final ActivityDebouncer _debouncer;
  final FallDetector _fallDetector;

  StreamSubscription<MotionSample>? _subscription;
  DateTime? _lastClassification;

  Future<void> start() async {
    if (state.isMonitoring || state.isStarting) return;
    emit(state.copyWith(isStarting: true, statusMessage: 'Solicitando permisos...'));

    final granted = await _requestPermission();
    if (isClosed) return;
    if (!granted) {
      emit(state.copyWith(
        isStarting: false,
        statusMessage:
            'Permiso de actividad física denegado. Actívalo en Ajustes.',
      ));
      return;
    }

    await _voice.init();
    if (isClosed) return;

    _classifier.reset();
    _debouncer.reset();
    _fallDetector.reset();
    _lastClassification = null;

    _subscription = _sensor.samples(state.config.samplingPeriod).listen(
      _onSample,
      onError: (Object error) {
        if (!isClosed) {
          emit(state.copyWith(statusMessage: 'Error del sensor: $error'));
        }
      },
    );

    emit(state.copyWith(
      isStarting: false,
      isMonitoring: true,
      clearActivity: true,
      voiceLanguage: _voice.language,
      statusMessage: 'Detectando actividad...',
    ));
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    await _voice.stop();
    if (isClosed) return;
    emit(state.copyWith(
      isMonitoring: false,
      clearActivity: true,
      stdDev: 0,
      magnitude: 0,
      statusMessage: 'Detector detenido',
    ));
  }

  void _onSample(MotionSample sample) {
    final t = sample.timestamp;
    final magnitude = sample.magnitude;

    _classifier.add(t, magnitude);

    // La caída se evalúa en CADA muestra (no espera al ciclo de 200 ms).
    if (_fallDetector.add(t, magnitude)) {
      _onFallDetected();
    }

    final last = _lastClassification;
    if (last != null &&
        t.difference(last) < state.config.classificationInterval) {
      return;
    }
    _lastClassification = t;

    final reading = _classifier.classify();
    if (reading == null) return;

    final previous = _debouncer.lastAnnounced;
    final toAnnounce = _debouncer.add(reading.activity, t);
    if (toAnnounce != null && !state.fallAlertActive) {
      _voice.speak(announcementFor(previous, toAnnounce));
    }

    emit(state.copyWith(
      currentReading: reading.activity,
      announcedActivity: toAnnounce,
      stdDev: reading.stdDev,
      magnitude: magnitude,
    ));
  }

  void _onFallDetected() {
    _voice.speak('Detectamos una posible caída. ¿Estás bien?');
    emit(state.copyWith(
      fallCount: state.fallCount + 1,
      fallAlertActive: true,
      statusMessage: 'Posible caída detectada',
    ));
  }

  /// El diálogo lleva 15 s sin respuesta: se refuerza la petición por voz.
  void remindFallConfirmation() {
    _voice.speak('No recibimos respuesta. Por favor, confirma si estás bien.');
  }

  /// El usuario respondió al diálogo de caída.
  void resolveFall({required bool isOk}) {
    _voice.speak(isOk
        ? 'Me alegra que estés bien'
        : 'Mantén la calma. Pide ayuda a alguien cercano.');
    emit(state.copyWith(
      fallAlertActive: false,
      statusMessage: state.isMonitoring
          ? 'Detectando actividad...'
          : state.statusMessage,
    ));
  }

  /// Ajusta los umbrales de sensibilidad (calibración por dispositivo).
  void updateConfig(DetectionConfig config) {
    _classifier.config = config;
    _fallDetector.config = config;
    emit(state.copyWith(config: config));
  }

  Future<void> testVoice() async {
    await _voice.init();
    await _voice.speak('Hola, así sonarán los avisos de actividad');
    if (!isClosed) emit(state.copyWith(voiceLanguage: _voice.language));
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _voice.stop();
    return super.close();
  }
}
