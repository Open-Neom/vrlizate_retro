import 'package:vrlizate_joystick/vrlizate_joystick.dart';

/// Bridge joypad bits (12-bit unified libretro layout).
/// In the NES phone layout the visible B key sends wire X; the separate Home
/// key sends platform B. GBA enables L/R shoulder buttons on bits 8 and 9.
abstract final class NesButtons {
  static const a = 1, b = 2, select = 4, start = 8;
  static const up = 16, down = 32, left = 64, right = 128;
  static const l = 256, r = 512, x = 1024, y = 2048;
  static const maskAll = 0x0fff;
}

class NesInput {
  NesInput({bool requireInitialNeutral = true, this.enableShoulders = false})
    : _neutral = requireInitialNeutral;
  bool _neutral;
  bool _backDown = false;
  bool enableShoulders;
  int mask = 0;

  /// A single platform Back edge; held console keys remain represented by [mask].
  bool update(RemoteControllerState state) {
    if (state.isNeutralized) {
      release();
      return false;
    }
    final back = state.btnB || state.isActionPressed;
    final horiz = state.dpadX.abs() > state.stickX.abs()
        ? state.dpadX
        : state.stickX;
    final vert = state.dpadY.abs() > state.stickY.abs()
        ? state.dpadY
        : state.stickY;
    final next = enableShoulders
        ? ((state.btnA || state.isTriggerPressed ? NesButtons.a : 0) |
            (state.btnX ? NesButtons.b : 0) |
            (state.btnY || state.btnGrip || state.btnZR
                ? NesButtons.start
                : 0) |
            (state.btnZL ? NesButtons.select : 0) |
            (state.btnL ? NesButtons.l : 0) |
            (state.btnR ? NesButtons.r : 0) |
            (horiz < -.35
                ? NesButtons.left
                : horiz > .35
                ? NesButtons.right
                : 0) |
            (vert > .35
                ? NesButtons.up
                : vert < -.35
                ? NesButtons.down
                : 0))
        : ((state.btnA || state.btnR || state.isTriggerPressed
                ? NesButtons.a
                : 0) |
            (state.btnX ? NesButtons.b : 0) |
            (state.btnY || state.btnGrip ? NesButtons.start : 0) |
            (state.btnL ? NesButtons.select : 0) |
            (horiz < -.35
                ? NesButtons.left
                : horiz > .35
                ? NesButtons.right
                : 0) |
            (vert > .35
                ? NesButtons.up
                : vert < -.35
                ? NesButtons.down
                : 0));
    if (_neutral) {
      if (next != 0 || back) return false;
      _neutral = false;
    }
    mask = back ? 0 : next;
    final edge = back && !_backDown;
    _backDown = back;
    return edge;
  }

  void release() {
    mask = 0;
    _neutral = true;
    _backDown = false;
  }
}
