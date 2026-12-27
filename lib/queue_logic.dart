import 'dart:math';

enum SabiRepeatMode { off, all, one }

/// Pure queue navigation logic (unit-tested). The player owns the track list;
/// this decides which index plays next.
class QueueLogic {
  /// Next index, or null when playback should stop.
  /// [auto] = true when the current track finished by itself.
  static int? nextIndex({
    required int current,
    required int length,
    required SabiRepeatMode repeat,
    required bool shuffle,
    bool auto = false,
    Random? random,
  }) {
    if (length <= 0) return null;
    if (auto && repeat == SabiRepeatMode.one) return current;
    if (shuffle && length > 1) {
      final r = random ?? Random();
      int n;
      do {
        n = r.nextInt(length);
      } while (n == current);
      return n;
    }
    if (current + 1 < length) return current + 1;
    if (repeat == SabiRepeatMode.all || (!auto && repeat == SabiRepeatMode.one)) {
      return 0;
    }
    return null;
  }

  static int? previousIndex({
    required int current,
    required int length,
    required SabiRepeatMode repeat,
  }) {
    if (length <= 0) return null;
    if (current > 0) return current - 1;
    if (repeat == SabiRepeatMode.all) return length - 1;
    return 0;
  }
}
