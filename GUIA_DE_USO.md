# Guía de uso: Fitness Tracker

Esta guía explica cómo instalar la app, cómo usar cada pantalla y **cómo provocar cada alerta, mensaje y aviso de voz**. Al final hay un guion para hacer una demostración completa en unos 10 minutos.

---

## 1. Antes de empezar

**Necesitas:**
- Un **teléfono Android físico** con lector de huella. En el emulador se puede, pero el acelerómetro y las caídas son difíciles de simular (ver [§9](#9-uso-en-el-emulador)).
- Al menos **una huella registrada** en *Ajustes → Seguridad → Huella digital*.
- El **volumen multimedia** subido: los avisos de voz salen por ese canal, no por el del timbre.
- Un **motor de texto a voz con español**. Normalmente viene instalado *Servicios de voz de Google*; si no, ver [§10](#10-solución-de-problemas).

**Instalar la app:**

```bash
flutter pub get
flutter run                 # con el teléfono conectado por USB y la depuración USB activa
```

También puedes instalar el APK ya compilado:

```bash
adb install build/app/outputs/flutter-apk/app-debug.apk
```

---

## 2. Pantalla de inicio de sesión (huella)

Al abrir la app aparece una pantalla morada con el título **Fitness Tracker** y el botón **Autenticar con Huella**.

1. Pulsa **Autenticar con Huella**.
2. Aparece el diálogo del sistema **"Autenticación Biométrica"** con el texto *"Usa tu huella dactilar · Coloca tu dedo en el sensor"*.
3. Apoya un dedo registrado y la app pasa a la pantalla principal.

### Cómo mostrar cada resultado

| Qué quieres mostrar | Cómo provocarlo | Qué aparece |
|---|---|---|
| Inicio de sesión correcto | Usa un dedo registrado | Se abre la pantalla principal |
| Huella no reconocida | Usa un dedo **no** registrado | El diálogo del sistema indica que no reconoce la huella y **sigue abierto** para reintentar |
| Cancelación | Pulsa **Cancelar** en el diálogo | Barra roja abajo: **"Autenticación fallida"** |
| Dispositivo sin biometría | Borra todas las huellas en Ajustes y vuelve a intentar | Barra roja: **"Biometría no disponible"** |
| Bloqueo por demasiados intentos | Falla la huella 5 veces seguidas | El sistema bloquea el sensor temporalmente y aparece la barra roja **"Autenticación fallida"** |
| Carga | Justo al pulsar el botón | Un círculo de carga blanco ocupa el lugar del botón |

---

## 3. Pantalla principal

Tiene tres tarjetas, de arriba abajo. Cada una funciona por separado con su propio botón **Iniciar / Detener**: el botón verde arranca y el rojo detiene.

1. **Detector de Actividad**: quieto, caminando o corriendo, con aviso por voz y alerta de caídas.
2. **Contador de Pasos**: pasos, tipo de actividad y calorías.
3. **Ruta GPS**: dibujo del recorrido, distancia, tiempo, velocidad y calorías.

> Puedes tener las tres activas a la vez.

---

## 4. Detector de Actividad (aviso por voz y caídas)

### 4.1 Iniciar

1. Pulsa **Iniciar** en la tarjeta *Detector de Actividad*.
2. La primera vez, Android pide el permiso **"Actividad física"**. Pulsa **Permitir**.
3. El estado cambia a **"Detectando actividad..."** (en verde).
4. Unos **1,5 segundos** después, la voz anuncia tu estado actual, por ejemplo *"Estás quieto"*.

Mientras está activo, la tarjeta muestra:
- Un **icono grande y el estado confirmado**: Quieto, Caminando o Corriendo. Es lo último que anunció la voz.
- Un recuadro gris con valores en vivo:
  - **Lectura instantánea**: lo que detecta el sensor en este momento, sin filtrar.
  - **Variación (σ)**: cuánto se mueve el teléfono. Sirve para calibrar.
  - **Magnitud |a|**: la aceleración total. En reposo ronda 9,8 m/s².
  - **Voz**: el idioma de voz elegido, por ejemplo `es-ES`.

### 4.2 Cómo mostrar cada aviso de voz

Lleva el teléfono en la mano o en el bolsillo del pantalón y mantén cada actividad **al menos 3 segundos**.

| Para escuchar… | Haz esto |
|---|---|
| **"Estás quieto"** | Inicia el detector con el teléfono sobre la mesa (es el primer anuncio) |
| **"Estás caminando"** | Inicia el detector y empieza a caminar enseguida |
| **"Comenzaste a caminar"** | Desde quieto, camina a paso normal |
| **"Comenzaste a correr"** | Desde quieto, sal corriendo o trota en el sitio con energía |
| **"Estás corriendo"** | Desde caminando, acelera a trote o carrera |
| **"Cambiaste a caminata"** | Desde corriendo, baja a paso normal |
| **"Te has detenido"** | Desde caminando o corriendo, quédate quieto |

**Cómo mostrar que no hay avisos falsos (debounce):**
- **Agita el teléfono menos de 1 segundo** y vuelve a dejarlo quieto. La *lectura instantánea* cambia, pero la voz **no dice nada** y el estado grande no cambia.
- **Quédate caminando un rato**: la voz anuncia el estado una sola vez y **no lo repite**.
- **Camina, detente 1 segundo y sigue caminando**: no hay aviso, porque la pausa no llega a 1,5 s.

### 4.3 Cómo mostrar la alerta de caída

> ⚠️ **No te tires al suelo.** Simula la caída con el teléfono sobre una superficie blanda (cama, sofá, cojín grueso). El detector tiene que estar **iniciado**.

**Paso a paso:**
1. Con el detector activo, sujeta el teléfono a unos **60–100 cm** sobre una cama o un cojín.
2. **Suéltalo** para que caiga libremente. No lo lances con fuerza hacia abajo.
3. **Déjalo quieto** donde cayó durante unos 2 segundos.
4. Unos **1,5 s** después del golpe:
   - El estado cambia a **"Posible caída detectada"**.
   - La voz dice: *"Detectamos una posible caída. ¿Estás bien?"*.
   - Aparece el diálogo **"¿Estás bien?"** con un icono de advertencia naranja y el texto *"Detectamos un movimiento brusco que parece una caída."*

**Mensaje de refuerzo a los 15 segundos:**
5. **No toques nada** durante 15 segundos.
6. Aparece un **recuadro rojo**: *"No hemos recibido tu respuesta. Por favor, confirma que estás bien tocando uno de los botones."*
7. La voz insiste: *"No recibimos respuesta. Por favor, confirma si estás bien."*

**Responder:**

| Botón | Qué dice la voz |
|---|---|
| **Estoy bien** | *"Me alegra que estés bien"* |
| **Necesito ayuda** | *"Mantén la calma. Pide ayuda a alguien cercano."* |

**Detalles útiles para la demostración:**
- El diálogo **no se cierra** tocando fuera ni con el botón *atrás*: hay que elegir un botón.
- Mientras el diálogo está abierto, la voz **no anuncia** cambios de actividad.
- Después de una caída hay **10 segundos** en los que no se detecta otra. Espera ese tiempo antes de repetir la prueba.

**Cómo mostrar que no hay falsas alarmas:**

| Prueba | Resultado esperado |
|---|---|
| Golpear el teléfono contra la mesa (sin dejarlo caer) | Sin alerta: no hubo caída libre |
| Lanzarlo un poco hacia arriba y atraparlo | Sin alerta: no hubo impacto |
| Correr o saltar con el teléfono en el bolsillo | Sin alerta: después del impacto sigue habiendo mucho movimiento |
| Dejarlo caer desde muy poca altura (10–20 cm) | Sin alerta: impacto demasiado débil |

**Si la caída no se detecta:** depende del teléfono y de lo blanda que sea la superficie. Una cama muy blanda amortigua demasiado el golpe. Prueba con un cojín más firme, suéltalo desde algo más alto o baja el **umbral de impacto** a 18–20 m/s² en la calibración ([§4.5](#45-calibración-del-sensor)).

### 4.4 Probar la voz

Abre **Calibración del sensor** y pulsa **Probar voz**. Debe sonar en español: *"Hola, así sonarán los avisos de actividad"*. Úsalo antes de la demostración para comprobar volumen e idioma.

### 4.5 Calibración del sensor

Cada teléfono tiene un acelerómetro distinto. Si el detector se equivoca, despliega **Calibración del sensor**:

| Control | Qué ajusta | Valor por defecto |
|---|---|---|
| Quieto → caminando | Variación (σ) mínima para considerar que caminas | 1,0 |
| Caminando → corriendo | Variación (σ) mínima para considerar que corres | 5,0 |
| Umbral de impacto (caída) | Golpe mínimo para contar como caída | 25 m/s² (≈ 2,5 g) |

**Procedimiento rápido:**
1. Inicia el detector y mira la **Variación (σ)** del recuadro gris.
2. Quédate quieto 10 s y anota el valor (suele estar en 0,1–0,5).
3. Camina 10 s y anota el valor (suele estar en 1,5–4).
4. Corre o trota 10 s y anota el valor (suele superar 5).
5. Pon cada control **a medio camino** entre los valores observados.

> Los ajustes se pierden al cerrar la app.

### 4.6 Mensajes de estado de la tarjeta

| Mensaje | Cuándo aparece |
|---|---|
| **Presiona Iniciar** | Al entrar, antes de iniciar |
| **Solicitando permisos...** | Mientras se muestra el diálogo de permiso |
| **Permiso de actividad física denegado. Actívalo en Ajustes.** | Si pulsas *No permitir* en el diálogo de permiso |
| **Detectando actividad...** | El detector está funcionando |
| **Posible caída detectada** | Se detectó una caída (junto con el diálogo) |
| **Detector detenido** | Pulsaste *Detener* |
| **Error del sensor: …** | El acelerómetro falló (poco habitual) |

**Para mostrar el mensaje de permiso denegado:** pulsa *No permitir* en el diálogo. Si ya lo habías concedido, quítalo en *Ajustes → Apps → Fitness Tracker → Permisos → Actividad física → No permitir* y vuelve a pulsar **Iniciar**. Para volver a concederlo, usa esa misma ruta y elige *Permitir*. Si Android ya no muestra el diálogo, es porque lo denegaste dos veces y solo se puede cambiar desde Ajustes.

---

## 5. Contador de Pasos

1. Pulsa **Iniciar** en la tarjeta *Contador de Pasos*.
2. Concede el permiso **"Actividad física"** si Android lo pide.
3. Camina: el número grande cuenta los pasos, el chip azul muestra la actividad (**Quieto / Caminando / Corriendo**, o **Detectando...** al principio) y el chip naranja las **calorías** (0,04 por paso).
4. Pulsa **Detener** para pausar. Al volver a pulsar **Iniciar**, el contador empieza de cero.

| Alerta | Cómo provocarla |
|---|---|
| Barra roja **"Permisos de sensores denegados"** | Deniega el permiso de *Actividad física* (en el diálogo o desde Ajustes) y pulsa *Iniciar* |

---

## 6. Ruta GPS

1. Sal al exterior: dentro de un edificio el GPS casi no recibe señal.
2. Activa la **ubicación** del teléfono.
3. Pulsa **Iniciar** en la tarjeta *Ruta GPS* y concede el permiso de **ubicación**.
4. Camina. En el recuadro se dibuja la ruta: el punto **verde** marca el inicio, la línea morada el recorrido y el punto **rojo** tu posición actual. Solo se añaden puntos cuando te has movido al menos 2 metros.
5. Abajo se ven la **distancia**, el **tiempo**, la **velocidad media** y las **calorías**.
6. Pulsa **Detener** para terminar la ruta.

| Mensaje | Cómo provocarlo |
|---|---|
| **Presiona Iniciar** | Estado inicial |
| **Sin datos de ruta** (en el recuadro) | Antes de recibir el primer punto GPS |
| **Permisos denegados** | Deniega el permiso de ubicación y pulsa *Iniciar* |
| **Activa el GPS** | Desactiva la ubicación del teléfono y pulsa *Iniciar* |
| **Tracking - N puntos** | Ruta en curso: N es el número de puntos registrados |
| **Ruta finalizada** | Pulsa *Detener* |
| **Error: …** | Fallo del GPS durante la ruta (poco habitual) |

> **Ten en cuenta:** si pulsas *Iniciar* otra vez después de *Detener*, los puntos se añaden a la ruta anterior y el tiempo cuenta desde que se abrió la pantalla. Para empezar una ruta limpia, **cierra y vuelve a abrir la app**. Además, el tiempo en pantalla solo se actualiza cuando llega un punto nuevo.

---

## 7. Resumen: todas las alertas y avisos

| # | Alerta / aviso | Tipo | Dónde | Cómo provocarla |
|---|---|---|---|---|
| 1 | Diálogo *Autenticación Biométrica* | Diálogo del sistema | Login | Pulsar *Autenticar con Huella* |
| 2 | *Autenticación fallida* | Barra roja | Login | Cancelar el diálogo de huella |
| 3 | *Biometría no disponible* | Barra roja | Login | Teléfono sin huellas registradas |
| 4 | Permiso *Actividad física* | Diálogo del sistema | Detector / Pasos | Primer *Iniciar* |
| 5 | *Permiso de actividad física denegado…* | Texto en la tarjeta | Detector | Denegar el permiso |
| 6 | *Permisos de sensores denegados* | Barra roja | Pasos | Denegar el permiso |
| 7 | Avisos de actividad (*Estás corriendo*, etc.) | Voz | Detector | Cambiar de actividad durante más de 1,5 s |
| 8 | Diálogo *¿Estás bien?* | Diálogo + voz | Detector | Dejar caer el teléfono sobre una cama |
| 9 | Recuadro rojo de refuerzo | Diálogo + voz | Detector | No responder al diálogo durante 15 s |
| 10 | *Me alegra que estés bien* / *Mantén la calma…* | Voz | Detector | Responder al diálogo de caída |
| 11 | *Hola, así sonarán…* | Voz | Detector | *Calibración → Probar voz* |
| 12 | Permiso de ubicación | Diálogo del sistema | GPS | Primer *Iniciar* en la ruta |
| 13 | *Permisos denegados* | Texto en la tarjeta | GPS | Denegar la ubicación |
| 14 | *Activa el GPS* | Texto en la tarjeta | GPS | Ubicación del teléfono apagada |

---

## 8. Guion de demostración (unos 10 minutos)

**Preparación:** sube el volumen multimedia, ten una huella registrada y un cojín o cama a mano, y desinstala la app o revoca sus permisos si quieres mostrar los diálogos de permiso desde cero.

1. **Login** (1 min)
   - Pulsa *Autenticar con Huella* y luego *Cancelar*: aparece **"Autenticación fallida"**.
   - Vuelve a intentarlo con la huella correcta y entra a la pantalla principal.
2. **Voz** (30 s)
   - Abre *Calibración del sensor* y pulsa **Probar voz**.
3. **Permisos** (1 min)
   - En el *Detector de Actividad*, pulsa *Iniciar* y luego **No permitir**: aparece el mensaje de permiso denegado.
   - Concede el permiso desde *Ajustes → Apps → Fitness Tracker → Permisos*, vuelve y pulsa *Iniciar*.
4. **Actividad por voz** (3 min)
   - Con el teléfono quieto, se oye *"Estás quieto"*.
   - Camina, y se oye *"Comenzaste a caminar"*.
   - Trota, y se oye *"Estás corriendo"*.
   - Baja el ritmo, y se oye *"Cambiaste a caminata"*.
   - Detente, y se oye *"Te has detenido"*.
   - **Debounce:** agita el teléfono medio segundo y muestra que no habla, aunque la *lectura instantánea* cambie.
5. **Caída** (2 min)
   - Deja caer el teléfono sobre el cojín: aparece el diálogo *"¿Estás bien?"* y se oye la voz.
   - **Espera 15 s** sin tocar nada: aparece el recuadro rojo y la voz insiste.
   - Pulsa *Estoy bien*.
   - **Falso positivo:** golpea el teléfono contra la mesa y muestra que no aparece ninguna alerta.
6. **Calibración** (1 min)
   - Muestra la variación (σ) en vivo mientras caminas y explica que los umbrales se ajustan para cada teléfono.
7. **Contador de pasos y GPS** (1–2 min, opcional)
   - Inicia el contador y da unos pasos.
   - Si estás al aire libre, inicia la ruta GPS y camina unos metros.

---

## 9. Uso en el emulador

Sirve para revisar las pantallas y los mensajes, pero no para probar bien los sensores.

- **Huella:** registra una huella en *Ajustes* del emulador. Para "tocar el sensor", abre los controles extendidos del emulador (botón **⋯**), entra en **Fingerprint** y pulsa **Touch sensor**.
- **Acelerómetro:** en **⋯ → Virtual sensors** puedes girar el dispositivo, pero no se pueden simular de forma realista una caminata ni una caída.
- **GPS:** en **⋯ → Location** puedes fijar un punto o reproducir una ruta.

---

## 10. Solución de problemas

| Problema | Solución |
|---|---|
| **No se oye la voz** | Sube el volumen **multimedia**. Pulsa *Probar voz*. Revisa *Ajustes → Sistema → Idiomas → Salida de texto a voz*: el motor debe ser *Servicios de voz de Google* y tener descargado el idioma **Español** |
| **La voz habla en inglés** | Descarga los datos de voz en español en los ajustes de texto a voz y reinicia la app. La tarjeta muestra qué idioma eligió |
| **El detector no reconoce que corro** | Baja el control *Caminando → corriendo* según la σ que veas al correr |
| **Dice "caminando" estando quieto** | Sube el control *Quieto → caminando* |
| **No detecta la caída** | Usa una superficie menos blanda, suelta el teléfono desde más alto o baja el *umbral de impacto* |
| **Detecta caídas que no ocurrieron** | Sube el *umbral de impacto* |
| **El diálogo de permiso ya no aparece** | Lo denegaste dos veces: concédelo en *Ajustes → Apps → Fitness Tracker → Permisos* |
| **"Biometría no disponible"** teniendo huella | La app exige biometría fuerte (huella). El reconocimiento facial de algunos teléfonos no cuenta |
| **La ruta GPS no avanza** | Sal al exterior, espera unos segundos a que el GPS fije la posición y camina más de 2 m |
