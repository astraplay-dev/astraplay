import 'package:astraplay/astraplay.dart';
import 'package:astraplay/src/controls/controls_bar.dart';
import 'package:astraplay/src/look/player_icon.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart' show Remote, findIcon;

base class FakeHandle extends TvPlaybackHandle with ChangeNotifier {
  @override
  bool isPlaying = true;
  @override
  Duration position = const Duration(seconds: 30);
  @override
  Duration duration = const Duration(minutes: 2);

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
    position = p;
    notifyListeners();
  }
}

/// A handle whose controller is gone: every call fails.
base class FailingHandle extends TvPlaybackHandle with ChangeNotifier {
  @override
  bool isPlaying = true;
  @override
  Duration position = Duration.zero;
  @override
  Duration duration = const Duration(minutes: 2);

  @override
  Future<void> play() => Future<void>.error(StateError('play: disposed'));

  // Throws before returning a Future, as a plain (non-async) method can.
  @override
  Future<void> pause() => throw StateError('pause: disposed');

  @override
  Future<void> seekTo(Duration p) =>
      Future<void>.error(StateError('seek: disposed'));
}

const _bar = ValueKey('tv-controls-bar');

void main() {
  late FakeHandle h;
  late int backs;

  Future<void> pump(WidgetTester t) async {
    h = FakeHandle();
    backs = 0;
    await t.pumpWidget(
      MaterialApp(
        home: TvPlayerControls(
          handle: h,
          onBack: () => backs++,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await t.pump();
  }

  testWidgets('D-pad seeks, OK toggles, seek clamps to the ends', (t) async {
    await pump(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(h.position, const Duration(seconds: 40));
    for (var i = 0; i < 5; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    }
    expect(h.position, Duration.zero);
    for (var i = 0; i < 15; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.mediaFastForward);
    }
    expect(h.position, const Duration(minutes: 2));
    await t.sendKeyEvent(LogicalKeyboardKey.select);
    expect(h.isPlaying, false);
    await t.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause);
    expect(h.isPlaying, true);
  });

  testWidgets("Pause is recognised by logical key or by physical key", (
    t,
  ) async {
    await pump(t);
    await t.sendKeyEvent(LogicalKeyboardKey.pause);
    expect(h.isPlaying, false);
    await h.play();
    // The webOS simulator delivers the remote Pause under a logical key the
    // framework does not name (U+0085), with the physical key pause.
    await t.sendKeyEvent(
      LogicalKeyboardKey.keyA, // any logical key the controls do not know
      physicalKey: PhysicalKeyboardKey.pause,
    );
    expect(h.isPlaying, false);
  });

  testWidgets('Back hides a visible bar first, then calls onBack', (t) async {
    await pump(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    expect(find.byKey(_bar), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(find.byKey(_bar), findsNothing);
    expect(backs, 0);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(backs, 1);
  });

  testWidgets('without onBack, Back reaches the app once the bar is hidden', (
    t,
  ) async {
    h = FakeHandle();
    var appBacks = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Focus(
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.escape) {
              appBacks++;
            }
            return KeyEventResult.ignored;
          },
          child: TvPlayerControls(handle: h, child: const SizedBox.expand()),
        ),
      ),
    );
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(find.byKey(_bar), findsNothing);
    expect(appBacks, 0);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(appBacks, 1);
  });

  testWidgets('failing play, pause and seek are logged, never thrown', (
    t,
  ) async {
    final handle = FailingHandle();
    final printed = <String>[];
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) printed.add(message);
    };
    try {
      await t.pumpWidget(
        MaterialApp(
          home: TvPlayerControls(
            handle: handle,
            child: const SizedBox.expand(),
          ),
        ),
      );
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.sendKeyEvent(LogicalKeyboardKey.select); // playing: pause
      handle.isPlaying = false;
      await t.sendKeyEvent(LogicalKeyboardKey.mediaPlay);
      await t.pump();
    } finally {
      debugPrint = original;
    }
    expect(printed.where((m) => m.contains('seek: disposed')), hasLength(1));
    expect(printed.where((m) => m.contains('pause: disposed')), hasLength(1));
    expect(printed.where((m) => m.contains('play: disposed')), hasLength(1));
  });

  testWidgets('seeking forward works while the duration is unknown', (t) async {
    await pump(t);
    h.duration = Duration.zero;
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(h.position, const Duration(seconds: 40));
  });

  for (final (int seconds, PlayerIconShape back, PlayerIconShape forward)
      in <(int, PlayerIconShape, PlayerIconShape)>[
        (10, PlayerIconShape.back10, PlayerIconShape.forward10),
        (30, PlayerIconShape.rewind, PlayerIconShape.forward),
      ]) {
    testWidgets('a step of $seconds s has its icons', (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: TvPlayerControls(
            handle: FakeHandle(),
            seekStep: Duration(seconds: seconds),
            child: const SizedBox.expand(),
          ),
        ),
      );
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await t.pump();
      expect(findIcon(back), findsOneWidget);
      expect(findIcon(forward), findsOneWidget);
    });
  }

  for (final Brightness brightness in Brightness.values) {
    testWidgets('the bar reads well under a ${brightness.name} theme', (
      t,
    ) async {
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: TvPlayerControls(
            handle: FakeHandle(),
            child: const SizedBox.expand(),
          ),
        ),
      );
      final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(10, 10));
      addTearDown(mouse.removePointer);
      final play = find.byKey(const ValueKey('tv-controls-playpause'));
      await mouse.moveTo(const Offset(200, 200));
      await t.pump();
      await mouse.moveTo(t.getCenter(play));
      await t.pump(const Duration(seconds: 1));

      // The first rectangle is the track, the second the filled part.
      expect(
        find.byType(PlayerProgress),
        paints
          ..rect(color: const Color(0xFF8C8C8C))
          ..rect(color: Colors.white),
      );
      final RichText tip = t.widget(
        find.descendant(
          of: find.text('Pause'),
          matching: find.byType(RichText),
        ),
      );
      expect(tip.text.style!.fontSize, greaterThanOrEqualTo(20));
      expect(tip.text.style!.color, Colors.white);
      // Above the button, so it is not cut off by the edge of the screen.
      expect(
        t.getRect(find.text('Pause')).bottom,
        lessThanOrEqualTo(t.getRect(play).top),
      );
    });
  }

  testWidgets('the texts are plain without a Scaffold around', (t) async {
    await pump(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    final RichText time = t.widget(
      find.descendant(of: find.text('00:30'), matching: find.byType(RichText)),
    );
    // Without a Material, Flutter draws a yellow double underline.
    expect(time.text.style!.decoration, isNot(TextDecoration.underline));
  });

  testWidgets('bar hides itself after hideAfter', (t) async {
    await pump(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    expect(find.byKey(_bar), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    expect(find.byKey(_bar), findsNothing);
  });

  testWidgets('unrelated keys are left for the app', (t) async {
    await pump(t);
    final handled = await t.sendKeyEvent(LogicalKeyboardKey.keyA);
    expect(handled, isFalse);
    expect(find.byKey(_bar), findsNothing);
  });

  testWidgets('pointer movement shows the bar and a click toggles playback', (
    t,
  ) async {
    await pump(t);
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(10, 10));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(const Offset(200, 200));
    await t.pump();
    expect(find.byKey(_bar), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('tv-controls-playpause')));
    expect(h.isPlaying, false);
    await t.tap(find.byKey(const ValueKey('tv-controls-forward')));
    expect(h.position, const Duration(seconds: 40));
  });

  testWidgets('bar buttons never take focus, so keys keep working', (t) async {
    await pump(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    // Keys from a focused button would bubble up and still seek, so check
    // where focus is, not whether the seek worked.
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'TvPlayerControls');
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(h.position, const Duration(seconds: 40));
  });

  testWidgets('in RTL the bar stays left to right and Left seeks back', (
    t,
  ) async {
    h = FakeHandle();
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: TvPlayerControls(
            handle: h,
            child: const SizedBox.expand(key: ValueKey('video')),
          ),
        ),
      ),
    );
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();

    double x(Finder f) => t.getCenter(f).dx;
    final rewind = x(find.byKey(const ValueKey('tv-controls-rewind')));
    final playPause = x(find.byKey(const ValueKey('tv-controls-playpause')));
    final forward = x(find.byKey(const ValueKey('tv-controls-forward')));
    expect(rewind, lessThan(playPause));
    expect(playPause, lessThan(forward));
    // Position on the left, duration on the right.
    expect(x(find.text('00:30')), lessThan(rewind));
    expect(x(find.text('02:00')), greaterThan(forward));

    // 30 s of 2 min: the first quarter, from the left, is filled. The first
    // rectangle painted is the track, the second the filled part.
    final progress = find.byType(PlayerProgress);
    final size = t.getSize(progress);
    expect(
      progress,
      paints
        ..rect()
        ..rect(rect: Rect.fromLTWH(0, 0, size.width / 4, size.height)),
    );

    // Only the bar changes direction, not what is under it.
    final video = t.element(find.byKey(const ValueKey('video')));
    expect(Directionality.of(video), TextDirection.rtl);

    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(h.position, const Duration(seconds: 20));
  });

  testWidgets('media Rewind and Fast-forward seek', (t) async {
    await pump(t);
    await t.sendKeyEvent(LogicalKeyboardKey.mediaRewind);
    expect(h.position, const Duration(seconds: 20));
    await t.sendKeyEvent(LogicalKeyboardKey.mediaFastForward);
    expect(h.position, const Duration(seconds: 30));
  });

  testWidgets('media Stop and media Pause pause, and never resume', (t) async {
    await pump(t);
    for (final key in <LogicalKeyboardKey>[
      LogicalKeyboardKey.mediaStop,
      LogicalKeyboardKey.mediaPause,
    ]) {
      await h.play();
      await t.sendKeyEvent(key);
      expect(h.isPlaying, false, reason: key.debugName);
      await t.sendKeyEvent(key);
      expect(h.isPlaying, false, reason: key.debugName);
    }
  });

  testWidgets('Enter toggles playback', (t) async {
    await pump(t);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(h.isPlaying, false);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(h.isPlaying, true);
  });

  testWidgets('Down shows the bar without touching playback', (t) async {
    await pump(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    expect(find.byKey(_bar), findsOneWidget);
    expect(h.isPlaying, true);
    expect(h.position, const Duration(seconds: 30));
  });

  testWidgets('GoBack hides a visible bar first, then calls onBack', (t) async {
    await pump(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    await t.sendKeyEvent(
      LogicalKeyboardKey.goBack,
      physicalKey: PhysicalKeyboardKey.browserBack,
      platform: 'web', // the runtime that delivers GoBack
    );
    await t.pump();
    expect(find.byKey(_bar), findsNothing);
    expect(backs, 0);
    await t.sendKeyEvent(
      LogicalKeyboardKey.goBack,
      physicalKey: PhysicalKeyboardKey.browserBack,
      platform: 'web', // the runtime that delivers GoBack
    );
    expect(backs, 1);
  });

  testWidgets('holding a seek key repeats the seek', (t) async {
    await pump(t);
    await t.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await t.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
    await t.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
    await t.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    expect(h.position, const Duration(seconds: 60));
  });

  testWidgets('holding OK, Enter or Play/Pause toggles once', (t) async {
    await pump(t);
    for (final key in <LogicalKeyboardKey>[
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.mediaPlayPause,
    ]) {
      await h.play();
      await t.sendKeyDownEvent(key);
      await t.sendKeyRepeatEvent(key);
      await t.sendKeyUpEvent(key);
      expect(h.isPlaying, false, reason: key.debugName);
    }
  });

  testWidgets('keys held without repeat flags act as held keys', (t) async {
    await pump(t);
    final Remote remote = Remote(t);
    for (final key in <LogicalKeyboardKey>[
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.enter,
    ]) {
      await h.play();
      await remote.hold(key);
      expect(h.isPlaying, false, reason: key.debugName);
    }
    await remote.hold(LogicalKeyboardKey.arrowRight, repeats: 3);
    expect(h.position, const Duration(seconds: 70));
    await remote.hold(LogicalKeyboardKey.escape);
    expect(find.byKey(_bar), findsNothing);
    expect(backs, 0);
    await remote.tap(LogicalKeyboardKey.escape);
    expect(backs, 1);
  });

  for (final flagged in <bool>[false, true]) {
    testWidgets('without onBack, a Back held from the bar does not reach the '
        'app, repeat flag $flagged', (t) async {
      var appBacks = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Focus(
            onKeyEvent: (node, event) {
              if (event is! KeyUpEvent &&
                  event.logicalKey == LogicalKeyboardKey.escape) {
                appBacks++;
              }
              return KeyEventResult.ignored;
            },
            child: TvPlayerControls(
              handle: FakeHandle(),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      await t.pump();
      final Remote remote = Remote(t);
      await remote.tap(LogicalKeyboardKey.arrowUp);
      if (flagged) {
        await t.sendKeyDownEvent(LogicalKeyboardKey.escape);
        await t.pump();
        await t.sendKeyRepeatEvent(LogicalKeyboardKey.escape);
        await t.sendKeyUpEvent(LogicalKeyboardKey.escape);
      } else {
        await remote.hold(LogicalKeyboardKey.escape);
      }
      expect(find.byKey(_bar), findsNothing);
      expect(appBacks, 0);
      await remote.tap(LogicalKeyboardKey.escape);
      expect(appBacks, 1);
    });
  }

  testWidgets('holding Back hides the bar and does not leave', (t) async {
    await pump(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    await t.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await t.sendKeyRepeatEvent(LogicalKeyboardKey.escape);
    await t.sendKeyRepeatEvent(LogicalKeyboardKey.escape);
    await t.sendKeyUpEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(find.byKey(_bar), findsNothing);
    expect(backs, 0);
  });
}
