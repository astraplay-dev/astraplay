import 'dart:async';

import 'package:astraplay/astraplay.dart';
import 'package:astraplay/src/controls/controls_bar.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A player whose seeks finish only when the test says so, and whose position
/// moves only when the test moves it.
base class SlowHandle extends TvPlaybackHandle with ChangeNotifier {
  SlowHandle({this.position = const Duration(seconds: 30)});

  @override
  bool isPlaying = true;
  @override
  Duration position;
  @override
  Duration duration = const Duration(minutes: 2);

  final List<Duration> seeks = <Duration>[];
  final List<Completer<void>> pending = <Completer<void>>[];

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> seekTo(Duration p) {
    seeks.add(p);
    pending.add(Completer<void>());
    return pending.last.future;
  }

  void report(Duration p) {
    position = p;
    notifyListeners();
  }
}

Duration s(num seconds) => Duration(milliseconds: (seconds * 1000).round());

/// Runs [body] and returns what was logged, to keep the test output clean.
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

void main() {
  late SlowHandle h;

  // The bar stays, so that the label can be read after long waits.
  Widget app(TvPlaybackHandle handle) => MaterialApp(
    home: TvPlayerControls(
      handle: handle,
      hideAfter: const Duration(minutes: 1),
      child: const SizedBox.expand(),
    ),
  );

  Future<void> pump(WidgetTester t, [SlowHandle? handle]) async {
    h = handle ?? SlowHandle();
    await t.pumpWidget(app(h));
    await t.pump();
  }

  Future<void> right(WidgetTester t) async {
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
  }

  Future<void> left(WidgetTester t) async {
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pump();
  }

  /// Lets a finished seek be handled, then draws the result.
  Future<void> settle(WidgetTester t) async {
    await t.pump();
    await t.pump();
  }

  /// Completes the seek in flight, with the player now at [at].
  Future<void> finish(WidgetTester t, {Duration? at}) async {
    h.pending.last.complete();
    if (at != null) h.report(at);
    await settle(t);
  }

  double progress(WidgetTester t) =>
      t.widget<PlayerProgress>(find.byType(PlayerProgress)).value;

  testWidgets('presses add up while one seek is in flight, and the bar shows '
      'the target', (t) async {
    await pump(t);
    await right(t);
    await right(t);
    h.report(s(30.5)); // playback goes on while the seek is in flight
    await right(t);
    expect(h.seeks, <Duration>[s(40)]);
    expect(find.text('01:00'), findsOneWidget);
    expect(progress(t), 0.5);
    await finish(t, at: s(40));
    expect(h.seeks, <Duration>[s(40), s(60)]);
    expect(find.text('01:00'), findsOneWidget);
  });

  group('onSeek', () {
    Future<void> pumpWith(
      WidgetTester t,
      ValueChanged<Duration> onSeek, {
      List<Widget> overlays = const <Widget>[],
    }) async {
      await t.pumpWidget(
        MaterialApp(
          home: TvPlayerControls(
            handle: h,
            onSeek: onSeek,
            overlays: overlays,
            child: const SizedBox.expand(),
          ),
        ),
      );
      await t.pump();
    }

    testWidgets('is called before each seekTo, not for each press', (t) async {
      h = SlowHandle();
      final List<String> calls = <String>[];
      await pumpWith(
        t,
        (Duration to) => calls.add('${to.inSeconds} after ${h.seeks.length}'),
      );
      await right(t);
      await right(t);
      await right(t);
      expect(calls, <String>['40 after 0']);
      h.pending.single.complete();
      await settle(t);
      expect(calls, <String>['40 after 0', '60 after 1']);
      expect(h.seeks, <Duration>[s(40), s(60)]);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('is called for the skip button', (t) async {
      h = SlowHandle();
      final List<Duration> calls = <Duration>[];
      await pumpWith(
        t,
        calls.add,
        overlays: <Widget>[
          TvSkipButton(handle: h, from: s(20), to: s(50), label: 'Skip'),
        ],
      );
      await t.pump(s(1));
      await t.sendKeyEvent(LogicalKeyboardKey.select);
      await t.pump();
      expect(calls, <Duration>[s(50)]);
      expect(h.seeks, calls);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('that throws is logged and does not stop the seek', (t) async {
      h = SlowHandle();
      final List<String> logs = await logged(() async {
        await pumpWith(t, (_) => throw StateError('mine'));
        await right(t);
      });
      expect(logs, <Matcher>[contains('onSeek failed: Bad state: mine')]);
      expect(h.seeks, <Duration>[s(40)]);
      await t.pumpWidget(const SizedBox());
    });
  });

  testWidgets('the pointer button adds to the same target', (t) async {
    await pump(t);
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(10, 10));
    addTearDown(mouse.removePointer);
    await right(t);
    await mouse.moveTo(const Offset(200, 200));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('tv-controls-forward')));
    await finish(t);
    expect(h.seeks, <Duration>[s(40), s(50)]);
  });

  testWidgets('a seek taking 5 s keeps the target for presses at 1, 3 and '
      '4 s', (t) async {
    await pump(t);
    await right(t); // 40
    await t.pump(s(1));
    await right(t); // 50
    await t.pump(s(2));
    expect(find.text('00:50'), findsOneWidget);
    await right(t); // 60
    await t.pump(s(1));
    await right(t); // 70
    await t.pump(s(1));
    expect(find.text('01:10'), findsOneWidget);
    expect(h.seeks, <Duration>[s(40)]);
    await finish(t, at: s(40));
    expect(h.seeks, <Duration>[s(40), s(70)]);
    // The second seek is just as slow.
    await t.pump(s(5));
    expect(find.text('01:10'), findsOneWidget);
    await finish(t, at: s(70));
    h.report(s(71));
    await t.pump();
    expect(find.text('01:11'), findsOneWidget);
  });

  testWidgets('a held key sends few seeks and ends at the right target', (
    t,
  ) async {
    await pump(t);
    await t.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    for (int i = 0; i < 5; i++) {
      await t.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
      await t.pump(s(0.1));
    }
    await t.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    expect(h.seeks, <Duration>[s(40)]);
    await finish(t);
    expect(h.seeks, <Duration>[s(40), s(90)]);
    await finish(t, at: s(90));
    expect(h.seeks, hasLength(2));
  });

  testWidgets('changing direction while a seek is in flight seeks on to the '
      'latest target', (t) async {
    await pump(t);
    await right(t); // 40
    await left(t); // 30
    await left(t); // 20
    expect(h.seeks, <Duration>[s(40)]);
    await finish(t, at: s(40));
    expect(h.seeks, <Duration>[s(40), s(20)]);
  });

  testWidgets('no second seek when the presses lead back to the first', (
    t,
  ) async {
    await pump(t);
    await right(t); // 40
    await right(t);
    await left(t); // 40
    await finish(t, at: s(40));
    expect(h.seeks, <Duration>[s(40)]);
  });

  testWidgets('the target is dropped once the seek has finished and the '
      'position is within a second of it', (t) async {
    await pump(t);
    await right(t);
    await finish(t);
    h.report(s(39.2)); // the keyframe before the target
    await t.pump();
    expect(find.text('00:39'), findsOneWidget);
    await right(t);
    expect(h.seeks.last, s(49.2));
  });

  testWidgets('a position that matches the target while the seek is still in '
      'flight does not drop it', (t) async {
    await pump(t);
    await right(t); // 40
    await left(t); // back to 30, which is what the player still reports
    h.report(s(30));
    await right(t);
    await finish(t, at: s(40));
    await right(t);
    expect(h.seeks, <Duration>[s(40), s(50)]);
  });

  testWidgets('a seek that landed far from the target is dropped two seconds '
      'after it finished', (t) async {
    await pump(t);
    await right(t);
    await t.pump(s(5));
    await finish(t, at: s(35));
    await t.pump(s(1.9));
    expect(find.text('00:40'), findsOneWidget);
    await t.pump(s(0.2));
    expect(find.text('00:35'), findsOneWidget);
    await right(t);
    expect(h.seeks.last, s(45));
  });

  testWidgets('a seek that never finishes is given up on after ten seconds', (
    t,
  ) async {
    await pump(t);
    await right(t);
    await t.pump(s(11.9)); // 10 s for the call, then 2 s to settle
    expect(find.text('00:40'), findsOneWidget);
    await t.pump(s(0.2));
    expect(find.text('00:30'), findsOneWidget);
    await right(t);
    expect(h.seeks, <Duration>[s(40), s(40)]);
  });

  testWidgets('after ten seconds a newer target is sent anyway', (t) async {
    await pump(t);
    await right(t);
    await right(t); // 50
    await t.pump(s(9.9));
    expect(h.seeks, <Duration>[s(40)]);
    await t.pump(s(0.2));
    expect(h.seeks, <Duration>[s(40), s(50)]);
    // The first call ending late changes nothing.
    await right(t); // 60
    h.pending.first.complete();
    await settle(t);
    expect(h.seeks, <Duration>[s(40), s(50)]);
    expect(find.text('01:00'), findsOneWidget);
    await finish(t);
    expect(h.seeks, <Duration>[s(40), s(50), s(60)]);
  });

  testWidgets('a failed seek drops the target', (t) async {
    final List<String> logs = await logged(() async {
      await pump(t);
      await right(t);
      h.pending.last.completeError(StateError('no'));
      await settle(t);
      expect(find.text('00:30'), findsOneWidget);
      await right(t);
      expect(h.seeks, <Duration>[s(40), s(40)]);
    });
    expect(logs, <Matcher>[contains('seek failed: Bad state: no')]);
  });

  testWidgets('a failed seek keeps a newer target and sends it', (t) async {
    final List<String> logs = await logged(() async {
      await pump(t);
      await right(t);
      await right(t);
      h.pending.last.completeError(StateError('first'));
      await settle(t);
      expect(h.seeks, <Duration>[s(40), s(50)]);
      expect(find.text('00:50'), findsOneWidget);
    });
    expect(logs, <Matcher>[contains('seek failed: Bad state: first')]);
  });

  testWidgets('near the start the target stops at zero', (t) async {
    await pump(t, SlowHandle(position: s(5)));
    await left(t);
    await left(t);
    expect(find.text('00:00'), findsOneWidget);
    await right(t);
    await finish(t);
    expect(h.seeks, <Duration>[Duration.zero, s(10)]);
  });

  testWidgets('near the end the target stops at the duration', (t) async {
    await pump(t, SlowHandle(position: s(115)));
    await right(t);
    await right(t);
    expect(progress(t), 1);
    await finish(t);
    expect(h.seeks, <Duration>[s(120)]);
    await left(t);
    expect(h.seeks.last, s(110));
  });

  testWidgets('presses add up while the duration is unknown', (t) async {
    await pump(t, SlowHandle()..duration = Duration.zero);
    await right(t);
    await right(t);
    await right(t);
    expect(find.text('01:00'), findsOneWidget);
    expect(progress(t), 0);
    await finish(t);
    expect(h.seeks, <Duration>[s(40), s(60)]);
  });

  testWidgets('a new handle starts without the old target', (t) async {
    final List<String> logs = await logged(() async {
      await pump(t);
      final SlowHandle old = h;
      await right(t);
      await right(t); // waiting for the first to finish
      h = SlowHandle(position: s(5));
      await t.pumpWidget(app(h));
      expect(find.text('00:05'), findsOneWidget);
      await right(t);
      expect(h.seeks, <Duration>[s(15)]);
      await right(t);
      // The old player finishing late must not touch the new target.
      old.pending.last.completeError(StateError('gone'));
      await settle(t);
      expect(old.seeks, <Duration>[s(40)]);
      expect(h.seeks, <Duration>[s(15)]);
      expect(find.text('00:25'), findsOneWidget);
    });
    expect(logs, <Matcher>[contains('seek failed: Bad state: gone')]);
  });

  testWidgets('closing the screen mid-seek sends nothing more', (t) async {
    await pump(t);
    await right(t);
    await right(t);
    await t.pumpWidget(const SizedBox());
    h.pending.last.complete();
    await t.pump(s(11));
    expect(h.seeks, <Duration>[s(40)]);
    expect(t.takeException(), isNull);
  });
}
