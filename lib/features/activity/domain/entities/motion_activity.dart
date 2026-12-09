/// Estados de actividad que el detector reconoce y anuncia por voz.
enum MotionActivity {
  still('Quieto'),
  walking('Caminando'),
  running('Corriendo');

  const MotionActivity(this.label);

  /// Texto corto para mostrar en pantalla.
  final String label;
}

/// Frase en español que se dice en voz alta cuando el estado cambia.
///
/// [previous] es el último estado que ya se anunció (null si es el primero),
/// así la frase describe la transición ("Cambiaste a caminata") y no solo
/// el estado nuevo.
String announcementFor(MotionActivity? previous, MotionActivity next) {
  switch (next) {
    case MotionActivity.still:
      return previous == null ? 'Estás quieto' : 'Te has detenido';
    case MotionActivity.walking:
      if (previous == MotionActivity.running) return 'Cambiaste a caminata';
      if (previous == MotionActivity.still) return 'Comenzaste a caminar';
      return 'Estás caminando';
    case MotionActivity.running:
      if (previous == MotionActivity.still) return 'Comenzaste a correr';
      return 'Estás corriendo';
  }
}
