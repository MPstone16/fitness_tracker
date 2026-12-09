import 'package:equatable/equatable.dart';

/// Parámetros del detector de actividad y de caídas.
///
/// Los valores por defecto están justificados en RETO.md. Los umbrales de
/// sensibilidad se pueden ajustar desde la app (sección "Calibración"),
/// porque la calidad del acelerómetro cambia de un teléfono a otro.
class DetectionConfig extends Equatable {
  // ── Muestreo y clasificación de actividad ──────────────────────────────

  /// Periodo de muestreo pedido al sensor (≈ 50 Hz).
  final Duration samplingPeriod;

  /// Ventana deslizante sobre la que se calcula la desviación estándar.
  final Duration classificationWindow;

  /// Cada cuánto se reclasifica la actividad.
  final Duration classificationInterval;

  /// Muestras mínimas en la ventana para dar una clasificación.
  final int minSamplesPerWindow;

  /// Desviación estándar (m/s²) por debajo de la cual se considera "quieto".
  final double stillMaxStdDev;

  /// Desviación estándar (m/s²) por debajo de la cual se considera
  /// "caminando". Por encima: "corriendo".
  final double walkingMaxStdDev;

  // ── Debounce del aviso de voz ──────────────────────────────────────────

  /// Tiempo que un estado nuevo debe mantenerse estable antes de anunciarlo.
  final Duration debounceDuration;

  // ── Detección de caídas ────────────────────────────────────────────────

  /// Magnitud (m/s²) por debajo de la cual hay "caída libre" (≈ 0,6 g).
  final double freeFallThreshold;

  /// Duración mínima de la caída libre para tomarla en cuenta.
  final Duration freeFallMinDuration;

  /// Magnitud (m/s²) a partir de la cual se considera un impacto (≈ 2,5 g).
  final double impactThreshold;

  /// Tiempo máximo entre la caída libre y el impacto.
  final Duration impactWindow;

  /// Rebote tras el impacto que se ignora antes de medir la quietud.
  final Duration postImpactSettle;

  /// Ventana tras el impacto en la que se comprueba que el usuario no siguió
  /// moviéndose con normalidad (descarta saltos y zancadas al correr).
  final Duration postImpactWindow;

  /// Desviación estándar máxima (m/s²) tras el impacto para confirmar caída.
  final double postImpactMaxStdDev;

  /// Tiempo tras una caída en el que no se detecta otra.
  final Duration fallCooldown;

  const DetectionConfig({
    this.samplingPeriod = const Duration(milliseconds: 20),
    this.classificationWindow = const Duration(milliseconds: 1200),
    this.classificationInterval = const Duration(milliseconds: 200),
    this.minSamplesPerWindow = 15,
    this.stillMaxStdDev = 1.0,
    this.walkingMaxStdDev = 5.0,
    this.debounceDuration = const Duration(milliseconds: 1500),
    this.freeFallThreshold = 6.0,
    this.freeFallMinDuration = const Duration(milliseconds: 80),
    this.impactThreshold = 25.0,
    this.impactWindow = const Duration(milliseconds: 1000),
    this.postImpactSettle = const Duration(milliseconds: 300),
    this.postImpactWindow = const Duration(milliseconds: 1500),
    this.postImpactMaxStdDev = 2.5,
    this.fallCooldown = const Duration(seconds: 10),
  });

  DetectionConfig copyWith({
    double? stillMaxStdDev,
    double? walkingMaxStdDev,
    double? impactThreshold,
  }) {
    return DetectionConfig(
      samplingPeriod: samplingPeriod,
      classificationWindow: classificationWindow,
      classificationInterval: classificationInterval,
      minSamplesPerWindow: minSamplesPerWindow,
      stillMaxStdDev: stillMaxStdDev ?? this.stillMaxStdDev,
      walkingMaxStdDev: walkingMaxStdDev ?? this.walkingMaxStdDev,
      debounceDuration: debounceDuration,
      freeFallThreshold: freeFallThreshold,
      freeFallMinDuration: freeFallMinDuration,
      impactThreshold: impactThreshold ?? this.impactThreshold,
      impactWindow: impactWindow,
      postImpactSettle: postImpactSettle,
      postImpactWindow: postImpactWindow,
      postImpactMaxStdDev: postImpactMaxStdDev,
      fallCooldown: fallCooldown,
    );
  }

  @override
  List<Object> get props => [
        samplingPeriod,
        classificationWindow,
        classificationInterval,
        minSamplesPerWindow,
        stillMaxStdDev,
        walkingMaxStdDev,
        debounceDuration,
        freeFallThreshold,
        freeFallMinDuration,
        impactThreshold,
        impactWindow,
        postImpactSettle,
        postImpactWindow,
        postImpactMaxStdDev,
        fallCooldown,
      ];
}
