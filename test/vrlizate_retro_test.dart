import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_joystick/vrlizate_joystick.dart';
import 'package:vrlizate_retro/vrlizate_retro.dart';

void main() {
  test('RetroConsoleSystem exposes NES, GB, GBC, and GBA hardware specs', () {
    expect(RetroConsoleSystem.values.length, 4);
    expect(RetroConsoleSystem.nes.hasShoulders, isFalse);
    expect(RetroConsoleSystem.gba.hasShoulders, isTrue);
    expect(RetroConsoleSystem.nes.defaultWidth, 256);
    expect(RetroConsoleSystem.gba.defaultWidth, 240);
  });

  test('NesInput enforces initial neutral and maps sticks + buttons cleanly', () {
    final input = NesInput(requireInitialNeutral: true, enableShoulders: true);

    // Non-neutral initial state is ignored until neutral is seen
    input.update(
      RemoteControllerState(orientation: vm.Quaternion.identity(), btnA: true),
    );
    expect(input.mask, 0);

    // Neutral arms the mapper
    input.update(RemoteControllerState(orientation: vm.Quaternion.identity()));
    input.update(
      RemoteControllerState(
        orientation: vm.Quaternion.identity(),
        btnA: true,
        stickX: 0.9,
        btnL: true,
      ),
    );
    expect(input.mask & NesButtons.a, isNonZero);
    expect(input.mask & NesButtons.right, isNonZero);
    expect(input.mask & NesButtons.l, isNonZero);
  });

  test('NesFrameButtons latches quick taps and blocks opposing D-pad pairs', () {
    final latch = NesFrameButtons();
    latch.update(NesButtons.a | NesButtons.left | NesButtons.right);
    latch.update(0); // Released before console frame ticked

    final mask = latch.frameMask;
    expect(mask & NesButtons.a, isNonZero);
    expect(mask & (NesButtons.left | NesButtons.right), 0);

    latch.didRunFrame();
    expect(latch.frameMask, 0);
  });
}
