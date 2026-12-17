import 'package:flutter/foundation.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_joystick/vrlizate_joystick.dart';
import 'package:vrlizate_retro/vrlizate_retro.dart';

/// Escenario 1: Inspeccionar los 4 perfiles de consola BYOR (NES, GB, GBC, GBA)
/// con sus resoluciones nativas, relación de aspecto y límite máximo de ROM.
void scenarioConsoleHardwareSpecs() {
  for (final sys in RetroConsoleSystem.values) {
    assert(sys.defaultWidth > 0 && sys.defaultHeight > 0);
    debugPrint(
      '[1] ${sys.displayName} (.${sys.fileExtension}): '
      '${sys.defaultWidth}×${sys.defaultHeight}, hombros=${sys.hasShoulders}',
    );
  }
}

/// Escenario 2: Mapear `RemoteControllerState` (2do teléfono o LinYuvo KS31)
/// al formato de 12 bits de consola (`NesInput`) con protección de arranque neutral.
void scenarioControllerToRetroBitmask() {
  final mapper = NesInput(requireInitialNeutral: true, enableShoulders: true);

  // Primero recibe un frame neutral para habilitar la entrada sin pulsaciones fantasma.
  mapper.update(RemoteControllerState(orientation: vm.Quaternion.identity()));
  mapper.update(
    RemoteControllerState(
      orientation: vm.Quaternion.identity(),
      stickX: 0.85,
      btnA: true,
      btnR: true,
    ),
  );

  assert((mapper.mask & NesButtons.a) != 0);
  assert((mapper.mask & NesButtons.right) != 0);
  assert((mapper.mask & NesButtons.r) != 0);
  debugPrint('[2] Máscara retro 12-bit generada: 0x${mapper.mask.toRadixString(16)}');
}

/// Escenario 3: Retención de pulsaciones rápidas entre frames y bloqueo de
/// direcciones opuestas simultáneas (`NesFrameButtons`).
void scenarioFrameButtonLatching() {
  final frameButtons = NesFrameButtons();
  // Aunque el jugador suelte A antes del siguiente tick de 60 Hz, no se pierde el salto.
  frameButtons.update(NesButtons.a | NesButtons.left | NesButtons.right);
  frameButtons.update(0);

  final consumed = frameButtons.frameMask;
  assert((consumed & NesButtons.a) != 0);
  assert((consumed & (NesButtons.left | NesButtons.right)) == 0);
  frameButtons.didRunFrame();
  assert(frameButtons.frameMask == 0);
  debugPrint('[3] Frame latch consumido: 0x${consumed.toRadixString(16)} -> limpio tras tick');
}

void main() {
  scenarioConsoleHardwareSpecs();
  scenarioControllerToRetroBitmask();
  scenarioFrameButtonLatching();
}
