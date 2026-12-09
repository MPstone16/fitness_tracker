# Reto: detector de actividad física con aviso por voz

Este documento explica cómo se implementó el reto y justifica cada decisión técnica. El código está en [lib/features/activity/](lib/features/activity/), y en la app aparece como la primera tarjeta de la pantalla principal: **Detector de Actividad**.

> Esta funcionalidad usa **solo plugins** (`sensors_plus`, `flutter_tts` y `permission_handler`), sin Platform Channels propios. Las funcionalidades anteriores (huella, contador de pasos y ruta GPS) se mantienen tal como estaban.

---

## 1. Qué hace

| Requisito | Cómo se cumple |
|---|---|
| Detectar de forma continua si el usuario camina, corre o se detuvo | El acelerómetro se lee a ~50 Hz y la actividad se reclasifica cada 200 ms sobre una ventana deslizante de 1,2 s |
| Anunciar cada cambio en voz alta, en español | `flutter_tts` con voz `es-ES` (o `es-MX`, `es-US`… si no está instalada). Ejemplos: "Estás corriendo", "Cambiaste a caminata", "Te has detenido" |
| Retraso máximo de 3 s | Retraso en el peor caso ≈ 2,9 s (ver [§4.3](#43-presupuesto-de-retraso-3-s)) |
| Detectar caídas y mostrar un diálogo inmediatamente | Detector en tres fases sobre los datos crudos. El diálogo aparece unos 1,5 s después del impacto |
| Mensaje de refuerzo si no hay respuesta en 15 s | Un `Timer` de 15 s en el diálogo muestra un recuadro rojo y repite la petición por voz |
| Evitar avisos repetitivos o falsos | Debounce de 1,5 s y no se repite el último estado anunciado |
| Permisos declarados y solicitados en tiempo de ejecución | `ACTIVITY_RECOGNITION` en el manifest y pedido con `permission_handler` antes de abrir el sensor |

---

## 2. Arquitectura

```
lib/features/activity/
├── data/datasources/
│   ├── motion_sensor_datasource.dart   # sensors_plus → Stream<MotionSample>
│   ├── voice_announcer.dart            # flutter_tts (voz en español)
│   └── activity_permission.dart        # permission_handler
├── domain/
│   ├── entities/
│   │   ├── motion_activity.dart        # quieto / caminando / corriendo + frases
│   │   ├── motion_sample.dart          # x, y, z, timestamp, magnitud
│   │   └── detection_config.dart       # TODOS los umbrales y tiempos
│   └── services/                       # Lógica pura en Dart, con pruebas
│       ├── activity_classifier.dart    # ventana deslizante + σ
│       ├── activity_debouncer.dart     # debounce del aviso de voz
│       ├── fall_detector.dart          # caída libre → impacto → confirmación
│       └── signal_stats.dart           # media y desviación estándar
└── presentation/
    ├── cubit/activity_monitor_cubit.dart   # une sensor, lógica y voz
    └── widgets/
        ├── activity_detector_widget.dart   # tarjeta + calibración
        └── fall_alert_dialog.dart          # diálogo con refuerzo a los 15 s
```

Flujo de datos:

```
sensors_plus (50 Hz) ──► MotionSample ──► |a| = √(x²+y²+z²)
                                              │
                    ┌─────────────────────────┴───────────────────────┐
                    ▼ (cada muestra)                                  ▼ (cada 200 ms)
              FallDetector                                    ActivityClassifier (σ, 1,2 s)
                    │ caída                                           │ estado instantáneo
                    ▼                                                 ▼
           Diálogo "¿Estás bien?"                          ActivityDebouncer (1,5 s)
           + voz, refuerzo a los 15 s                                 │ estado confirmado y nuevo
                                                                      ▼
                                                              flutter_tts: "Estás corriendo"
```

La lógica de decisión (clasificador, debounce y detector de caídas) no depende de Flutter ni del hardware. Por eso se prueba con señales sintéticas en [test/activity/](test/activity/).

---

## 3. Decisión: `sensors_plus` frente a `activity_recognition_flutter`

Para tomar la decisión se revisó el **código fuente de los dos paquetes**, no solo su descripción: la parte Dart y la implementación nativa de Android de `activity_recognition_flutter` 7.0.0 y `sensors_plus` 7.1.1.

### 3.1 Cómo funciona cada paquete por dentro

#### `sensors_plus` 7.1.1: datos crudos

```dart
accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval) // 20 ms ≈ 50 Hz
    .listen((AccelerometerEvent e) {
  // e.x, e.y, e.z  → aceleración en m/s² (gravedad incluida)
  // e.timestamp    → momento exacto de la lectura
});
```

- En Android registra un `SensorEventListener` sobre `Sensor.TYPE_ACCELEROMETER` con el `SensorManager` del sistema. No hay intermediarios.
- Entrega **cada lectura** a la frecuencia que pide la app. La marca de tiempo sale del propio evento del sensor (`event.timestamp`, convertido a hora real), así que los cálculos de ventanas y duraciones son precisos aunque Flutter tarde en procesar.
- No añade dependencias de Android ni permisos.
- **No interpreta nada**: no sabe si el usuario camina, corre o se cayó.

#### `activity_recognition_flutter` 7.0.0: actividad ya clasificada

```dart
ActivityRecognition().activityStream().listen((ActivityEvent e) {
  // e.type       → WALKING, RUNNING, STILL, ON_FOOT, IN_VEHICLE,
  //                ON_BICYCLE, TILTING o UNKNOWN
  // e.confidence → 0–100 %
  // e.timeStamp  → momento de la detección
});
```

Lo que hace en Android, según su código fuente:

1. Llama a la **Activity Recognition API de Google Play Services** (`ActivityRecognitionClient.requestActivityUpdates`), a través de la dependencia `com.google.android.gms:play-services-location:21.3.0`.
2. Pide detecciones con un **intervalo fijo de 5 000 ms** (`DETECTION_INTERVAL_MS = 5_000L`). Ese valor está escrito en el código nativo y **no se puede cambiar desde Dart**.
3. Google entrega cada resultado a un `BroadcastReceiver`, que **se queda solo con la actividad más probable** (`maxByOrNull { it.confidence }`) y descarta el resto.
4. El resultado se escribe en `SharedPreferences`. El plugin escucha ese cambio y lo envía a Flutter mediante Pigeon.
5. Si el registro en Google Play Services falla, el error **solo se escribe en el log** (`Log.e`). El stream de Dart no recibe ningún error, simplemente no emite.

En iOS usa `CMMotionActivityManager` de CoreMotion, cuya confianza tiene solo tres niveles (baja, media y alta), que el plugin traduce a la escala 0–100.

### 3.2 Qué tendríamos que procesar nosotros en cada caso

| Tarea | Con `sensors_plus` | Con `activity_recognition_flutter` |
|---|---|---|
| Calcular la magnitud `√(x²+y²+z²)` | Sí | No |
| Ventana deslizante y desviación estándar | Sí ([activity_classifier.dart](lib/features/activity/domain/services/activity_classifier.dart), ~65 líneas, más ~26 de [signal_stats.dart](lib/features/activity/domain/services/signal_stats.dart)) | No |
| Definir y justificar los umbrales quieto / caminando / corriendo | Sí | No |
| Reducir 8 tipos de actividad a nuestros 3 estados | No | **Sí**: hay que decidir qué hacer con `ON_FOOT` (camina **o** corre, sin saber cuál), `TILTING`, `UNKNOWN`, `IN_VEHICLE` y `ON_BICYCLE` |
| Filtrar por confianza (por ejemplo, ignorar < 70 %) | No | **Sí**, y hay que elegir y justificar ese umbral |
| Debounce del aviso de voz | **Sí** | **Sí**: la API de Google también cambia de opinión entre detecciones |
| Detección de caídas | Sí (mismo stream) | **Sí, y además con `sensors_plus`**: este paquete no da datos crudos |

La diferencia real de trabajo es el clasificador, unas 90 líneas de Dart sencillo y con pruebas. A cambio, `activity_recognition_flutter` obliga a hacer su propio mapeo y filtrado, y **no ahorra la dependencia de `sensors_plus`**, porque las caídas la necesitan igual.

### 3.3 El factor decisivo: el retraso máximo de 3 segundos

El reto exige que el cambio de estado se detecte en **3 s como máximo**. Cronología en el peor caso de cada opción:

| Etapa | `activity_recognition_flutter` | `sensors_plus` (nuestra implementación) |
|---|---|---|
| Espera hasta la siguiente detección | Hasta **5 s** (intervalo fijo del plugin) | Hasta 0,2 s (ciclo de clasificación) |
| Datos suficientes del nuevo estado | El clasificador de Google necesita varios segundos de movimiento para tener confianza; la primera detección tras el cambio suele seguir diciendo el estado anterior | 1,2 s (ventana deslizante) |
| Debounce (exigir que el estado se repita) | Al menos 1 detección más: **+5 s** | 1,5 s |
| **Total en el peor caso** | **≈ 10 s o más** | **≈ 2,9 s** |

Además, la documentación de Google indica que el intervalo solicitado es **orientativo**: las detecciones pueden llegar más tarde y la API puede pausarlas cuando el dispositivo está quieto para ahorrar batería.

**Conclusión:** con `activity_recognition_flutter` el requisito de 3 s **no se puede cumplir**, por mucho que se ajuste nuestro código, porque el intervalo de 5 s ya está fijado dentro del plugin. Con `sensors_plus` cada componente del retraso depende de nosotros y se puede **calcular y demostrar**.

### 3.4 Soporte y mantenimiento

Datos de pub.dev consultados en diciembre de 2026:

| | `sensors_plus` | `activity_recognition_flutter` |
|---|---|---|
| Última versión | 7.1.1 (octubre 2026) | 7.0.0 (noviembre 2026) |
| Publicador | Flutter Community (proyecto *plus_plugins*, el mismo de `connectivity_plus`, `share_plus`, `device_info_plus`…) | CARP, plataforma de investigación de la Universidad Técnica de Dinamarca (DTU) |
| Likes | ~1 040 | ~63 |
| Descargas en 30 días | ~940 000 | ~1 300 |
| Puntos pub | 160 / 160 | 150 / 160 |
| Plataformas | Android, iOS, Web | Android, iOS |
| Dependencia externa en Android | Ninguna (API estándar `SensorManager`) | Google Play Services |
| Estabilidad reciente de la API | Estable | Cambios incompatibles seguidos: en 6.1.0 renombró el paquete de Android, eliminó CocoaPods y subió el mínimo a iOS 15; en 7.0.0 cambió el comportamiento por defecto del servicio en primer plano |

**Lectura de los datos:** los dos paquetes están mantenidos. Que `activity_recognition_flutter` tenga pocas descargas no significa que esté abandonado: lo mantiene un grupo de investigación. Pero `sensors_plus` tiene unas **700 veces más uso**, lo que se traduce en más errores ya detectados y corregidos, más ejemplos y respuestas disponibles y menos riesgo de que deje de mantenerse.

**La dependencia de Google Play Services importa en la práctica.** En teléfonos sin Play Services (por ejemplo, Huawei recientes, ROM personalizadas o imágenes de emulador sin Google Play), `activity_recognition_flutter` no emite datos y, como se vio en [§3.1](#31-cómo-funciona-cada-paquete-por-dentro), **sin avisar con ningún error**. `sensors_plus` funciona en cualquier Android con acelerómetro.

### 3.5 Adecuación al alcance de esta app

Matriz de decisión. Los pesos reflejan los requisitos del reto, y cada criterio se puntúa de 1 (malo) a 5 (muy bueno):

| Criterio | Peso | `sensors_plus` | `activity_recognition_flutter` |
|---|---|---|---|
| Cumplir el retraso ≤ 3 s | 30 % | 5: se puede calcular (~2,9 s) | 1: imposible con un intervalo de 5 s |
| Reutilizarlo para detectar caídas | 20 % | 5: el mismo stream sirve para las dos cosas | 1: hay que añadir `sensors_plus` igualmente |
| Control y calibración por dispositivo | 15 % | 5: umbrales visibles y ajustables en la app | 1: clasificador cerrado |
| Soporte y compatibilidad | 15 % | 5 | 3: mantenido, pero con poco uso y dependiente de Play Services |
| Esfuerzo de implementación | 10 % | 2: hay que escribir y justificar el clasificador | 4: menos código, aunque requiere mapeo y filtrado |
| Consumo de batería | 10 % | 2: 50 Hz continuos mientras está activo | 5: Google agrupa las lecturas en hardware de bajo consumo |
| **Puntuación ponderada** | | **4,4 / 5** | **2,0 / 5** |

### 3.6 Lo que se pierde al no usar `activity_recognition_flutter`

Para ser justos, la otra opción tiene ventajas reales:

- **Clasificador más sofisticado:** es un modelo entrenado por Google con datos de millones de usuarios, que distingue mejor casos difíciles, como un teléfono suelto en un bolso o la vibración de un vehículo.
- **Más clases:** detecta vehículo y bicicleta, que nuestra app no necesita.
- **Menos batería:** el sistema agrupa las lecturas en el procesador de sensores de bajo consumo.
- **Funciona en segundo plano**, con su servicio en primer plano opcional.

Ninguna de ellas compensa el incumplimiento del límite de 3 s, que es un requisito obligatorio del reto, ni la necesidad de añadir `sensors_plus` de todos modos para las caídas.

### 3.7 Cuándo sí elegiría `activity_recognition_flutter`

Sería la mejor opción para una app que **registre la actividad durante todo el día en segundo plano**, por ejemplo un resumen de "minutos caminando hoy" o la detección de trayectos en coche o bicicleta. En ese caso la latencia no importa, la batería sí, y conviene distinguir más tipos de actividad. No es el caso de este reto, que pide **avisos inmediatos** mientras se usa la app.

### 3.8 Riesgos de la elección y cómo se mitigan

| Riesgo | Mitigación |
|---|---|
| Los umbrales no sirven igual en todos los teléfonos | Lecturas en vivo y controles de calibración en la app ([§9](#9-variabilidad-entre-dispositivos-y-calibración)) |
| Mayor consumo de batería | El sensor solo se escucha mientras el detector está iniciado. Se libera al pulsar *Detener* o al cerrar la pantalla (`close()` del Cubit cancela la suscripción) |
| El clasificador simple puede confundirse (teléfono en un bolso, vibración de un vehículo) | Debounce de 1,5 s y calibración. Para el alcance del reto (caminar, correr, detenerse) es suficiente |
| Solo funciona con la app abierta | Coincide con lo que pide el reto. Funcionar en segundo plano necesitaría un servicio en primer plano |

---

## 4. Detección de actividad

### 4.1 Magnitud resultante

```
|a| = √(x² + y² + z²)
```

La magnitud no depende de la orientación del teléfono (bolsillo, mano, bolso). En reposo vale ≈ 9,81 m/s², la gravedad. Se usa `accelerometerEventStream` (con gravedad) y no `userAccelerometerEventStream` porque la caída libre se reconoce justamente cuando la magnitud con gravedad cae cerca de 0.

### 4.2 Clasificación por desviación estándar (σ)

Sobre una **ventana deslizante de 1,2 s** (~60 muestras) se calcula la desviación estándar de `|a|`. La gravedad solo desplaza la media, así que σ mide únicamente cuánto se mueve el teléfono:

| Estado | Condición | Por qué |
|---|---|---|
| Quieto | σ < **1,0 m/s²** | Un teléfono en la mesa o en la mano tiene σ ≈ 0,05–0,3 (ruido del sensor y pulso). 1,0 deja margen para movimientos leves sin caminar |
| Caminando | 1,0 ≤ σ < **5,0 m/s²** | Al caminar, cada paso produce picos de ~1,2–1,5 g (12–15 m/s²) y valles de ~0,8 g. σ suele quedar entre 1,5 y 4 |
| Corriendo | σ ≥ **5,0 m/s²** | Al correr hay fase de vuelo (|a| baja) e impactos de 2–3 g (20–30 m/s²), así que σ supera 5 con facilidad |

**Ventana de 1,2 s:** a una cadencia normal (1,6–2 pasos/s caminando, 2,5–3 corriendo), 1,2 s contiene **al menos 2 pasos**, suficiente para que σ sea representativa. Una ventana más larga suavizaría más, pero rompería el límite de 3 s.

### 4.3 Presupuesto de retraso (≤ 3 s)

Peor caso desde que el usuario cambia de actividad hasta que se oye el aviso:

| Etapa | Tiempo máximo |
|---|---|
| La ventana de 1,2 s se llena de datos del nuevo estado | 1,2 s |
| Espera al siguiente ciclo de clasificación | 0,2 s |
| Debounce: el estado nuevo debe mantenerse estable | 1,5 s |
| **Total** | **≈ 2,9 s** |

En la práctica, σ cruza el umbral cuando la ventana tiene poco más de la mitad de datos nuevos (~0,6 s), así que el retraso típico es de unos 2,3 s.

---

## 5. Debounce del aviso de voz

### 5.1 Qué es

En un stream, un **debounce** deja pasar un valor solo cuando la fuente lleva un tiempo determinado sin cambiar. Si llega un valor distinto antes de cumplirse ese tiempo, el contador se reinicia. Es lo que hace, por ejemplo, el buscador de una app que espera a que dejes de escribir antes de lanzar la búsqueda (`debounceTime` en RxDart).

Aquí se aplica sobre el stream de estados instantáneos ([activity_debouncer.dart](lib/features/activity/domain/services/activity_debouncer.dart)):

1. Si el estado recibido es distinto del candidato actual, pasa a ser el nuevo candidato y el reloj se reinicia.
2. Si es igual al último **ya anunciado**, no se dice nada (no hay avisos repetidos).
3. Si el candidato lleva **≥ 1,5 s** sin interrupción, se anuncia y se guarda como último anunciado.

Se implementó con las marcas de tiempo del sensor en lugar de `Timer` o RxDart. Así la lógica es determinista, se puede probar sin esperar en tiempo real y no añade otra dependencia.

### 5.2 Por qué 1,5 s

- **Filtra lo que no es un cambio real.** Un tropiezo, sacar el teléfono del bolsillo, un golpe o detenerse un instante en un cruce duran menos de 1 s. Con 1,5 s esos picos se descartan (ver la prueba *"un pico breve no genera aviso"*).
- **Equivale a 2–3 pasos completos.** Si el nuevo estado dura 1,5 s seguidos, el usuario de verdad cambió de ritmo.
- **Cabe en el límite.** 1,5 s de debounce + 1,4 s de ventana y ciclo ≈ 2,9 s < 3 s. Un debounce de 2 s o más no cumpliría el retraso máximo, y uno de 1 s o menos dejaría pasar más falsos avisos.
- **La app no habla demasiado.** Como mucho habría un aviso cada 1,5 s y solo con estados realmente distintos. Si los estados alternan rápido, no se anuncia nada.

---

## 6. Detección de caídas

Ninguno de los dos paquetes detecta caídas, así que se usa la magnitud cruda de `sensors_plus` y se evalúa **cada muestra** (no cada 200 ms) para no perder el impacto, que dura apenas 20–60 ms. Implementación: [fall_detector.dart](lib/features/activity/domain/services/fall_detector.dart).

### 6.1 Patrón de una caída

```
 |a| (m/s²)
 30 ┤                 ╭╮  ← impacto ≥ 25 (≈ 2,5 g)
 20 ┤                 ││╭╮
 10 ┤━━━━━━━━╮        │││╰╮╭─────────── ← quietud (σ ≤ 2,5)
  5 ┤        ╰────────╯     ← caída libre < 6 durante ≥ 80 ms
  0 ┼────────┴────────┴──┴──┴────────────► tiempo
          reposo    cae   golpe rebote   en el suelo
```

| Fase | Condición | Valor y justificación |
|---|---|---|
| 1. Caída libre | `|a|` < **6,0 m/s² (~0,6 g)** durante **≥ 80 ms** | En caída libre ideal `|a|` → 0, pero el cuerpo no cae como un objeto suelto (rota y se apoya), así que el valor real ronda 0,2–0,6 g. 80 ms descarta los valles de una sola muestra (ruido) |
| 2. Impacto | `|a|` ≥ **25 m/s² (~2,5 g)** en menos de **1 s** después | Caminar genera picos de 1,2–1,5 g y sentarse de golpe ~1,5–2 g. Los estudios de detección de caídas con smartphone sitúan el impacto de una caída en 2,5–3,5 g y suelen usar umbrales entre 2 y 3 g. 2,5 g separa con margen las actividades diarias. 1 s cubre una caída desde la altura de una persona (~0,5–0,7 s) |
| 3. Confirmación | Se ignoran 300 ms de rebote y, hasta 1,5 s después del impacto, σ ≤ **2,5 m/s²** | Tras una caída real, la persona queda en el suelo o se mueve poco. Si sigue corriendo o saltando, σ es alta (> 5) y el evento se descarta |
| Cooldown | **10 s** sin nuevas detecciones | Un mismo evento (golpe y rebotes) no debe abrir varios diálogos |

### 6.2 Cómo se reducen los falsos positivos

1. **Secuencia de tres fases obligatoria.** Un pico aislado, por ejemplo un golpe al teléfono sobre la mesa, no cumple la caída libre previa.
2. **Duración mínima de la caída libre (80 ms).** Elimina los valles de ruido de 1–2 muestras.
3. **Confirmación posterior al impacto.** Descarta correr y saltar, que también tienen vuelo e impacto.
4. **Cooldown.** Evita alertas repetidas.
5. **Umbral calibrable** desde la app (15–40 m/s²), porque algunos sensores baratos saturan en ±2 g o ±4 g y otros son más sensibles.

### 6.3 El diálogo

- Se abre **automáticamente** al confirmar la caída, con `barrierDismissible: false` y `PopScope(canPop: false)`: el usuario debe responder con un botón.
- La voz pregunta: *"Detectamos una posible caída. ¿Estás bien?"*.
- A los **15 s** sin respuesta aparece un recuadro rojo: *"No hemos recibido tu respuesta. Por favor, confirma que estás bien…"*, y la voz insiste.
- Botones: **Estoy bien** / **Necesito ayuda**. Mientras el diálogo está abierto se silencian los avisos de actividad para no tapar la alerta.

**Limitación conocida:** si el teléfono se cae solo de la mano al suelo, el patrón es idéntico al de una caída: caída libre, impacto y quietud. Distinguirlo exigiría más sensores (giroscopio, presión) o aprendizaje automático. Por eso el diálogo pregunta en vez de actuar por su cuenta.

---

## 7. Síntesis de voz: `flutter_tts`

| Opción | Valoración |
|---|---|
| **`flutter_tts` (elegida)** | Usa el motor TTS del sistema (Google TTS en Android). Funciona **sin internet** y sin coste, tiene voces en español, unos 1 600 likes y unas 850 000 descargas al mes, y soporta Android, iOS, Web, Windows y macOS |
| TTS en la nube (Google Cloud, Azure, ElevenLabs) | Voces más naturales, pero necesitan internet, clave de API y pago, y añaden latencia de red. Esto último es malo para un aviso que debe sonar en menos de 3 s |
| Audios pregrabados (`audioplayers`) | Latencia mínima, pero cada frase nueva requiere grabar otro archivo y no se pueden generar mensajes dinámicos |

Configuración ([voice_announcer.dart](lib/features/activity/data/datasources/voice_announcer.dart)):

- Se prueba `es-ES`, `es-MX`, `es-US`, `es-419` y `es`, en ese orden, con `isLanguageAvailable`, porque no todos los teléfonos traen la misma voz. La voz elegida se muestra en la tarjeta.
- `speak()` primero hace `stop()`: si llega un aviso nuevo, interrumpe al anterior, porque siempre importa el estado más reciente.
- `awaitSpeakCompletion(false)`: el detector no se bloquea mientras habla.
- En el manifest se añadió `<queries>` con `android.intent.action.TTS_SERVICE`. Sin esto, en Android 11+ la app no "ve" el motor TTS y no habla.

> Al compilar, Flutter avisa de que `flutter_tts` todavía aplica el Kotlin Gradle Plugin y de que versiones futuras de Flutter podrían rechazarlo. Hoy compila sin problemas, pero conviene actualizar el plugin cuando salga una versión migrada.

---

## 8. Permisos

| Permiso | Dónde | ¿Por qué? |
|---|---|---|
| `android.permission.ACTIVITY_RECOGNITION` | Manifest + **solicitud en tiempo de ejecución** (`Permission.activityRecognition.request()`) antes de abrir el sensor | Es el permiso de "Actividad física" que Android 10+ exige para los datos de actividad y pasos. Si se deniega, el detector no arranca y muestra *"Permiso de actividad física denegado. Actívalo en Ajustes."* |
| `<queries>` con `TTS_SERVICE` | Manifest | No es un permiso, pero sin él el TTS no funciona en Android 11+ (visibilidad de paquetes) |

Permisos que **no** se necesitan, y por qué:

- **`BODY_SENSORS`**: es para sensores corporales, como el pulso, no para el acelerómetro. Ya estaba en el manifest por el contador de pasos original.
- **`HIGH_SAMPLING_RATE_SENSORS`**: solo hace falta en Android 12+ para muestrear a más de 200 Hz. Aquí se usan unos 50 Hz.
- **TTS**: no requiere ningún permiso.

> **Nota honesta:** en Android, el acelerómetro que lee `sensors_plus` no está protegido por un permiso de ejecución y entrega datos aunque no se conceda `ACTIVITY_RECOGNITION`. Los datos que sí se bloquean sin ese permiso son los de reconocimiento de actividad del sistema y los del contador de pasos (`TYPE_STEP_COUNTER`). Aun así, se declara y se solicita antes de iniciar, como pide el reto, porque es el permiso que representa el acceso a la actividad física del usuario, y lo necesitaría `activity_recognition_flutter` si se cambiara de paquete.

---

## 9. Variabilidad entre dispositivos y calibración

Como indica el enunciado, los valores de sensibilidad dependen de la calidad del acelerómetro de cada teléfono. Por eso:

- Todos los umbrales están en un solo lugar: [detection_config.dart](lib/features/activity/domain/entities/detection_config.dart).
- Mientras el detector está activo, la tarjeta muestra la **lectura instantánea**, la **σ** y la **magnitud** en vivo. Así se puede ver qué valores da el propio teléfono al estar quieto, caminar y correr.
- La sección **Calibración del sensor** permite mover, sin recompilar, el umbral quieto → caminando, el umbral caminando → corriendo y el umbral de impacto. También tiene un botón **Probar voz**.

Procedimiento sugerido: con el detector activo, caminar 10 s y correr 10 s mirando la σ, y poner cada umbral entre los valores observados.

---

## 10. Pruebas

```bash
flutter test
```

| Archivo | Qué comprueba |
|---|---|
| [activity_classifier_test.dart](test/activity/activity_classifier_test.dart) | Señales sintéticas de reposo, caminata y carrera se clasifican bien; la ventana olvida datos viejos |
| [activity_debouncer_test.dart](test/activity/activity_debouncer_test.dart) | Anuncia a los 1,5 s, no repite estados, ignora picos de 0,6 s y nunca habla si los estados alternan rápido |
| [fall_detector_test.dart](test/activity/fall_detector_test.dart) | Detecta la caída típica; descarta un golpe sin caída libre, una caída libre sin impacto, un impacto seguido de carrera y un impacto bajo el umbral; aplica el cooldown |
| [fall_alert_dialog_test.dart](test/activity/fall_alert_dialog_test.dart) | El refuerzo aparece exactamente a los 15 s y no aparece si el usuario responde antes |

Estado: `flutter analyze` sin problemas, **19/19 pruebas superadas** y `flutter build apk --debug` correcto. Los umbrales se validaron con señales sintéticas: falta probarlos en un teléfono real, caminando, corriendo y simulando caídas sobre una superficie blanda.
