# Fitness Tracker: app Flutter con Platform Channels

Fitness Tracker es una app móvil hecha en Flutter. Su objetivo es mostrar cómo una app Flutter se comunica con el código nativo de Android (Kotlin) mediante **Platform Channels**, sin usar plugins de terceros para el hardware. La app usa tres capacidades del dispositivo:

| Función | Hardware / API nativa | Tipo de canal |
|---|---|---|
| Inicio de sesión con huella | `BiometricPrompt` (AndroidX Biometric) | `MethodChannel` |
| Contador de pasos y tipo de actividad | Acelerómetro (`SensorManager`) | `EventChannel` + `MethodChannel` de control |
| Registro de ruta GPS | `LocationManager` | `MethodChannel` + `EventChannel` |
| **Detector de actividad con voz y alerta de caídas** (reto) | Acelerómetro + motor TTS | **Plugins**: `sensors_plus`, `flutter_tts`, `permission_handler` |

> El detector de actividad del reto se documenta aparte, con todas sus justificaciones técnicas, en **[RETO.md](RETO.md)**. Para usar la app y provocar cada alerta, ver **[GUIA_DE_USO.md](GUIA_DE_USO.md)**.

> El código nativo existe solo para **Android**. Las carpetas `ios/`, `web/`, `windows/`, `linux/` y `macos/` son las que genera Flutter por defecto y no implementan los canales. En esas plataformas, las llamadas fallan o no devuelven datos.

---

## 1. Flujo de la aplicación

```
Inicio de la app
   │
   ▼
LoginPage ──(botón "Autenticar con Huella")──► AuthBloc ──► AuthenticateUser ──► BiometricDataSource
   │                                                                                   │ MethodChannel
   │                                                                                   ▼
   │                                                                       MainActivity.kt (BiometricPrompt)
   │◄──────────── AuthSuccess / AuthFailure ◄──────────────────────────────────────────┘
   ▼
HomePage
   ├── ActivityDetectorWidget (quieto/caminando/corriendo + voz, alerta de caída)
   ├── StepCounterWidget  (pasos, actividad, calorías)
   └── RouteMapWidget     (ruta dibujada, distancia, tiempo, velocidad, calorías)
```

1. **Login**: la app abre una pantalla con degradado morado y el botón *Autenticar con Huella*. Al pulsarlo, se comprueba si el dispositivo admite biometría fuerte y se muestra el diálogo nativo de huella.
2. Si la autenticación tiene éxito, `AuthWrapper` cambia a la **HomePage**. Si falla, aparece un `SnackBar` rojo con el motivo.
3. En la **HomePage** hay tres tarjetas independientes, y cada una tiene su propio botón *Iniciar / Detener*.

---

## 2. Estructura del proyecto

El código sigue una organización **por features** con capas inspiradas en *Clean Architecture* (data / domain / presentation):

```
lib/
├── main.dart                         # App, AuthWrapper (login ↔ home) y HomePage
├── core/
│   └── platform/
│       └── platform_channels.dart    # Nombres de los canales centralizados
└── features/
    ├── activity/                     # RETO: detector con plugins (ver RETO.md)
    │   ├── data/datasources/         # sensors_plus, flutter_tts, permisos
    │   ├── domain/                   # clasificador, debounce, detector de caídas
    │   └── presentation/             # Cubit, tarjeta y diálogo de caída
    ├── auth/
    │   ├── data/datasources/
    │   │   ├── biometric_datasource.dart      # MethodChannel de biometría
    │   │   └── accelerometer_datasource.dart  # EventChannel del acelerómetro (*)
    │   ├── domain/
    │   │   ├── entities/auth_result.dart
    │   │   ├── entities/step_data.dart        # Entidad de pasos (*)
    │   │   └── usecases/authenticate_user.dart
    │   └── presentation/
    │       ├── bloc/auth_bloc.dart            # Eventos, estados y BLoC
    │       └── pages/login_page.dart
    ├── steps/
    │   └── presentation/widgets/step_counter_widget.dart
    └── tracking/
        ├── data/datasources/gps_datasource.dart
        ├── domain/entities/location_point.dart   # LocationPoint + Route
        └── presentation/widgets/route_map_widget.dart

android/app/src/main/kotlin/com/tuinstituto/fitness_tracker/MainActivity.kt
                                      # Lado nativo de los 3 canales
test/widget_test.dart                 # Prueba de widget de la pantalla de login
test/activity/                        # Pruebas del detector del reto
```

(*) El datasource del acelerómetro y la entidad `StepData` están dentro de `features/auth`, aunque pertenecen a la funcionalidad de pasos (`features/steps`). Ver [Observaciones](#7-observaciones-y-posibles-mejoras).

---

## 3. Platform Channels en detalle

Los nombres de canal se definen en [lib/core/platform/platform_channels.dart](lib/core/platform/platform_channels.dart) y **deben coincidir exactamente** con los de `MainActivity.kt`:

| Constante Dart | Nombre del canal | Uso |
|---|---|---|
| `PlatformChannels.biometric` | `com.tuinstituto.fitness/biometric` | MethodChannel |
| `PlatformChannels.accelerometer` | `com.tuinstituto.fitness/accelerometer` | EventChannel (stream de pasos) |
| — | `com.tuinstituto.fitness/accelerometer/control` | MethodChannel (`start`, `stop`, `reset`) |
| `PlatformChannels.gps` | `com.tuinstituto.fitness/gps` | MethodChannel |
| — | `com.tuinstituto.fitness/gps/stream` | EventChannel (stream de ubicaciones) |

### MethodChannel y EventChannel

- **MethodChannel**: funciona como petición y respuesta. Dart llama a `invokeMethod('nombre')` y Kotlin contesta con `result.success(...)`, `result.error(...)` o `result.notImplemented()`.
- **EventChannel**: es un flujo continuo de datos. Dart se suscribe con `receiveBroadcastStream()`, y Kotlin recibe `onListen` (para encender el sensor) y `onCancel` (para apagarlo) y envía datos con `events.success(...)`.

### 3.1 Biometría

**Dart**: [biometric_datasource.dart](lib/features/auth/data/datasources/biometric_datasource.dart)

| Método | Respuesta de Android |
|---|---|
| `checkBiometricSupport` | `true` si `BiometricManager.canAuthenticate(BIOMETRIC_STRONG) == BIOMETRIC_SUCCESS` |
| `authenticate` | Muestra `BiometricPrompt` y responde `true` (éxito) o `false` (error o cancelación) |

- `MainActivity` extiende **`FlutterFragmentActivity`**, porque `BiometricPrompt` lo exige.
- La respuesta de `authenticate` es asíncrona: el `MethodChannel.Result` se guarda en `pendingResult` y se resuelve en los callbacks del prompt.
- Un intento fallido (huella no reconocida) **no** cierra el diálogo, así que el usuario puede reintentar.

### 3.2 Acelerómetro y contador de pasos

**Dart**: [accelerometer_datasource.dart](lib/features/auth/data/datasources/accelerometer_datasource.dart) · **UI**: [step_counter_widget.dart](lib/features/steps/presentation/widgets/step_counter_widget.dart)

El algoritmo nativo (en `setupAccelerometerChannel`) hace lo siguiente:

1. Calcula la magnitud del vector de aceleración: `√(x² + y² + z²)`. En reposo vale unos 9,8 m/s², que es la gravedad.
2. **Detecta un paso** cuando la magnitud cruza el umbral de **12** de abajo hacia arriba.
3. Suaviza la señal con una **media móvil de 10 muestras** y clasifica la actividad:
   - `< 10,5` → `stationary` (quieto)
   - `< 13,5` → `walking` (caminando)
   - resto → `running` (corriendo)
4. Solo cambia de actividad cuando la nueva clasificación se repite **3 veces seguidas** (filtro de confianza).
5. Envía a Flutter un mapa cada **3 muestras** (`SENSOR_DELAY_GAME`):
   `{ stepCount, activityType, magnitude }`.

En Flutter, `StepData.fromMap` convierte el mapa en la entidad, y la UI muestra los pasos, un chip con la actividad y las **calorías estimadas = pasos × 0,04**.

Permisos: se solicita `ACTIVITY_RECOGNITION`, que es obligatorio, y `BODY_SENSORS`, que se pide pero no se exige porque en Android 16+ ya no se concede y el acelerómetro no lo necesita.

### 3.3 GPS y ruta

**Dart**: [gps_datasource.dart](lib/features/tracking/data/datasources/gps_datasource.dart) · **Entidades**: [location_point.dart](lib/features/tracking/domain/entities/location_point.dart) · **UI**: [route_map_widget.dart](lib/features/tracking/presentation/widgets/route_map_widget.dart)

| Método (MethodChannel) | Descripción |
|---|---|
| `isGpsEnabled` | Indica si el proveedor GPS está activo |
| `getCurrentLocation` | Devuelve la última ubicación conocida (GPS o red) |
| `requestPermissions` | Implementado en Kotlin, pero Dart no lo usa (usa `permission_handler`) |

El EventChannel `gps/stream` registra `requestLocationUpdates(GPS_PROVIDER, 1000 ms, 0 m)` y envía cada ubicación como `{ latitude, longitude, altitude, speed, accuracy, timestamp }`.

Lógica en Flutter:

- `LocationPoint.distanceTo` calcula la distancia entre dos puntos con la **fórmula de Haversine** (radio terrestre de 6 371 km).
- `RouteMapWidget` solo añade un punto si está a **≥ 2 m** del anterior, para filtrar el ruido del GPS.
- `Route` calcula:
  - **distancia total** (suma de tramos), en km
  - **duración** (desde `startTime` hasta `endTime` o el momento actual)
  - **velocidad media** = km / horas
  - **calorías estimadas** = km × 60
- `RoutePainter` (un `CustomPainter`) dibuja la ruta sin mapa de fondo. Escala las coordenadas a la caja de 200 px de alto, traza la línea en morado y marca el inicio en **verde** y el final en **rojo**.

---

## 4. Gestión de estado

- **Autenticación**: usa **BLoC** (`flutter_bloc`).
  - Evento: `AuthenticateRequested`
  - Estados: `AuthInitial` → `AuthLoading` → `AuthSuccess(result)` / `AuthFailure(message)`
  - `LoginPage` usa `BlocListener` para navegar o mostrar errores y `BlocBuilder` para mostrar el spinner de carga.
- **Detector de actividad (reto)**: usa un **Cubit** (`ActivityMonitorCubit`) con un solo estado inmutable (`ActivityMonitorState`). La tarjeta usa `BlocBuilder` para dibujarse y `BlocListener` para abrir el diálogo de caída.
- **Pasos y GPS**: usan `StatefulWidget` con `StreamSubscription` y `setState`. Cada widget crea su propio datasource.
- Las dependencias se crean a mano en `main.dart`: `BiometricDataSourceImpl` → `AuthenticateUser` → `AuthBloc`.

### 4.1 StatelessWidget y StatefulWidget

- Un **`StatelessWidget`** no guarda datos que cambien. Se redibuja solo cuando su padre le pasa datos nuevos o cuando un `BlocBuilder` le avisa de un estado nuevo.
- Un **`StatefulWidget`** tiene una clase `State` asociada que guarda datos mutables. Cada vez que llama a `setState()`, el widget se redibuja. También tiene ciclo de vida: `initState()` al crearse y `dispose()` al destruirse, para liberar timers y suscripciones.

#### StatelessWidget

| Widget | Archivo | Qué hace | Por qué no necesita estado propio |
|---|---|---|---|
| `FitnessApp` | [main.dart](lib/main.dart) | Raíz de la app: `MaterialApp`, tema y `BlocProvider` del `AuthBloc` | Su configuración es fija |
| `HomePage` | [main.dart](lib/main.dart) | Pantalla principal con las tres tarjetas | Solo organiza las tarjetas; cada una maneja su propio estado |
| `LoginPage` | [login_page.dart](lib/features/auth/presentation/pages/login_page.dart) | Pantalla de huella | El estado (cargando, éxito o error) vive en el `AuthBloc`. La página solo lo dibuja con `BlocBuilder` y reacciona con `BlocListener` |
| `ActivityDetectorWidget` | [activity_detector_widget.dart](lib/features/activity/presentation/widgets/activity_detector_widget.dart) | Crea el `ActivityMonitorCubit` con el sensor, la voz y los permisos reales mediante `BlocProvider` | Solo inyecta dependencias |
| `ActivityDetectorView` | [activity_detector_widget.dart](lib/features/activity/presentation/widgets/activity_detector_widget.dart) | Tarjeta del detector: estado actual, lecturas y calibración | Todo el estado está en el Cubit |
| `_Header` | [activity_detector_widget.dart](lib/features/activity/presentation/widgets/activity_detector_widget.dart) | Título y botón *Iniciar / Detener* | Recibe el estado y el Cubit como parámetros |
| `_LiveReadings` | [activity_detector_widget.dart](lib/features/activity/presentation/widgets/activity_detector_widget.dart) | Recuadro con la lectura instantánea, σ, magnitud e idioma de la voz | Recibe el estado como parámetro |
| `_Calibration` | [activity_detector_widget.dart](lib/features/activity/presentation/widgets/activity_detector_widget.dart) | Controles deslizantes de calibración y botón *Probar voz* | Los umbrales se guardan en el Cubit (`updateConfig`), no en el widget. El abrir y cerrar del panel lo gestiona internamente `ExpansionTile` |

#### StatefulWidget

| Widget | Clase `State` | Archivo | Qué datos guarda | Recursos que libera en `dispose()` |
|---|---|---|---|---|
| `AuthWrapper` | `_AuthWrapperState` | [main.dart](lib/main.dart) | `_isAuthenticated`: decide si se muestra `LoginPage` o `HomePage` | — |
| `StepCounterWidget` | `_StepCounterWidgetState` | [step_counter_widget.dart](lib/features/steps/presentation/widgets/step_counter_widget.dart) | `_currentData` (último `StepData`), `_isTracking` y `_subscription` | Cancela la suscripción al `EventChannel` del acelerómetro |
| `RouteMapWidget` | `_RouteMapWidgetState` | [route_map_widget.dart](lib/features/tracking/presentation/widgets/route_map_widget.dart) | `_route` (puntos de la ruta), `_isTracking`, `_statusMessage` y `_subscription` | Cancela la suscripción al stream del GPS |
| `FallAlertDialog` | `_FallAlertDialogState` | [fall_alert_dialog.dart](lib/features/activity/presentation/widgets/fall_alert_dialog.dart) | `_showReminder` (si ya se muestra el refuerzo) y `_reminderTimer` (cuenta de 15 s) | Cancela el `Timer`. Además, el `Timer` se crea en `initState()` |

#### Otras clases de la interfaz que no son widgets

- **`RoutePainter`** ([route_map_widget.dart](lib/features/tracking/presentation/widgets/route_map_widget.dart)) extiende **`CustomPainter`**: dibuja la ruta en un `Canvas` dentro de un `CustomPaint`.
- **`AuthBloc`** y **`ActivityMonitorCubit`** gestionan el estado, pero no son widgets: los widgets los leen con `BlocBuilder`, `BlocListener` y `context.read`.

#### Resumen

| Tipo | Cantidad | Widgets |
|---|---|---|
| `StatelessWidget` | 8 | `FitnessApp`, `HomePage`, `LoginPage`, `ActivityDetectorWidget`, `ActivityDetectorView`, `_Header`, `_LiveReadings`, `_Calibration` |
| `StatefulWidget` | 4 | `AuthWrapper`, `StepCounterWidget`, `RouteMapWidget`, `FallAlertDialog` |

La app sigue una regla práctica:
- **El estado de negocio va en BLoC/Cubit y los widgets son `StatelessWidget`.** Así se hace en el login y en el detector de actividad.
- **El estado local de la pantalla va en un `StatefulWidget`.** Así se hace con el temporizador del diálogo y el cambio entre login y home.

Las tarjetas de pasos y GPS son la excepción: guardan en un `StatefulWidget` datos que podrían ir en un BLoC (ver [Observaciones](#7-observaciones-y-posibles-mejoras)).

---

## 5. Dependencias

| Paquete | Versión | Uso |
|---|---|---|
| `material_ui` | ^1.1.0 | Widgets Material (desde Flutter 3.50 están en un paquete aparte) |
| `cupertino_icons` | ^1.0.8 | Iconos iOS |
| `flutter_bloc` | ^9.1.3 | Patrón BLoC |
| `equatable` | ^3.0.0 | Igualdad por valor en entidades, eventos y estados |
| `get_it` | ^9.3.0 | Inyección de dependencias (**declarada pero no usada**) |
| `permission_handler` | ^13.1.1 | Solicitud de permisos en tiempo de ejecución |
| `sensors_plus` | ^7.1.1 | Acelerómetro crudo para el detector de actividad y caídas (reto) |
| `flutter_tts` | ^4.2.5 | Avisos por voz en español (reto) |
| `flutter_lints` (dev) | ^6.0.0 | Reglas de análisis estático |

**Android** ([android/app/build.gradle.kts](android/app/build.gradle.kts)):
- `compileSdk = 37` (lo exige `permission_handler` 13)
- Java/Kotlin JVM 17
- `androidx.biometric:biometric:1.1.0`

**Permisos declarados** en [AndroidManifest.xml](android/app/src/main/AndroidManifest.xml):
`USE_BIOMETRIC`, `BODY_SENSORS`, `ACTIVITY_RECOGNITION`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `FOREGROUND_SERVICE`. Además, hay un bloque `<queries>` con `android.intent.action.TTS_SERVICE`, que `flutter_tts` necesita en Android 11+.

---

## 6. Cómo ejecutarlo

Requisitos: Flutter con Dart SDK ≥ 3.14 y un **dispositivo Android físico**. En el emulador no hay huella real (aunque se puede simular) y el acelerómetro y el GPS dan datos limitados.

```bash
flutter pub get
flutter run          # con el dispositivo Android conectado
flutter test         # ejecuta la prueba de la pantalla de login
```

Para probar la app:
1. Registra al menos una huella en los ajustes del teléfono antes de abrir la app.
2. Concede los permisos de **actividad física** y **ubicación** cuando la app los pida.
3. Activa el GPS y sal al exterior para que la ruta registre puntos.

---

## 7. Observaciones y posibles mejoras

- **Ubicación de archivos**: `accelerometer_datasource.dart` y `step_data.dart` deberían moverse a `features/steps/`.
- **`get_it` sin usar**: hay que usarlo para registrar los datasources y casos de uso, o eliminarlo de `pubspec.yaml`.
- **Ruta no reiniciable**: `RouteMapWidget` usa siempre el mismo objeto `Route`. Si se pulsa *Iniciar* tras *Detener*, se siguen añadiendo puntos a la ruta anterior, y el `startTime` es el momento en que se creó el widget, no el de pulsar *Iniciar*. Por eso la duración y la velocidad media salen incorrectas.
- **Tiempo que no avanza solo**: la duración en pantalla solo se actualiza cuando llega un punto nuevo. Un `Timer.periodic` la mantendría al día.
- **`requestPermissions` en Kotlin (GPS)**: responde antes de que el usuario acepte el diálogo. Como Dart usa `permission_handler`, ese método se puede eliminar.
- **Sin capa domain en pasos y GPS**: los widgets llaman directamente a los datasources. Se podrían añadir casos de uso y BLoCs, igual que en la autenticación.
- **Fórmulas de calorías fijas**: no tienen en cuenta el peso ni la edad del usuario.
- **Solo Android**: para iOS habría que implementar los mismos canales en `AppDelegate.swift` (LocalAuthentication, CoreMotion y CoreLocation).
- **Pruebas**: el detector del reto tiene pruebas unitarias y de widget en `test/activity/`. Para el resto de la app solo existe la prueba del login; se podrían añadir pruebas unitarias de `StepData.fromMap`, `LocationPoint.distanceTo`, `Route` y `AuthBloc`, con canales simulados (*mock*).
