import 'package:flutter/services.dart';

/// Finds the repeats of a held key where the system does not flag them. Not
/// part of the public API.
///
/// In LG's webOS TV 26 Simulator the browser sends a held key as more presses,
/// without a release in between. Flutter for the web then makes up the missing
/// release: it sends a [KeyUpEvent] with [KeyEvent.synthesized] set just before
/// each of them. A key that is really pressed again has a real release first.
///
/// Flutter also makes up a release if a real one was lost, for example with the
/// window's focus. So a press counts as held only if the last one was not long
/// ago. If no press was seen yet, the key was pressed before this was made, and
/// is taken to be held since.
class HeldKeys {
  /// Watches every key until [dispose].
  HeldKeys() {
    HardwareKeyboard.instance.addHandler(_watch);
  }

  /// The first repeat was seen up to 643 ms after the press.
  static const Duration _limit = Duration(seconds: 1);

  /// The last press or repeat.
  KeyEvent? _last;

  /// The key whose synthesized release was the last event, if it may be held.
  PhysicalKeyboardKey? _maybeHeld;

  /// The last press, if it is a repeat.
  KeyEvent? _repeat;

  /// Runs before the event goes to what has focus.
  bool _watch(KeyEvent event) {
    final KeyEvent? last = _last;
    final PhysicalKeyboardKey key = event.physicalKey;
    if (event is KeyUpEvent) {
      final bool maybeHeld =
          event.synthesized && (last == null || last.physicalKey == key);
      _maybeHeld = maybeHeld ? key : null;
      return false;
    }
    _repeat =
        event is KeyDownEvent &&
            _maybeHeld == key &&
            (last == null || event.timeStamp - last.timeStamp <= _limit)
        ? event
        : null;
    _maybeHeld = null;
    _last = event;
    return false;
  }

  /// Returns [event], or a [KeyRepeatEvent] in its place if it is a press that
  /// only repeats a held key.
  KeyEvent check(KeyEvent event) => identical(event, _repeat)
      ? KeyRepeatEvent(
          physicalKey: event.physicalKey,
          logicalKey: event.logicalKey,
          character: event.character,
          timeStamp: event.timeStamp,
          deviceType: event.deviceType,
        )
      : event;

  /// Stops watching.
  void dispose() => HardwareKeyboard.instance.removeHandler(_watch);
}
