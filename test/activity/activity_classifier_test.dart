import 'package:fitness_tracker/features/activity/domain/entities/detection_config.dart';
import 'package:fitness_tracker/features/activity/domain/entities/motion_activity.dart';
import 'package:fitness_tracker/features/activity/domain/services/activity_classifier.dart';
import 'package:flutter_test/flutter_test.dart';

import 'signal_helpers.dart';

void main() {
  final t0 = DateTime(2026, 1, 1);

  MotionActivity? classify(List<double> signal) {
    final classifier = ActivityClassifier(const DetectionConfig());
    for (var i = 0; i < signal.length; i++) {
      classifier.add(t0.add(sampleStep * i), signal[i]);
    }
    return classifier.classify()?.activity;
  }

  const window = Duration(seconds: 2);

  test('teléfono en reposo → quieto', () {
    expect(classify(periodic(duration: window, amplitude: 0.2)),
        MotionActivity.still);
  });

  test('oscilación moderada → caminando', () {
    expect(classify(periodic(duration: window, amplitude: 3.5)),
        MotionActivity.walking);
  });

  test('oscilación fuerte → corriendo', () {
    expect(classify(periodic(duration: window, amplitude: 10, hz: 2.8)),
        MotionActivity.running);
  });

  test('sin muestras suficientes no clasifica', () {
    expect(classify(constant(const Duration(milliseconds: 100), 9.81)), isNull);
  });

  test('la ventana olvida datos viejos', () {
    final signal = [
      ...periodic(duration: const Duration(seconds: 3), amplitude: 10),
      ...periodic(duration: window, amplitude: 0.2),
    ];
    expect(classify(signal), MotionActivity.still);
  });
}
