import 'package:sensors_plus/sensors_plus.dart';

import '../../domain/entities/motion_sample.dart';

/// Fuente de lecturas del acelerómetro.
abstract class MotionSensorDataSource {
  Stream<MotionSample> samples(Duration samplingPeriod);
}

/// Implementación con el plugin sensors_plus.
///
/// Se usa `accelerometerEventStream` (gravedad incluida) y no
/// `userAccelerometerEventStream`, porque la caída libre se reconoce
/// justamente cuando la magnitud con gravedad cae cerca de 0.
class SensorsPlusMotionDataSource implements MotionSensorDataSource {
  @override
  Stream<MotionSample> samples(Duration samplingPeriod) {
    return accelerometerEventStream(samplingPeriod: samplingPeriod).map(
      (e) => MotionSample(e.x, e.y, e.z, e.timestamp),
    );
  }
}
