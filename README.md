# vrlizate_retro

![Arquitectura de vrlizate_retro](doc/overview.png)

Primitivas de sala **Retro Multi-Consola BYOR** (*Bring Your Own ROM*: **NES, GB, GBC y GBA**), mapeador universal de mandos VR de 12 bits, almacén de partidas SRAM y motor determinista de plataformas **2.5D/3D** para niveles `.vrlz` (`vrlizate.retro2d.v1`) dentro del **VRlizate SDK** (`v1.0.0`).

> Versión actual: **1.0.0**. Consulta [CHANGELOG.md](CHANGELOG.md). **No incluye ROMs con derechos de autor:** sigue estrictamente el modelo **BYOR** (el usuario importa sus propios archivos legales o niveles homebrew/open-source `.vrlz`).

---

## ¿Qué resuelve y cuándo usarlo?

- **Perfiles de consolas clásicas listos (`RetroConsoleSystem`):** define resoluciones nativas, relación de aspecto, soporte de botones L/R (`hasShoulders`), prefijos ABI y límites máximos de archivo para `NES`, `GB`, `GBC` y `GBA`.
- **Entrada segura de 12 bits (`NesInput` + `NesFrameButtons`):** traduce `RemoteControllerState` (2do smartphone, LinYuvo KS31, PS5, Xbox) a bits libretro exigiendo arranque en estado neutral, reteniendo toques rápidos entre ticks y bloqueando direcciones opuestas (`izq + der`).
- **Biblioteca BYOR y persistencia de sesiones (`RetroRomLibrary`, `NesSessionStore`):** gestiona catálogos locales de ROMs del usuario y checkpoints de batería SRAM por hash SHA-256.
- **Motor 2.5D/3D propio para juegos `.vrlz` (`RetroGame` + `RetroWorld`):** simulación física determinista a 120 Hz (coyote time, jump buffer, enemigos, jefes, gemas y checkpoints) + renderizador estereoscópico sobre `flutter_scene`.

---

## Instalación

```yaml
dependencies:
  vrlizate_retro: ^1.0.0
```

---

## Ejemplos de implementación

Consulta los 3 escenarios verificables en [example/vrlizate_retro_example.dart](example/vrlizate_retro_example.dart).

### 1. Inspeccionar perfiles de hardware BYOR (`RetroConsoleSystem`)

```dart
import 'package:vrlizate_retro/vrlizate_retro.dart';

for (final sys in RetroConsoleSystem.values) {
  print('${sys.displayName}: ${sys.defaultWidth}×${sys.defaultHeight} (.${sys.fileExtension})');
}
```

### 2. Mapear mando VR (`RemoteControllerState`) a joypad de 12 bits

```dart
final mapper = NesInput(requireInitialNeutral: true, enableShoulders: true);
final backPressed = mapper.update(controllerState);
final joypadBits = mapper.mask; // NesButtons.a, .b, .left, .right, .l, .r...
```

### 3. Ejecutar un nivel `.vrlz` 2.5D con simulación determinista a 120 Hz (`RetroGame`)

```dart
final game = RetroGame(retroLevel);
game.step(1 / 60, joypadBits);
// Monta RetroWorld(scene, game) para verlo en estéreo 3D con Flutter GPU
```

---

## API principal

| Clase | Responsabilidad |
| --- | --- |
| `RetroConsoleSystem` | Especificaciones de hardware y validación BYOR para NES, GB, GBC y GBA. |
| `RetroRomLibrary` & `NesSessionStore` | Biblioteca local BYOR y persistencia SRAM/save-states indexada por SHA-256. |
| `NesInput`, `NesButtons` & `NesFrameButtons` | Mapeo de mandos VR a 12 bits con retención de pulsaciones y guardia D-pad. |
| `NesDeviceReadiness` | Verificación de disponibilidad de núcleos nativos antes de lanzar una sala. |
| `RetroGame` & `RetroWorld` | Simulación determinista a 120 Hz + constructor 3D estereoscópico `flutter_scene`. |

---

## Verificación

```sh
flutter pub get
flutter analyze
flutter test
```

## Licencia

Apache License 2.0 — consulta [LICENSE](LICENSE).
