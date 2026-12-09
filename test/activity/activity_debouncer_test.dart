import 'package:fitness_tracker/features/activity/domain/entities/motion_activity.dart';
import 'package:fitness_tracker/features/activity/domain/services/activity_debouncer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const tick = Duration(milliseconds: 200);
  const hold = Duration(milliseconds: 1500);
  final t0 = DateTime(2026, 1, 1);

  /// Alimenta el debouncer con una secuencia de estados (uno por tick) y
  /// devuelve qué se anunció y en qué tick.
  Map<int, MotionActivity> run(List<MotionActivity> states,
      [ActivityDebouncer? debouncer]) {
    final d = debouncer ?? ActivityDebouncer(holdTime: hold);
    final out = <int, MotionActivity>{};
    for (var i = 0; i < states.length; i++) {
      final a = d.add(states[i], t0.add(tick * i));
      if (a != null) out[i] = a;
    }
    return out;
  }

  List<MotionActivity> repeat(MotionActivity a, int n) => List.filled(n, a);

  test('anuncia solo tras 1,5 s estable', () {
    final out = run(repeat(MotionActivity.walking, 10));
    // tick 0 = inicio; 1500 ms / 200 ms = 7,5 → se anuncia en el tick 8
    expect(out, {8: MotionActivity.walking});
  });

  test('no repite el mismo estado', () {
    final out = run(repeat(MotionActivity.walking, 30));
    expect(out.length, 1);
  });

  test('un pico breve no genera aviso ni reinicia el estado anunciado', () {
    final out = run([
      ...repeat(MotionActivity.walking, 10), // se anuncia caminando
      ...repeat(MotionActivity.running, 3), // 0,6 s: ruido
      ...repeat(MotionActivity.walking, 10),
    ]);
    expect(out.values, [MotionActivity.walking]);
  });

  test('un cambio real se anuncia', () {
    final out = run([
      ...repeat(MotionActivity.walking, 10),
      ...repeat(MotionActivity.running, 10),
    ]);
    expect(out.values, [MotionActivity.walking, MotionActivity.running]);
  });

  test('estados que alternan rápido nunca se anuncian', () {
    final flicker = List.generate(
      40,
      (i) => i.isEven ? MotionActivity.walking : MotionActivity.running,
    );
    expect(run(flicker), isEmpty);
  });
}
