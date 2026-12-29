import 'dart:async';

import 'package:astraplay/astraplay.dart';
import 'package:astraplay/src/look/player_icon.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A player that records the seeks it gets.
base class Player extends TvPlaybackHandle with ChangeNotifier {
  @override
  bool isPlaying = true;
  @override
  Duration position = const Duration(seconds: 30);
  @override
  Duration duration = const Duration(minutes: 2);
  final List<int> seeks = <int>[];

  /// When set, a seek ends with it and does not move the position itself.
  Completer<void>? slow;

  /// Playback reaches [seconds].
  void at(int seconds) {
    position = Duration(seconds: seconds);
    notifyListeners();
  }

  @override
  Future<void> play() async {
    isPlaying = true;
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
    notifyListeners();
  }

  @override
  Future<void> seekTo(Duration p) async {
    seeks.add(p.inSeconds);
    if (slow != null) return slow!.future;
    position = p;
    notifyListeners();
  }
}

/// A player whose calls are declared to return a bool, and fail.
base class FailingBoolPlayer extends Player {
  @override
  Future<bool> play() => Future<bool>.error(StateError('play'));

  @override
  Future<bool> pause() => Future<bool>.error(StateError('pause'));

  @override
  Future<bool> seekTo(Duration p) => Future<bool>.error(StateError('seek'));
}

const Key bar = ValueKey<String>('tv-controls-bar');

/// The name of the node that gets the keys.
String? focusName() => FocusManager.instance.primaryFocus?.debugLabel;

Future<void> press(WidgetTester t, LogicalKeyboardKey key) async {
  await t.sendKeyEvent(key);
  await t.pump();
  await t.pump();
}

/// Waits until an overlay that has just come uses OK.
Future<void> settle(WidgetTester t) => t.pump(const Duration(seconds: 1));

/// [settle]s and presses OK.
Future<void> pressOk(WidgetTester t) async {
  await settle(t);
  await press(t, LogicalKeyboardKey.select);
}

/// Shows the bar with Down, and opens the menu with a second press.
Future<void> openMenu(WidgetTester t) async {
  await press(t, LogicalKeyboardKey.arrowDown);
  await press(t, LogicalKeyboardKey.arrowDown);
}

/// Sends keys with real times and [KeyEvent.synthesized], which [WidgetTester]
/// cannot do.
class Remote {
  Remote(this.t);

  final WidgetTester t;
  Duration _now = Duration.zero;

  static final Map<LogicalKeyboardKey, PhysicalKeyboardKey> _physical =
      <LogicalKeyboardKey, PhysicalKeyboardKey>{
        LogicalKeyboardKey.arrowUp: PhysicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowDown: PhysicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowRight: PhysicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.select: PhysicalKeyboardKey.select,
        LogicalKeyboardKey.enter: PhysicalKeyboardKey.enter,
        LogicalKeyboardKey.escape: PhysicalKeyboardKey.escape,
      };

  Future<void> wait(int milliseconds) async {
    _now += Duration(milliseconds: milliseconds);
    await t.pump(Duration(milliseconds: milliseconds));
  }

  Future<void> _send(KeyEvent event) async {
    // The two steps of the framework for each event of the engine.
    HardwareKeyboard.instance.handleKeyEvent(event);
    // ignore: deprecated_member_use
    ServicesBinding.instance.keyEventManager.keyMessageHandler!(
      // ignore: deprecated_member_use
      KeyMessage(<KeyEvent>[event], null),
    );
    await t.pump();
    await t.pump();
  }

  Future<void> down(LogicalKeyboardKey key) => _send(
    KeyDownEvent(
      physicalKey: _physical[key]!,
      logicalKey: key,
      timeStamp: _now,
    ),
  );

  Future<void> up(LogicalKeyboardKey key, {bool synthesized = false}) => _send(
    KeyUpEvent(
      physicalKey: _physical[key]!,
      logicalKey: key,
      timeStamp: _now,
      synthesized: synthesized,
    ),
  );

  /// A press and a real release, [milliseconds] in all.
  Future<void> tap(LogicalKeyboardKey key, {int milliseconds = 60}) async {
    await down(key);
    await wait(milliseconds);
    await up(key);
  }

  /// Holds [key] as the webOS TV 26 Simulator reports it: no repeat flag, but
  /// a synthesized up before every further down, then the real up.
  Future<void> hold(
    LogicalKeyboardKey key, {
    int first = 574,
    int repeats = 12,
  }) async {
    await down(key);
    await stillHeld(key, first: first, repeats: repeats);
  }

  /// The rest of a [hold] after its first down.
  Future<void> stillHeld(
    LogicalKeyboardKey key, {
    int first = 574,
    int repeats = 12,
  }) async {
    await wait(first);
    for (int i = 0; i < repeats; i++) {
      await up(key, synthesized: true);
      await wait(i == 0 ? 4 : 1);
      await down(key);
      await wait(i.isEven ? 119 : 100);
    }
    await up(key);
  }
}

/// Whether the play/pause button shows that OK goes to it.
bool ringOnPlay(WidgetTester t) {
  final DecoratedBox box = t.widget(
    find
        .descendant(
          of: find.byKey(const ValueKey<String>('tv-controls-ring')),
          matching: find.byType(DecoratedBox),
        )
        .first,
  );
  final ShapeDecoration ring = box.decoration as ShapeDecoration;
  return (ring.shape as CircleBorder).side.style != BorderStyle.none;
}

/// The colour that [text], a text or an icon, is drawn in.
Color? inkOf(WidgetTester t, Finder text) {
  if (t.widget(text) case PlayerIcon(:final Color? color)) {
    return color ?? IconTheme.of(t.element(text)).color;
  }
  return t
      .widget<RichText>(
        find.descendant(
          of: text,
          matching: find.byType(RichText),
          matchRoot: true,
        ),
      )
      .text
      .style!
      .color;
}

/// Presses [key], sends [repeats] repeats and lets go.
Future<void> hold(
  WidgetTester t,
  LogicalKeyboardKey key, {
  int repeats = 3,
}) async {
  await t.sendKeyDownEvent(key);
  await t.pump();
  await t.pump();
  for (int i = 0; i < repeats; i++) {
    await t.sendKeyRepeatEvent(key);
    await t.pump();
  }
  await t.sendKeyUpEvent(key);
  await t.pump();
}

/// A mouse, for the Magic Remote pointer, that is taken away after the test.
Future<TestGesture> pointer(WidgetTester t) async {
  final TestGesture mouse = await t.createGesture(
    kind: PointerDeviceKind.mouse,
  );
  await mouse.addPointer(location: const Offset(1, 1));
  addTearDown(mouse.removePointer);
  return mouse;
}

/// Moves [mouse] to [target] and clicks.
Future<void> click(WidgetTester t, TestGesture mouse, Finder target) async {
  await mouse.moveTo(t.getCenter(target));
  await t.pump();
  await mouse.down(t.getCenter(target));
  await mouse.up();
  await t.pump();
  await t.pump();
}

void useSize(WidgetTester t, Size size) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

/// Runs [body] and returns what was logged.
Future<List<String>> logged(Future<void> Function() body) async {
  final List<String> logs = <String>[];
  final original = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) => logs.add(message ?? '');
  try {
    await body();
  } finally {
    debugPrint = original;
  }
  return logs;
}

/// The icons with [shape].
Finder findIcon(PlayerIconShape shape) => find.byWidgetPredicate(
  (Widget w) => w is PlayerIcon && w.shape == shape,
  description: 'icon ${shape.name}',
);
