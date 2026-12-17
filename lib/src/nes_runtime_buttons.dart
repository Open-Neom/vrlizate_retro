/// Retains each newly pressed button until one console frame consumes it.
/// A press and release between ticks therefore produces one frame, while a
/// held button stays held without queuing repeated presses or growing memory.
class NesFrameButtons {
  int _held = 0;
  int _pending = 0;

  void update(int mask) {
    final next = mask & 0x0fff;
    _pending |= next & ~_held;
    _held = next;
  }

  int get frameMask {
    var mask = _held | _pending;
    // Match the native bridge: neither direction wins an opposing pair.
    if ((mask & 0x30) == 0x30) mask &= ~0x30;
    if ((mask & 0xc0) == 0xc0) mask &= ~0xc0;
    return mask;
  }

  /// Call only after the console has executed the frame with [frameMask].
  void didRunFrame() => _pending = 0;

  /// Pausing/disconnecting must discard both held and unconsumed presses.
  void clear() => _held = _pending = 0;
}
