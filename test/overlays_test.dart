import 'dart:async';

import 'package:astraplay/astraplay.dart';
import 'package:astraplay/src/look/player_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const up = LogicalKeyboardKey.arrowUp;
const down = LogicalKeyboardKey.arrowDown;
const right = LogicalKeyboardKey.arrowRight;
const ok = LogicalKeyboardKey.select;
const back = LogicalKeyboardKey.escape;

void main() {
  late Player h;
  late int backs;
  late int played;
  late int cancelled;
  late StateSetter rebuild;
  bool next = false; // whether the countdown is shown

  setUp(() {
    h = Player()..position = Duration.zero;
    backs = played = cancelled = 0;
    next = false;
  });

  final ThumbnailTrack thumbnails = ThumbnailTrack.parse(
    'WEBVTT\n\n00:00.000 --> 02:00.000\nsheet.jpg#xywh=0,0,160,90',
    baseUrl: Uri.parse('https://cdn.example.com/thumbs.vtt'),
  );
  final Finder skip = find.text('Skip intro');
  final Finder title = find.text('Episode 2');

  Widget skipButton({VoidCallback? onSkip, int to = 60}) => TvSkipButton(
    handle: h,
    from: const Duration(seconds: 10),
    to: Duration(seconds: to),
    label: 'Skip intro',
    onSkip: onSkip,
  );

  Widget countdown([Duration wait = const Duration(seconds: 5)]) =>
      TvNextUpCountdown(
        countdown: wait,
        title: 'Episode 2',
        onPlayNext: () => played++,
        onCancel: () => cancelled++,
      );

  /// The controls with the skip button, and the countdown while [next].
  Future<void> pump(
    WidgetTester t, {
    List<Widget> Function()? overlays,
    Widget child = const SizedBox.expand(),
    TextDirection direction = TextDirection.ltr,
    bool menu = false,
    bool withOnBack = true,
    double textScale = 1,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          child: Directionality(
            textDirection: direction,
            child: StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) {
                rebuild = setState;
                return TvPlayerControls(
                  handle: h,
                  thumbnails: thumbnails,
                  onBack: withOnBack ? () => backs++ : null,
                  menu: <PlayerMenuSection>[
                    if (menu)
                      PlayerMenuSection(
                        id: 's',
                        title: 's',
                        options: const <PlayerMenuOption>[
                          PlayerMenuOption(id: 'a', label: 'a'),
                        ],
                        onSelect: (_) {},
                      ),
                  ],
                  overlays:
                      overlays?.call() ??
                      <Widget>[skipButton(), if (next) countdown()],
                  child: child,
                );
              },
            ),
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump();
  }

  Future<void> at(WidgetTester t, int seconds) async {
    h.at(seconds);
    await t.pump();
    await t.pump();
  }

  Future<void> showNext(WidgetTester t, {bool shown = true}) async {
    rebuild(() => next = shown);
    await t.pump();
    await t.pump();
  }

  group('skip button', () {
    testWidgets('shows in [from, to) and has focus only then', (t) async {
      await pump(t);
      for (final (int seconds, bool shown) in <(int, bool)>[
        (9, false),
        (10, true),
        (59, true),
        (60, false),
        (30, true), // back into the range
        (0, false),
      ]) {
        await at(t, seconds);
        expect(skip, shown ? findsOneWidget : findsNothing);
        expect(focusName(), shown ? 'TvSkipButton' : 'TvPlayerControls');
      }
    });

    for (final LogicalKeyboardKey key in <LogicalKeyboardKey>[
      ok,
      LogicalKeyboardKey.enter,
    ]) {
      testWidgets('${key.debugName} seeks to the end, then toggles again', (
        t,
      ) async {
        await pump(t);
        await at(t, 20);
        await settle(t);
        await press(t, key);
        expect(h.seeks, <int>[60]);
        expect(h.isPlaying, true);
        expect(skip, findsNothing);
        expect(focusName(), 'TvPlayerControls');
        await press(t, key);
        expect(h.isPlaying, false);
      });
    }

    testWidgets('holding OK skips once and does not pause', (t) async {
      await pump(t);
      await at(t, 20);
      await settle(t);
      await hold(t, ok);
      expect(h.seeks, <int>[60]);
      expect(h.isPlaying, true);
    });

    testWidgets('is not offered before the duration is known', (t) async {
      h.duration = Duration.zero;
      await pump(t);
      await at(t, 20);
      expect(skip, findsNothing);
      expect(focusName(), 'TvPlayerControls');
      h.duration = const Duration(minutes: 2);
      await at(t, 20);
      expect(skip, findsOneWidget);
    });

    testWidgets('a button used again hides during its own skip', (t) async {
      int to = 60;
      await pump(t, overlays: () => <Widget>[skipButton(to: to)]);
      await at(t, 20);
      final Completer<void> slow = h.slow = Completer<void>();
      await pressOk(t);
      rebuild(() => to = 90); // while the skip to 60 runs
      await t.pump();
      await t.pump();
      expect(skip, findsOneWidget);
      await pressOk(t);
      expect(skip, findsNothing);
      await at(t, 21);
      expect(skip, findsNothing);
      h.slow = null;
      slow.complete();
      await t.pump();
      await t.pump();
      expect(h.seeks, <int>[60, 90]);
    });

    testWidgets('the end of an older seek does not bring back onSkip', (
      t,
    ) async {
      int skips = 0;
      bool custom = false;
      await pump(
        t,
        overlays: () => <Widget>[
          skipButton(
            to: custom ? 90 : 60,
            onSkip: custom ? () => skips++ : null,
          ),
        ],
      );
      await at(t, 20);
      final Completer<void> slow = h.slow = Completer<void>();
      await pressOk(t);
      rebuild(() => custom = true); // while the seek to 60 runs
      await t.pump();
      await t.pump();
      await pressOk(t);
      expect(skips, 1);
      expect(skip, findsNothing);
      slow.complete();
      await t.pump(const Duration(seconds: 3));
      await t.pump();
      expect(skip, findsNothing);
      await pressOk(t);
      expect(skips, 1);
    });

    testWidgets('a moment without a duration does not bring back onSkip', (
      t,
    ) async {
      int skips = 0;
      await pump(
        t,
        overlays: () => <Widget>[skipButton(onSkip: () => skips++)],
      );
      await at(t, 20);
      await pressOk(t);
      h.duration = Duration.zero;
      await at(t, 20);
      h.duration = const Duration(minutes: 2);
      await at(t, 20);
      expect(skip, findsNothing);
      await at(t, 60);
      await at(t, 20); // back into the range
      expect(skip, findsOneWidget);
      expect(skips, 1);
    });

    for (final (String name, void Function() jump) in <(String, VoidCallback)>[
      ('the position jumps', () => h.at(60)),
      ('the duration is unknown', () => (h..duration = Duration.zero).at(0)),
    ]) {
      testWidgets('stays hidden when $name during its own seek', (t) async {
        await pump(t);
        await at(t, 20);
        final Completer<void> slow = h.slow = Completer<void>();
        await pressOk(t);
        jump();
        await t.pump();
        h.duration = const Duration(minutes: 2);
        await at(t, 20); // the old position again, the seek still runs
        expect(skip, findsNothing);
        slow.complete();
        await t.pump(const Duration(seconds: 3));
        await t.pump();
        expect(skip, findsOneWidget); // the seek is over and did not get there
        expect(h.seeks, <int>[60]);
      });
    }

    testWidgets('a slow seek is not started twice', (t) async {
      await pump(t);
      await at(t, 20);
      h.slow = Completer<void>();
      await pressOk(t);
      await at(t, 21); // still the old position
      expect(skip, findsNothing);
      expect(focusName(), 'TvPlayerControls');
      h.slow!.complete();
      await at(t, 60);
      h.slow = null;
      await at(t, 20); // the viewer went back
      expect(skip, findsOneWidget);
      expect(h.seeks, <int>[60]);
    });

    testWidgets('OK while a skip runs does nothing', (t) async {
      await pump(t);
      await at(t, 20);
      h.slow = Completer<void>();
      await pressOk(t);
      await pressOk(t);
      expect(h.isPlaying, true);
      await press(t, LogicalKeyboardKey.enter);
      expect(h.isPlaying, true);
      expect(h.seeks, <int>[60]);
      // The media key still works.
      await press(t, LogicalKeyboardKey.mediaPlayPause);
      expect(h.isPlaying, false);
      await press(t, LogicalKeyboardKey.mediaPlay);
      h.slow!.complete();
      await at(t, 60);
      await pressOk(t);
      expect(h.isPlaying, false);
    });

    testWidgets('an ordinary seek does not take OK away', (t) async {
      await pump(t);
      h.slow = Completer<void>();
      await press(t, right);
      await pressOk(t);
      expect(h.isPlaying, false);
      h.slow!.complete();
      await t.pump(const Duration(seconds: 3));
    });

    testWidgets('comes back after a seek that landed in the range', (t) async {
      await pump(t);
      await at(t, 20);
      h.slow = Completer<void>();
      await pressOk(t);
      h.slow!.complete();
      await at(t, 40); // a player that seeks to keyframes
      expect(skip, findsNothing);
      await t.pump(const Duration(seconds: 2));
      await t.pump();
      expect(skip, findsOneWidget);
      expect(focusName(), 'TvSkipButton');
    });

    testWidgets('stays away when the seek lands just before the end', (
      t,
    ) async {
      await pump(t);
      await at(t, 20);
      final Completer<void> slow = h.slow = Completer<void>();
      await pressOk(t);
      h.position = const Duration(milliseconds: 59400);
      slow.complete();
      await t.pump(const Duration(seconds: 3));
      await t.pump();
      expect(skip, findsNothing);
      await at(t, 30); // the viewer went back without leaving the range
      expect(skip, findsOneWidget);
    });

    testWidgets('comes back when another seek replaced it', (t) async {
      await pump(t);
      await at(t, 40);
      final Completer<void> slow = h.slow = Completer<void>();
      await pressOk(t);
      await press(t, LogicalKeyboardKey.arrowLeft); // 50
      h.slow = null;
      slow.complete();
      await t.pump();
      await t.pump();
      expect(h.seeks, <int>[60, 50]);
      expect(skip, findsOneWidget);
      expect(focusName(), 'TvSkipButton');
    });

    testWidgets('comes back after the limit of a hung seek', (t) async {
      await pump(t);
      await at(t, 20);
      h.slow = Completer<void>();
      await pressOk(t);
      await t.pump(const Duration(milliseconds: 9900));
      await t.pump();
      expect(skip, findsNothing);
      await t.pump(const Duration(milliseconds: 200));
      await t.pump();
      expect(skip, findsOneWidget);
      await t.pump(const Duration(seconds: 3));
    });

    testWidgets('waits behind a hung seek of the keys', (t) async {
      await pump(t);
      await at(t, 20);
      h.slow = Completer<void>();
      await press(t, right);
      await pressOk(t);
      expect(h.seeks, <int>[30]);
      await t.pump(const Duration(milliseconds: 10100));
      await t.pump();
      expect(h.seeks, <int>[30, 60]);
      expect(skip, findsNothing); // its own seek has just begun
      await t.pump(const Duration(seconds: 13));
      await t.pump();
      expect(skip, findsOneWidget);
    });

    testWidgets('without the controls it comes back the same way', (t) async {
      await t.pumpWidget(MaterialApp(home: Center(child: skipButton())));
      await at(t, 20);
      h.slow = Completer<void>();
      await pressOk(t);
      await t.pump(const Duration(milliseconds: 10100));
      await t.pump();
      expect(skip, findsOneWidget);
      await t.pump(const Duration(seconds: 3));
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a new player during a skip does not break it', (t) async {
      await pump(t);
      await at(t, 20);
      h.slow = Completer<void>();
      await pressOk(t);
      rebuild(() => h = Player()..position = const Duration(seconds: 20));
      await t.pump();
      await t.pump();
      expect(t.takeException(), isNull);
      expect(skip, findsOneWidget);
      await pressOk(t);
      expect(h.seeks, <int>[60]);
    });

    testWidgets('a failing seek that returns a bool is logged', (t) async {
      final List<String> logs = await logged(() async {
        h = FailingBoolPlayer();
        await pump(t);
        await at(t, 20);
        await pressOk(t);
        await t.pumpWidget(MaterialApp(home: Center(child: skipButton())));
        await t.pump();
        await pressOk(t);
      });
      expect(logs, <Matcher>[
        contains('failed: Bad state: seek'),
        contains('failed: Bad state: seek'),
      ]);
      expect(skip, findsOneWidget);
    });

    testWidgets('comes back if the seek fails', (t) async {
      final List<String> logs = await logged(() async {
        await pump(t);
        await at(t, 20);
        h.slow = Completer<void>();
        await pressOk(t);
        h.slow!.completeError(StateError('gone'));
        await t.pump();
        await t.pump();
      });
      expect(logs, <Matcher>[contains('failed: Bad state: gone')]);
      expect(skip, findsOneWidget);
      expect(focusName(), 'TvSkipButton');
    });

    testWidgets('calls onSkip instead of seeking', (t) async {
      int skips = 0;
      await pump(
        t,
        overlays: () => <Widget>[skipButton(onSkip: () => skips++)],
      );
      await at(t, 20);
      await pressOk(t);
      expect(skips, 1);
      expect(h.seeks, isEmpty);
    });

    testWidgets('replaces a seek that is under way', (t) async {
      await pump(t);
      await at(t, 20);
      final Completer<void> slow = h.slow = Completer<void>();
      await press(t, right); // to 30
      await press(t, right); // to 40, waits
      await pressOk(t); // to 60 instead
      h.slow = null;
      slow.complete();
      await t.pump();
      await t.pump();
      expect(h.seeks, <int>[30, 60]);
      await press(t, right);
      expect(h.seeks, <int>[30, 60, 70]);
    });

    testWidgets('the other keys keep working in the controls', (t) async {
      await pump(t);
      await at(t, 20);
      await press(t, right);
      expect(h.seeks, <int>[30]);
      expect(find.byKey(bar), findsOneWidget);
      expect(focusName(), 'TvSkipButton');
      await press(t, LogicalKeyboardKey.mediaPlayPause);
      expect(h.isPlaying, false);
      await press(t, LogicalKeyboardKey.mediaPlay);
      expect(h.isPlaying, true);
      await press(t, back);
      expect(find.byKey(bar), findsNothing);
      await press(t, back);
      expect(backs, 1);
      expect(skip, findsOneWidget);
    });

    testWidgets('a held seek goes on when it leaves the range', (t) async {
      await pump(t);
      await at(t, 40);
      await hold(t, right, repeats: 4);
      expect(h.seeks, <int>[50, 60, 70, 80, 90]);
      expect(focusName(), 'TvPlayerControls');
    });

    testWidgets('shown from the first frame it has focus', (t) async {
      h.position = const Duration(seconds: 20);
      await pump(t);
      expect(focusName(), 'TvSkipButton');
      await pressOk(t);
      expect(focusName(), 'TvPlayerControls');
    });

    testWidgets('works inside child too', (t) async {
      await pump(
        t,
        overlays: () => const <Widget>[],
        child: Center(child: skipButton()),
      );
      await at(t, 20);
      expect(focusName(), 'TvSkipButton');
      await press(t, right);
      expect(h.seeks, <int>[30]);
      await pressOk(t);
      expect(h.seeks, <int>[30, 60]);
      expect(focusName(), 'TvPlayerControls');
    });

    testWidgets('works without the controls', (t) async {
      await t.pumpWidget(MaterialApp(home: Center(child: skipButton())));
      await at(t, 20);
      await pressOk(t);
      expect(h.seeks, <int>[60]);
      expect(skip, findsNothing);
    });

    testWidgets('a click skips, with the bar shown', (t) async {
      await pump(t);
      await at(t, 20);
      await click(t, await pointer(t), skip);
      expect(find.byKey(bar), findsOneWidget);
      expect(h.seeks, <int>[60]);
      expect(h.isPlaying, true);
      expect(focusName(), 'TvPlayerControls');
    });

    testWidgets('a new player or range offers it again', (t) async {
      int skips = 0;
      await pump(
        t,
        overlays: () => <Widget>[skipButton(onSkip: () => skips++)],
      );
      await at(t, 20);
      await pressOk(t);
      expect(skip, findsNothing);
      final Player old = h;
      rebuild(() => h = Player());
      await t.pump();
      await t.pump();
      expect(skip, findsOneWidget);
      expect(focusName(), 'TvSkipButton');
      // ignore: invalid_use_of_protected_member
      expect(old.hasListeners, isFalse);
    });
  });

  group('countdown', () {
    testWidgets('counts down and plays next once', (t) async {
      await pump(t);
      await showNext(t);
      expect(title, findsOneWidget);
      expect(focusName(), 'TvNextUpCountdown');
      expect(find.text('5'), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
      expect(find.text('4'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 3900));
      expect(played, 0);
      await t.pump(const Duration(milliseconds: 100));
      await t.pump();
      expect(played, 1);
      expect(title, findsNothing);
      expect(focusName(), 'TvPlayerControls');
      await t.pump(const Duration(minutes: 1));
      expect((played, cancelled), (1, 0));
    });

    testWidgets('waits exactly as long as asked', (t) async {
      await pump(
        t,
        overlays: () => <Widget>[countdown(const Duration(milliseconds: 1500))],
      );
      expect(find.text('2'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('1'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 999));
      expect(played, 0);
      await t.pump(const Duration(milliseconds: 1));
      expect(played, 1);
    });

    testWidgets('of zero or less plays at once', (t) async {
      await pump(
        t,
        overlays: () => <Widget>[countdown(const Duration(seconds: -1))],
      );
      await t.pump(const Duration(milliseconds: 1));
      expect(played, 1);
      expect(t.takeException(), isNull);
    });

    testWidgets('OK plays now, once, also when held', (t) async {
      await pump(t);
      await showNext(t);
      await settle(t);
      await hold(t, ok);
      await t.pump(const Duration(minutes: 1));
      expect((played, cancelled), (1, 0));
      expect(h.isPlaying, true);
      expect(focusName(), 'TvPlayerControls');
    });

    testWidgets('Back hides the bar first, then cancels, then leaves', (
      t,
    ) async {
      await pump(t);
      await press(t, up);
      await showNext(t);
      await hold(t, back);
      expect(find.byKey(bar), findsNothing);
      expect((played, cancelled, backs), (0, 0, 0));
      expect(title, findsOneWidget);
      await hold(t, back);
      expect((played, cancelled, backs), (0, 1, 0));
      expect(title, findsNothing);
      expect(focusName(), 'TvPlayerControls');
      await press(t, back);
      expect((cancelled, backs), (1, 1));
      await t.pump(const Duration(minutes: 1));
      expect(played, 0);
    });

    testWidgets('the repeats of that Back do not reach the app', (t) async {
      await pump(t, withOnBack: false);
      await showNext(t);
      await t.sendKeyDownEvent(back);
      await t.pump();
      await t.pump();
      expect(await t.sendKeyRepeatEvent(back), isTrue);
      await t.sendKeyUpEvent(back);
      // The next press does.
      expect(await t.sendKeyDownEvent(back), isFalse);
      await t.sendKeyUpEvent(back);
    });

    testWidgets('the other keys keep working in the controls', (t) async {
      await pump(t);
      await showNext(t);
      await press(t, LogicalKeyboardKey.mediaPause);
      expect(h.isPlaying, false);
      await press(t, right);
      expect(h.seeks, <int>[10]);
      expect(title, findsOneWidget);
      expect(played, 0);
    });

    testWidgets('Back cancels it also when a skip button has focus', (t) async {
      await pump(t);
      await showNext(t);
      await at(t, 20);
      expect(focusName(), 'TvSkipButton');
      await t.sendKeyEvent(
        LogicalKeyboardKey.goBack,
        physicalKey: PhysicalKeyboardKey.browserBack,
        platform: 'web', // the runtime that delivers GoBack
      );
      await t.pump();
      await t.pump();
      expect((cancelled, backs), (1, 0));
      expect(focusName(), 'TvSkipButton');
      await press(t, back);
      expect(backs, 1);
    });

    testWidgets('Back cancels it without the controls', (t) async {
      await t.pumpWidget(MaterialApp(home: Center(child: countdown())));
      await t.pump();
      await press(t, back);
      expect((played, cancelled), (0, 1));
    });

    testWidgets('holds while the viewer has paused', (t) async {
      await pump(t);
      await showNext(t);
      await t.pump(const Duration(seconds: 2));
      await press(t, LogicalKeyboardKey.mediaPause);
      await t.pump(const Duration(minutes: 1));
      expect(find.text('3'), findsOneWidget);
      expect(played, 0);
      await press(t, LogicalKeyboardKey.mediaPlay);
      await t.pump(const Duration(milliseconds: 2900));
      expect(played, 0);
      await t.pump(const Duration(milliseconds: 100));
      expect(played, 1);
    });

    for (final int short in <int>[0, 400]) {
      testWidgets('runs after the video ended, $short ms early', (t) async {
        await pump(t);
        h
          ..isPlaying = false
          ..position = h.duration - Duration(milliseconds: short);
        await showNext(t);
        await t.pump(const Duration(seconds: 5));
        expect(played, 1);
      });
    }

    testWidgets('holds while paused with an unknown duration', (t) async {
      await pump(t);
      h
        ..duration = Duration.zero
        ..isPlaying = false;
      await showNext(t);
      await t.pump(const Duration(minutes: 1));
      expect(played, 0);
    });

    testWidgets('holds under a dialog', (t) async {
      await pump(t);
      await showNext(t);
      await t.pump(const Duration(seconds: 2));
      unawaited(
        showDialog<void>(
          context: t.element(find.byType(TvPlayerControls)),
          builder: (_) => const Focus(autofocus: true, child: SizedBox()),
        ),
      );
      await t.pump();
      await t.pump(const Duration(minutes: 1));
      expect(played, 0);
      expect(find.text('3'), findsOneWidget);
      t.state<NavigatorState>(find.byType(Navigator)).pop();
      await t.pump();
      await t.pump(const Duration(milliseconds: 2900));
      expect(played, 0);
      await t.pump(const Duration(milliseconds: 100));
      expect(played, 1);
      await t.pumpAndSettle();
    });

    testWidgets('holds while the app is in the background', (t) async {
      void go(List<AppLifecycleState> states) =>
          states.forEach(t.binding.handleAppLifecycleStateChanged);
      go(<AppLifecycleState>[AppLifecycleState.resumed]);
      await pump(t);
      await showNext(t);
      await t.pump(const Duration(seconds: 2));
      go(<AppLifecycleState>[
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]);
      await t.pump(const Duration(minutes: 1));
      go(<AppLifecycleState>[AppLifecycleState.paused]);
      await t.pump(const Duration(minutes: 1));
      go(<AppLifecycleState>[AppLifecycleState.hidden]);
      await t.pump(const Duration(minutes: 1));
      expect(played, 0);
      go(<AppLifecycleState>[
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      await t.pump();
      expect(find.text('3'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 2900));
      expect(played, 0);
      await t.pump(const Duration(milliseconds: 100));
      expect(played, 1);
    });

    testWidgets('OK and Back still work while it holds', (t) async {
      await pump(t);
      h.isPlaying = false;
      await showNext(t);
      await pressOk(t);
      expect((played, cancelled), (1, 0));
      await showNext(t, shown: false);
      await showNext(t);
      await press(t, back);
      expect((played, cancelled), (1, 1));
    });

    testWidgets('keeps its place when the bar or a preview comes, and holds '
        'while the menu is open', (t) async {
      await pump(
        t,
        menu: true,
        overlays: () => <Widget>[if (next) countdown()],
      );
      await showNext(t);
      await t.pump(const Duration(seconds: 2));
      expect(find.text('3'), findsOneWidget);
      await press(t, up);
      await press(t, right);
      expect(find.byType(SeekThumbnail), findsOneWidget);
      await press(t, down);
      expect(focusName(), 'TvPlayerMenu');
      expect(find.text('3'), findsOneWidget);
      await t.pump(const Duration(minutes: 1));
      expect(played, 0);
      expect(find.text('3'), findsOneWidget);
      await press(t, back);
      expect(focusName(), 'TvNextUpCountdown');
      await t.pump(const Duration(milliseconds: 2900));
      expect(played, 0);
      await t.pump(const Duration(milliseconds: 100));
      expect(played, 1);
    });

    testWidgets('removed by the app, it stops and gives focus back', (t) async {
      await pump(t);
      await showNext(t);
      await showNext(t, shown: false);
      expect(focusName(), 'TvPlayerControls');
      await t.pump(const Duration(minutes: 1));
      expect((played, cancelled), (0, 0));
    });

    testWidgets('a click plays, a click on the cross cancels', (t) async {
      await pump(t);
      await showNext(t);
      final mouse = await pointer(t);
      await click(t, mouse, title);
      expect((played, cancelled), (1, 0));
      await showNext(t, shown: false);
      await showNext(t);
      await click(t, mouse, find.byKey(const ValueKey('tv-next-up-cancel')));
      expect((played, cancelled), (1, 1));
      expect(focusName(), 'TvPlayerControls');
    });
  });

  group('focus between them', () {
    testWidgets('the newest has it, then the other, then the controls', (
      t,
    ) async {
      await pump(t);
      await at(t, 20);
      await showNext(t);
      expect(focusName(), 'TvNextUpCountdown');
      await press(t, back);
      expect(cancelled, 1);
      expect(focusName(), 'TvSkipButton');
      await pressOk(t);
      expect(h.seeks, <int>[60]);
      expect(focusName(), 'TvPlayerControls');
    });

    testWidgets('Up with the bar shown moves between them', (t) async {
      await pump(t);
      await at(t, 20);
      await showNext(t);
      await press(t, up);
      expect(focusName(), 'TvNextUpCountdown');
      await press(t, up);
      expect(focusName(), 'TvSkipButton');
      await press(t, up);
      expect(focusName(), 'TvPlayerControls');
      await press(t, up);
      expect(focusName(), 'TvNextUpCountdown');
      await press(t, up);
      await pressOk(t);
      expect(h.seeks, <int>[60]);
      expect(played, 0);
    });

    testWidgets('Up lets OK pause while one overlay is shown', (t) async {
      await pump(t);
      await at(t, 20);
      await press(t, up); // shows the bar
      expect(focusName(), 'TvSkipButton');
      expect(ringOnPlay(t), isFalse);
      await press(t, up);
      expect(focusName(), 'TvPlayerControls');
      expect(ringOnPlay(t), isTrue);
      await press(t, ok);
      expect(h.isPlaying, isFalse);
      expect(h.seeks, isEmpty);
      await press(t, ok);
      expect(h.isPlaying, isTrue);
      await settle(t);
      await press(t, up);
      expect(focusName(), 'TvSkipButton');
      expect(ringOnPlay(t), isFalse);
      await press(t, ok);
      expect(h.seeks, <int>[60]);
    });

    testWidgets('without overlays the ring is on play/pause', (t) async {
      await pump(t, menu: true);
      await press(t, up);
      expect(ringOnPlay(t), isTrue);
      await press(t, up);
      expect(focusName(), 'TvPlayerControls');
      await press(t, down);
      expect(ringOnPlay(t), isFalse);
    });

    for (final (String how, bool byKey) in <(String, bool)>[
      ('Back hides', true),
      ('time hides', false),
    ]) {
      testWidgets('when $how the bar, OK is for the newest again', (t) async {
        await pump(t);
        await at(t, 20);
        await showNext(t);
        h.isPlaying = false; // holds the countdown
        h.at(20);
        for (final (int ups, String chosen) in <(int, String)>[
          (2, 'TvSkipButton'),
          (3, 'TvPlayerControls'),
        ]) {
          for (int i = 0; i < ups; i++) {
            await press(t, up);
          }
          expect(focusName(), chosen);
          byKey
              ? await press(t, back)
              : await t.pump(const Duration(seconds: 5));
          await t.pump();
          expect(find.byKey(bar), findsNothing);
          expect(focusName(), 'TvNextUpCountdown');
        }
      });
    }

    testWidgets('one that comes takes OK back from the controls', (t) async {
      await pump(t);
      await at(t, 20);
      await press(t, up);
      await press(t, up);
      expect(focusName(), 'TvPlayerControls');
      await showNext(t);
      expect(focusName(), 'TvNextUpCountdown');
    });

    testWidgets('the menu gives it back to the controls', (t) async {
      await pump(t, menu: true);
      await at(t, 20);
      await press(t, up);
      await press(t, up);
      await press(t, down);
      expect(focusName(), 'TvPlayerMenu');
      await press(t, back);
      expect(focusName(), 'TvPlayerControls');
      await press(t, ok);
      expect(h.isPlaying, isFalse);
    });

    testWidgets('Up from a widget of the app goes to the overlay', (t) async {
      final FocusNode mine = FocusNode(debugLabel: 'mine');
      addTearDown(mine.dispose);
      await pump(
        t,
        child: Focus(focusNode: mine, child: const SizedBox.expand()),
      );
      await at(t, 20);
      await press(t, up);
      mine.requestFocus();
      await t.pump();
      await press(t, up);
      expect(focusName(), 'TvSkipButton');
    });

    testWidgets('hiding the bar leaves it on a widget of the app', (t) async {
      final FocusNode mine = FocusNode(debugLabel: 'mine');
      addTearDown(mine.dispose);
      await pump(
        t,
        child: Focus(focusNode: mine, child: const SizedBox.expand()),
      );
      await at(t, 20);
      await press(t, up);
      await press(t, up);
      mine.requestFocus();
      await t.pump();
      await press(t, back);
      expect(find.byKey(bar), findsNothing);
      expect(focusName(), 'mine');
    });

    testWidgets('the pointer moves it too', (t) async {
      await pump(t);
      await at(t, 20);
      await showNext(t);
      final mouse = await pointer(t);
      await mouse.moveTo(const Offset(5, 5)); // shows the bar
      await t.pump();
      await mouse.moveTo(t.getCenter(skip));
      await t.pump();
      await t.pump();
      expect(focusName(), 'TvSkipButton');
    });

    testWidgets('one that comes with the menu open waits for it', (t) async {
      await pump(t, menu: true);
      await openMenu(t);
      await at(t, 20);
      expect(skip, findsOneWidget);
      expect(focusName(), 'TvPlayerMenu');
      await pressOk(t);
      expect(h.seeks, isEmpty);
      await press(t, back);
      expect(focusName(), 'TvSkipButton');
      await pressOk(t);
      expect(h.seeks, <int>[60]);
    });

    testWidgets('the menu gives it to the one that came meanwhile', (t) async {
      await pump(t, menu: true);
      await at(t, 20);
      await openMenu(t);
      await showNext(t);
      expect(focusName(), 'TvPlayerMenu');
      await press(t, back);
      expect(focusName(), 'TvNextUpCountdown');
      await press(t, up);
      expect(focusName(), 'TvSkipButton');
    });

    testWidgets('a dialog gives it to the one that came meanwhile', (t) async {
      await pump(t);
      await at(t, 20);
      unawaited(
        showDialog<void>(
          context: t.element(find.byType(TvPlayerControls)),
          builder: (_) => const Focus(
            autofocus: true,
            debugLabel: 'dialog',
            child: SizedBox(),
          ),
        ),
      );
      await t.pumpAndSettle();
      await showNext(t);
      expect(focusName(), 'dialog');
      t.state<NavigatorState>(find.byType(Navigator)).pop();
      await t.pumpAndSettle();
      expect(focusName(), 'TvNextUpCountdown');
      await pressOk(t);
      expect(played, 1);
      expect(h.seeks, isEmpty);
    });

    testWidgets('an app widget in child gets it back from the menu', (t) async {
      final FocusNode mine = FocusNode(debugLabel: 'mine');
      addTearDown(mine.dispose);
      await pump(
        t,
        menu: true,
        child: Focus(focusNode: mine, child: const SizedBox.expand()),
      );
      await at(t, 20);
      mine.requestFocus();
      await t.pump();
      await openMenu(t);
      expect(focusName(), 'TvPlayerMenu');
      await showNext(t);
      await press(t, back);
      expect(focusName(), 'mine');
    });

    testWidgets('the pointer gives it back to the menu', (t) async {
      final FocusNode mine = FocusNode(debugLabel: 'mine');
      addTearDown(mine.dispose);
      await pump(
        t,
        menu: true,
        child: Focus(focusNode: mine, child: const SizedBox.expand()),
      );
      await openMenu(t);
      mine.requestFocus();
      await t.pump();
      expect(focusName(), 'mine');
      final mouse = await pointer(t);
      await mouse.moveTo(t.getCenter(find.text('a')));
      await t.pump();
      await t.pump();
      expect(focusName(), 'TvPlayerMenu');
      await press(t, back);
      expect(find.byType(TvPlayerMenu), findsNothing);
      expect(t.takeException(), isNull);
      await at(t, 20);
      expect(focusName(), 'TvSkipButton');
    });

    testWidgets('one that goes with the menu open changes nothing', (t) async {
      await pump(t, menu: true);
      await at(t, 20);
      await openMenu(t);
      expect(focusName(), 'TvPlayerMenu');
      await at(t, 70);
      expect(focusName(), 'TvPlayerMenu');
      await press(t, back);
      expect(focusName(), 'TvPlayerControls');
    });

    testWidgets('an OK held since before they came does not use them', (
      t,
    ) async {
      await pump(t);
      await t.sendKeyDownEvent(ok); // pauses
      await at(t, 20);
      expect(focusName(), 'TvSkipButton');
      await t.sendKeyRepeatEvent(ok);
      await t.pump();
      await showNext(t);
      expect(focusName(), 'TvNextUpCountdown');
      await t.sendKeyRepeatEvent(ok);
      await t.sendKeyUpEvent(ok);
      await t.pump();
      expect(h.isPlaying, false);
      expect(h.seeks, isEmpty);
      expect(played, 0);
    });

    testWidgets('it is not taken from a dialog, and comes with its end', (
      t,
    ) async {
      await pump(t);
      unawaited(
        showDialog<void>(
          context: t.element(find.byType(TvPlayerControls)),
          builder: (_) => const Focus(
            autofocus: true,
            debugLabel: 'dialog',
            child: SizedBox(),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(focusName(), 'dialog');
      await at(t, 20);
      expect(skip, findsOneWidget);
      expect(focusName(), 'dialog');
      t.state<NavigatorState>(find.byType(Navigator)).pop();
      await t.pumpAndSettle();
      expect(focusName(), 'TvSkipButton');
    });
  });

  group('the first second', () {
    testWidgets('OK does nothing on an overlay that has just come', (t) async {
      await pump(t);
      await at(t, 20);
      await t.pump(const Duration(milliseconds: 900));
      await press(t, ok);
      await press(t, LogicalKeyboardKey.enter);
      expect(h.seeks, isEmpty);
      expect(h.isPlaying, isTrue);
      await t.pump(const Duration(milliseconds: 100));
      await press(t, ok);
      expect(h.seeks, <int>[60]);
    });

    testWidgets('the other keys and the pointer work at once', (t) async {
      await pump(t);
      await at(t, 20);
      await press(t, LogicalKeyboardKey.mediaPlayPause);
      expect(h.isPlaying, isFalse);
      await press(t, back); // hides the bar
      await showNext(t);
      await press(t, back);
      expect(cancelled, 1);
      await click(t, await pointer(t), skip);
      expect(h.seeks, <int>[60]);
    });

    testWidgets('starts when another overlay goes away', (t) async {
      await pump(t);
      await at(t, 20);
      await showNext(t);
      await pressOk(t);
      expect(played, 1);
      expect(focusName(), 'TvSkipButton');
      await press(t, ok); // a second press for the countdown
      expect(h.seeks, isEmpty);
      expect(h.isPlaying, isTrue);
      await pressOk(t);
      expect(h.seeks, <int>[60]);
    });

    testWidgets('does not start when one without focus goes away', (t) async {
      await pump(t);
      await showNext(t);
      await at(t, 20);
      await settle(t);
      expect(focusName(), 'TvSkipButton');
      await showNext(t, shown: false);
      await press(t, ok);
      expect(h.seeks, <int>[60]);
    });

    testWidgets('does not start again after the menu', (t) async {
      await pump(t, menu: true);
      await at(t, 20);
      await settle(t);
      await openMenu(t);
      await press(t, back);
      expect(focusName(), 'TvSkipButton');
      await press(t, ok);
      expect(h.seeks, <int>[60]);
    });

    testWidgets('an OK held through it never counts', (t) async {
      await pump(t);
      await at(t, 20);
      await t.sendKeyDownEvent(ok);
      for (int i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
        await t.sendKeyRepeatEvent(ok);
      }
      await t.sendKeyUpEvent(ok);
      await t.pump();
      expect(h.seeks, isEmpty);
      expect(h.isPlaying, isTrue);
    });

    testWidgets('also counts without the controls', (t) async {
      await t.pumpWidget(MaterialApp(home: Center(child: skipButton())));
      await at(t, 20);
      await press(t, ok);
      expect(h.seeks, isEmpty);
      await pressOk(t);
      expect(h.seeks, <int>[60]);
    });
  });

  group('a key held without repeat flags', () {
    testWidgets('OK skips once and does not pause', (t) async {
      await pump(t);
      await at(t, 20);
      await settle(t);
      await Remote(t).hold(ok);
      expect(h.seeks, <int>[60]);
      expect(h.isPlaying, isTrue);
    });

    testWidgets('OK plays next once and does not skip', (t) async {
      await pump(t);
      await at(t, 20);
      await showNext(t);
      await settle(t);
      await Remote(t).hold(ok);
      expect(played, 1);
      expect(h.seeks, isEmpty);
      expect(h.isPlaying, isTrue);
    });

    testWidgets('OK from before an overlay came does not use it', (t) async {
      await pump(t);
      final Remote remote = Remote(t);
      await remote.down(ok); // pauses
      await at(t, 20);
      expect(focusName(), 'TvSkipButton');
      await remote.wait(600);
      for (int i = 0; i < 12; i++) {
        await remote.up(ok, synthesized: true);
        await remote.down(ok);
        await remote.wait(120);
      }
      await remote.up(ok);
      expect(h.seeks, isEmpty);
      expect(h.isPlaying, isFalse);
      await remote.tap(ok);
      expect(h.seeks, <int>[60]);
    });

    testWidgets('OK on a new button does not use it later', (t) async {
      await t.pumpWidget(MaterialApp(home: Center(child: skipButton())));
      await at(t, 20);
      final Remote remote = Remote(t);
      await remote.hold(ok);
      expect(h.seeks, isEmpty);
      await remote.tap(ok);
      expect(h.seeks, <int>[60]);
    });

    testWidgets('Back cancels the countdown and does not leave', (t) async {
      await pump(t);
      await showNext(t);
      final Remote remote = Remote(t);
      await remote.hold(back);
      expect((cancelled, backs), (1, 0));
      await remote.tap(back);
      expect(backs, 1);
    });
  });

  testWidgets('screen readers hear which overlay has focus', (t) async {
    final SemanticsHandle semantics = t.ensureSemantics();
    await pump(t);
    await at(t, 20);
    await showNext(t);
    expect(t.getSemantics(skip), isSemantics(isFocused: false));
    expect(t.getSemantics(title), isSemantics(isFocused: true));
    semantics.dispose();
  });

  for (final Size size in const <Size>[
    Size(480, 270),
    Size(960, 540),
    Size(1920, 1080),
  ]) {
    for (final TextDirection direction in TextDirection.values) {
      testWidgets('a seek preview at $size in ${direction.name} does not '
          'cover an overlay', (t) async {
        useSize(t, size);
        h.isPlaying = false; // holds the countdown
        for (final (Finder overlay, Widget widget) in <(Finder, Widget)>[
          (skip, skipButton()),
          (title, countdown()),
        ]) {
          for (final int from in <int>[12, 30, 45, 58]) {
            h.duration = const Duration(seconds: 60);
            h.position = Duration(seconds: from);
            await pump(
              t,
              direction: direction,
              overlays: () => <Widget>[widget],
            );
            await press(t, up);
            final double before = t.getRect(overlay).height;
            h.slow = Completer<void>(); // the position stays
            await press(t, LogicalKeyboardKey.arrowLeft);
            final Rect picture = t.getRect(find.byType(SeekThumbnail));
            final Rect pill = t.getRect(
              find
                  .ancestor(of: overlay, matching: find.byType(Semantics))
                  .first,
            );
            expect(picture.overlaps(pill), isFalse, reason: 'at $from');
            expect(pill.top, greaterThanOrEqualTo(0));
            expect(t.getRect(overlay).height, before); // not shrunk
            expect(
              picture.bottom,
              lessThanOrEqualTo(t.getRect(find.byKey(bar)).top),
            );
            await t.pumpWidget(const SizedBox());
          }
        }
      });
    }
  }

  for (final Brightness brightness in Brightness.values) {
    testWidgets('the pills read well under a ${brightness.name} theme', (
      t,
    ) async {
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: TvPlayerControls(
            handle: h..at(20),
            overlays: <Widget>[countdown(), skipButton()],
            child: const SizedBox.expand(),
          ),
        ),
      );
      await t.pump();
      expect(focusName(), 'TvSkipButton');
      expect(inkOf(t, skip), Colors.black);
      expect(inkOf(t, findIcon(PlayerIconShape.next)), Colors.black);
      expect(inkOf(t, title), Colors.white);
      expect(inkOf(t, findIcon(PlayerIconShape.close)), Colors.white);
    });
  }

  testWidgets('focus shows by a ring, not only by colour', (t) async {
    await pump(t);
    await at(t, 20);
    await showNext(t);
    List<double> rings(Finder text) => <double>[
      for (final Container c in t.widgetList<Container>(
        find.ancestor(of: text, matching: find.byType(Container)),
      ))
        if (c.decoration case BoxDecoration(
          border: Border(top: BorderSide(:final color, :final width)),
        ) when color.a > 0)
          width,
    ];
    expect(rings(title), <double>[4]);
    expect(rings(skip), isEmpty);
  });

  for (final TextDirection direction in TextDirection.values) {
    testWidgets('${direction.name}: on the end side, above the bar', (t) async {
      await pump(t, direction: direction);
      await at(t, 20);
      final double middle = t.getCenter(find.byType(TvPlayerControls)).dx;
      final double icon = t.getCenter(findIcon(PlayerIconShape.next)).dx;
      final double text = t.getCenter(skip).dx;
      if (direction == TextDirection.ltr) {
        expect(text, greaterThan(middle));
        expect(icon, greaterThan(text));
      } else {
        expect(text, lessThan(middle));
        expect(icon, lessThan(text));
      }
      await press(t, up);
      expect(
        t.getRect(skip).bottom,
        lessThanOrEqualTo(t.getRect(find.byKey(bar)).top),
      );
    });
  }

  for (final (Size size, double margin) in <(Size, double)>[
    (const Size(480, 270), 24),
    (const Size(960, 540), 48),
    (const Size(1920, 1080), 48),
  ]) {
    for (final TextDirection direction in TextDirection.values) {
      testWidgets('with the bar hidden they keep $margin from the corner at '
          '$size in ${direction.name}', (t) async {
        useSize(t, size);
        await pump(t, direction: direction);
        await at(t, 20);
        expect(find.byKey(bar), findsNothing);
        final Rect button = t.getRect(find.byType(TvSkipButton));
        expect(size.height - button.bottom, margin);
        expect(
          direction == TextDirection.ltr
              ? size.width - button.right
              : button.left,
          moreOrLessEquals(margin),
        );
      });
    }
  }

  for (final (Size size, double scale) in <(Size, double)>[
    (const Size(480, 270), 1),
    (const Size(960, 540), 1.5),
    (const Size(1920, 1080), 1),
  ]) {
    testWidgets('both fit $size at text scale $scale', (t) async {
      useSize(t, size);
      await pump(
        t,
        textScale: scale,
        overlays: () => <Widget>[
          skipButton(),
          TvNextUpCountdown(
            countdown: const Duration(seconds: 5),
            title: 'A long name for the next episode ' * 4,
            onPlayNext: () {},
            onCancel: () {},
          ),
        ],
      );
      await at(t, 20);
      await press(t, up);
      expect(t.takeException(), isNull);
      final Rect box = t.getRect(skip);
      final Rect cross = t.getRect(findIcon(PlayerIconShape.close));
      expect(box.top, greaterThanOrEqualTo(0));
      expect(cross.right, lessThanOrEqualTo(size.width));
      expect(cross.bottom, lessThanOrEqualTo(t.getRect(find.byKey(bar)).top));
    });
  }
}
