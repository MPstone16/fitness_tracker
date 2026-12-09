import 'package:fitness_tracker/features/activity/domain/entities/detection_config.dart';
import 'package:fitness_tracker/features/activity/domain/services/fall_detector.dart';
import 'package:flutter_test/flutter_test.dart';

import 'signal_helpers.dart';

void main() {
  final t0 = DateTime(2026, 1, 1);
  const ms = Duration(milliseconds: 1);

  /// Devuelve cuántas caídas se detectaron.
  int falls(List<double> signal, [FallDetector? detector]) {
    final d = detector ?? FallDetector(const DetectionConfig());
    var count = 0;
    for (var i = 0; i < signal.length; i++) {
      if (d.add(t0.add(sampleStep * i), signal[i])) count++;
    }
    return count;
  }

  /// Caída típica: reposo, ~400 ms de caída libre, impacto, rebote y
  /// persona en el suelo.
  List<double> typicalFall() => [
        ...constant(ms * 500, 9.81),
        ...constant(ms * 400, 2.0), // caída libre
        ...constant(ms * 40, 32.0), // impacto ≈ 3,3 g
        ...periodic(duration: ms * 200, amplitude: 8), // rebote
        ...periodic(duration: ms * 2000, amplitude: 0.5), // en el suelo
      ];

  test('detecta una caída con caída libre + impacto + quietud', () {
    expect(falls(typicalFall()), 1);
  });

  test('un golpe sin caída libre previa no es caída', () {
    expect(
      falls([
        ...constant(ms * 500, 9.81),
        ...constant(ms * 40, 35.0),
        ...constant(ms * 2000, 9.81),
      ]),
      0,
    );
  });

  test('caída libre sin impacto (teléfono lanzado y atrapado) no es caída', () {
    expect(
      falls([
        ...constant(ms * 300, 2.0),
        ...constant(ms * 3000, 9.81),
      ]),
      0,
    );
  });

  test('impacto seguido de movimiento intenso (correr/saltar) se descarta', () {
    expect(
      falls([
        ...constant(ms * 400, 2.0),
        ...constant(ms * 40, 30.0),
        ...periodic(duration: ms * 3000, amplitude: 10, hz: 2.8),
      ]),
      0,
    );
  });

  test('el cooldown evita alertas repetidas por el mismo evento', () {
    expect(falls([...typicalFall(), ...typicalFall()]), 1);
  });

  test('un impacto por debajo del umbral no cuenta', () {
    expect(
      falls([
        ...constant(ms * 400, 2.0),
        ...constant(ms * 40, 20.0),
        ...constant(ms * 2000, 9.81),
      ]),
      0,
    );
  });
}
