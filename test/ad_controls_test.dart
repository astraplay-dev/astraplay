import 'package:astraplay/astraplay.dart';
import 'package:astraplay/src/controls/controls_bar.dart';
import 'package:astraplay/src/look/player_icon.dart';
import 'package:astraplay/src/look/spinner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const ok = LogicalKeyboardKey.select;
const back = LogicalKeyboardKey.escape;
const left = LogicalKeyboardKey.arrowLeft;
const right = LogicalKeyboardKey.arrowRight;

Duration s(num seconds) => Duration(milliseconds: (seconds * 1000).round());

const Key playPause = ValueKey<String>('tv-ad-playpause');

/// Whether [control] shows a white ring: the play/pause button by its circle,
/// a pill by its border.
bool ringOn(WidgetTester t, Finder control) {
  for (final DecoratedBox box in t.widgetList<DecoratedBox>(
    find.descendant(of: control, matching: find.byType(DecoratedBox)),
  )) {
    final ShapeBorder? border = switch (box.decoration) {
      ShapeDecoration(:final shape) => shape,
      BoxDecoration(:final border) => border,
      _ => null,
    };
    final BorderSide? side = switch (border) {
      CircleBorder(:final side) => side,
      Border(:final top) => top,
      _ => null,
    };
    if (side != null &&
        side.style != BorderStyle.none &&
        side.color == Colors.white &&
        side.width == 4) {
      return true;
    }
  }
  return false;
}

Future<bool> goBack(WidgetTester t) => t.sendKeyEvent(
  LogicalKeyboardKey.goBack,
  physicalKey: PhysicalKeyboardKey.browserBack,
  platform: 'web', // the runtime that delivers GoBack
);

void main() {
  final Finder play = find.byKey(playPause);
  final Finder learn = find.byKey(const ValueKey<String>('tv-ad-learn-more'));
  final Finder skip = find.byKey(const ValueKey<String>('tv-ad-skip'));

  late StateSetter rebuild;
  late int number, count;
  late Duration position;
  late Duration? duration, skipIn;
  late bool paused, loading, withLearn, withBack;
  late int skips, toggles, learns, backs;

  /// Every call of onPlay and onPause.
  late List<String> calls;

  /// Whether the app does not update `paused`.
  late bool slowApp;

  /// Whether the ad controls are shown, or the player controls.
  late bool ad;
  late Player h;

  setUp(() {
    number = count = 1;
    position = Duration.zero;
    duration = s(15);
    skipIn = null;
    paused = loading = withLearn = false;
    withBack = ad = true;
    slowApp = false;
    calls = <String>[];
    skips = toggles = learns = backs = 0;
    h = Player();
  });

  Widget controls({
    Widget child = const SizedBox.expand(),
    TvPlayerLabels labels = const TvPlayerLabels(),
    List<Widget> overlays = const <Widget>[],
  }) => ad
      ? TvAdControls(
          adNumber: number,
          adCount: count,
          position: position,
          duration: duration,
          skipIn: skipIn,
          paused: paused,
          loading: loading,
          onSkip: () => skips++,
          onPlay: () {
            calls.add('play');
            if (slowApp) return;
            if (paused) toggles++;
            rebuild(() => paused = false);
          },
          onPause: () {
            calls.add('pause');
            if (slowApp) return;
            if (!paused) toggles++;
            rebuild(() => paused = true);
          },
          onLearnMore: withLearn ? () => learns++ : null,
          onBack: withBack ? () => backs++ : null,
          labels: labels,
          child: child,
        )
      : TvPlayerControls(
          handle: h,
          overlays: overlays,
          menu: <PlayerMenuSection>[
            PlayerMenuSection(
              id: 's',
              title: 's',
              options: const <PlayerMenuOption>[
                PlayerMenuOption(id: 'a', label: 'a'),
              ],
              onSelect: (_) {},
            ),
          ],
          child: child,
        );

  Future<void> pump(
    WidgetTester t, {
    Widget child = const SizedBox.expand(),
    TvPlayerLabels labels = const TvPlayerLabels(),
    TextDirection direction = TextDirection.ltr,
    double textScale = 1,
    List<Widget> overlays = const <Widget>[],
    List<Widget> before = const <Widget>[],
  }) async {
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          child: Directionality(
            textDirection: direction,
            child: Column(
              children: <Widget>[
                ...before,
                Expanded(
                  child: StatefulBuilder(
                    builder: (BuildContext context, StateSetter setState) {
                      rebuild = setState;
                      return controls(
                        child: child,
                        labels: labels,
                        overlays: overlays,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump();
  }

  Future<void> change(WidgetTester t, VoidCallback values) async {
    rebuild(values);
    await t.pump();
    await t.pump();
  }

  group('shows', () {
    testWidgets('which ad it is, or only "Ad" for one', (t) async {
      await pump(t);
      expect(find.text('Ad'), findsOneWidget);
      await change(t, () => count = 2);
      expect(find.text('Ad 1 of 2'), findsOneWidget);
      await change(t, () => number = 2);
      expect(find.text('Ad 2 of 2'), findsOneWidget);
      expect(find.text('Ad'), findsNothing);
    });

    testWidgets('the time left and the progress', (t) async {
      position = s(3.2);
      await pump(t);
      expect(find.text('00:12'), findsOneWidget); // 11.8 s
      final Finder progress = find.byType(PlayerProgress);
      expect(t.widget<PlayerProgress>(progress).value, closeTo(3.2 / 15, 1e-9));
      await change(t, () => position = s(16)); // past the end
      expect(find.text('00:00'), findsOneWidget);
      expect(t.widget<PlayerProgress>(progress).value, 1);
    });

    for (final Duration? unknown in <Duration?>[null, Duration.zero]) {
      testWidgets('neither with a duration of $unknown', (t) async {
        position = s(3);
        duration = unknown;
        await pump(t);
        expect(find.byType(PlayerProgress), findsNothing);
        expect(find.textContaining(':'), findsNothing);
        final double label = t.getRect(find.text('Ad')).top;
        await change(t, () => duration = s(15));
        expect(t.getRect(find.text('Ad')).top, label); // nothing jumps
      });
    }

    testWidgets('when it can be skipped, then the button', (t) async {
      await pump(t);
      expect(find.textContaining('Skip'), findsNothing);
      await change(t, () => skipIn = s(4.3));
      expect(find.text('Skip in 5'), findsOneWidget);
      await change(t, () => skipIn = s(0.1));
      expect(find.text('Skip in 1'), findsOneWidget);
      expect(skip, findsNothing);
      await change(t, () => skipIn = Duration.zero);
      expect(find.text('Skip ad'), findsOneWidget);
      expect(ringOn(t, skip), isTrue);
      await change(t, () => skipIn = s(-1));
      expect(find.text('Skip ad'), findsOneWidget);
    });

    testWidgets('a spinner while loading', (t) async {
      await pump(t);
      expect(find.byType(Spinner), findsNothing);
      await change(t, () => loading = true);
      expect(find.byType(Spinner), findsOneWidget);
      expect(find.text('Ad'), findsOneWidget);
    });

    testWidgets('your texts', (t) async {
      count = 2;
      skipIn = s(5);
      withLearn = loading = true;
      await pump(
        t,
        labels: const TvPlayerLabels(
          adOf: '{count}/{number} Anzeige',
          adTimeLeft: 'Noch {time}',
          skipAdIn: 'In {seconds} s',
          skipAd: 'Los',
          learnMore: 'Mehr',
          loading: 'Laden',
          pause: 'Halt',
        ),
      );
      expect(find.text('2/1 Anzeige'), findsOneWidget);
      expect(find.text('In 5 s'), findsOneWidget);
      expect(find.text('Mehr'), findsOneWidget);
      expect(find.bySemanticsLabel('Noch 00:15'), findsOneWidget);
      expect(find.bySemanticsLabel('Laden'), findsOneWidget);
      expect(find.bySemanticsLabel('Halt'), findsOneWidget);
      await change(t, () => skipIn = Duration.zero);
      expect(find.text('Los'), findsOneWidget);
    });
  });

  group('keys', () {
    testWidgets('OK toggles pause when nothing else has focus', (t) async {
      skipIn = s(5);
      await pump(t);
      expect(focusName(), 'TvAdControls');
      expect(ringOn(t, play), isTrue);
      await press(t, ok);
      expect((toggles, paused), (1, true));
      expect(findIcon(PlayerIconShape.play), findsOneWidget);
      await press(t, LogicalKeyboardKey.enter);
      expect((toggles, paused), (2, false));
      expect(findIcon(PlayerIconShape.pause), findsOneWidget);
      expect(skips, 0);
    });

    for (final LogicalKeyboardKey key in <LogicalKeyboardKey>[
      ok,
      LogicalKeyboardKey.enter,
    ]) {
      testWidgets('${key.debugName} skips with the skip button', (t) async {
        skipIn = Duration.zero;
        withLearn = true;
        await pump(t);
        await settle(t);
        await press(t, key);
        expect((skips, toggles, learns), (1, 0, 0));
      });
    }

    testWidgets('OK toggles pause with "Learn more" there too', (t) async {
      withLearn = true;
      skipIn = s(5);
      await pump(t);
      expect(ringOn(t, play), isTrue);
      expect(ringOn(t, learn), isFalse);
      await press(t, ok);
      expect((learns, toggles), (0, 1));
    });

    testWidgets('"Learn more" is one press away', (t) async {
      withLearn = true;
      await pump(t);
      await press(t, right);
      expect(ringOn(t, learn), isTrue);
      await press(t, ok); // at once: the viewer moved there
      expect((learns, toggles), (1, 0));
    });

    testWidgets('OK does not use a control without a ring', (t) async {
      skipIn = Duration.zero;
      final FocusNode inner = FocusNode(debugLabel: 'inner');
      addTearDown(inner.dispose);
      await pump(
        t,
        child: Focus(focusNode: inner, child: const SizedBox.expand()),
      );
      await settle(t);
      inner.requestFocus();
      await t.pump();
      await t.pump();
      expect(ringOn(t, skip), isFalse);
      await press(t, ok);
      expect(skips, 0);
      expect(ringOn(t, skip), isTrue);
      await press(t, ok);
      expect(skips, 1);
    });

    testWidgets('media keys work with the skip button too', (t) async {
      skipIn = Duration.zero;
      await pump(t);
      for (final (LogicalKeyboardKey key, int total)
          in <(LogicalKeyboardKey, int)>[
            (LogicalKeyboardKey.mediaPlay, 0), // plays already
            (LogicalKeyboardKey.mediaPause, 1),
            (LogicalKeyboardKey.mediaPause, 1),
            (LogicalKeyboardKey.mediaPlay, 2),
            (LogicalKeyboardKey.pause, 3),
            (LogicalKeyboardKey.mediaPlayPause, 4),
            (LogicalKeyboardKey.mediaStop, 5),
            (LogicalKeyboardKey.mediaStop, 5),
            (LogicalKeyboardKey.mediaPlayPause, 6),
          ]) {
        await press(t, key);
        expect(toggles, total, reason: key.debugName);
      }
      expect(skips, 0);
      expect(ringOn(t, skip), isTrue);
    });

    for (final bool start in <bool>[true, false]) {
      testWidgets('quick Play and Pause never do the opposite, paused $start', (
        t,
      ) async {
        paused = start;
        slowApp = true;
        await pump(t);
        await press(t, LogicalKeyboardKey.mediaPlay);
        await press(t, LogicalKeyboardKey.mediaPlay);
        expect(calls, <String>['play', 'play']);
        calls.clear();
        await press(t, LogicalKeyboardKey.mediaPause);
        await press(t, LogicalKeyboardKey.mediaStop);
        expect(calls, <String>['pause', 'pause']);
        calls.clear();
        await press(t, LogicalKeyboardKey.mediaPlayPause);
        await press(t, ok);
        expect(calls, List<String>.filled(2, start ? 'play' : 'pause'));
      });
    }

    testWidgets('no key seeks or leaves the ad controls', (t) async {
      withLearn = true;
      skipIn = Duration.zero;
      await pump(
        t,
        before: <Widget>[TextButton(onPressed: () {}, child: const Text('b'))],
      );
      for (final LogicalKeyboardKey key in <LogicalKeyboardKey>[
        left,
        right,
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.mediaRewind,
        LogicalKeyboardKey.mediaFastForward,
      ]) {
        for (int i = 0; i < 4; i++) {
          expect(await t.sendKeyEvent(key), isTrue, reason: key.debugName);
          await t.pump();
          expect(focusName(), 'TvAdControls');
        }
      }
      expect((skips, toggles, learns, backs), (0, 0, 0, 0));
    });

    for (final TextDirection direction in TextDirection.values) {
      testWidgets('Left and Right move the focus in ${direction.name}', (
        t,
      ) async {
        withLearn = true;
        skipIn = Duration.zero;
        await pump(t, direction: direction);
        final bool ltr = direction == TextDirection.ltr;
        final LogicalKeyboardKey toStart = ltr ? left : right;
        final LogicalKeyboardKey toEnd = ltr ? right : left;
        final double sign = ltr ? 1 : -1;
        expect(
          (t.getCenter(learn).dx - t.getCenter(play).dx) * sign,
          greaterThan(0),
        );
        expect(
          (t.getCenter(skip).dx - t.getCenter(learn).dx) * sign,
          greaterThan(0),
        );
        for (final (LogicalKeyboardKey key, Finder to)
            in <(LogicalKeyboardKey, Finder)>[
              (toEnd, skip), // the last one already
              (toStart, learn),
              (toStart, play),
              (toStart, play),
              (toEnd, learn),
              (toEnd, skip),
              (toStart, learn),
            ]) {
          await press(t, key);
          for (final Finder f in <Finder>[play, learn, skip]) {
            expect(ringOn(t, f), f == to);
          }
        }
        await press(t, toStart);
        await settle(t);
        await press(t, ok);
        expect((skips, toggles, learns), (0, 1, 0));
      });
    }

    testWidgets('Back calls onBack', (t) async {
      await pump(t);
      await press(t, back);
      await goBack(t);
      expect(backs, 2);
      await hold(t, back);
      expect(backs, 3);
    });

    testWidgets('Back is left to the app without onBack', (t) async {
      withBack = false;
      await pump(t);
      expect(await t.sendKeyEvent(back), isFalse);
      expect(await goBack(t), isFalse);
      // An unknown key too.
      expect(await t.sendKeyEvent(LogicalKeyboardKey.keyA), isFalse);
    });
  });

  group('a held key is one press', () {
    testWidgets('with repeat flags', (t) async {
      withLearn = true;
      skipIn = Duration.zero;
      await pump(t);
      await settle(t);
      await hold(t, left);
      expect(ringOn(t, learn), isTrue); // one step
      await press(t, right);
      await hold(t, ok);
      expect(skips, 1);
      await hold(t, LogicalKeyboardKey.mediaPlayPause);
      expect(toggles, 1);
    });

    testWidgets('without repeat flags', (t) async {
      skipIn = Duration.zero;
      await pump(t);
      await settle(t);
      final Remote remote = Remote(t);
      await remote.hold(ok);
      expect(skips, 1);
      await remote.hold(back);
      expect(backs, 1);
      await change(t, () => skipIn = null);
      await settle(t);
      await remote.hold(ok);
      expect(toggles, 1);
      await remote.tap(ok);
      await remote.wait(80);
      await remote.tap(ok);
      expect(toggles, 3); // quick presses do count
    });

    testWidgets('also when held since before the skip was allowed', (t) async {
      await pump(t);
      final Remote remote = Remote(t);
      await remote.down(ok);
      expect(toggles, 1);
      await change(t, () => skipIn = Duration.zero);
      await remote.stillHeld(ok, repeats: 20);
      expect((skips, toggles), (0, 1));
    });

    testWidgets('and none when held since before the ad', (t) async {
      await t.pumpWidget(const SizedBox());
      final Remote remote = Remote(t);
      await remote.down(ok);
      await pump(t);
      await remote.stillHeld(ok);
      expect(toggles, 0);
      await remote.wait(80);
      await remote.tap(ok);
      expect(toggles, 1);
    });
  });

  group('the first second', () {
    testWidgets('OK does nothing as the skip button comes', (t) async {
      skipIn = s(1);
      await pump(t);
      await change(t, () => skipIn = Duration.zero);
      await t.pump(const Duration(milliseconds: 900));
      await press(t, ok);
      expect((skips, toggles), (0, 0));
      await t.pump(const Duration(milliseconds: 100));
      await press(t, ok);
      expect(skips, 1);
    });

    testWidgets('it comes to the front even if the viewer had moved', (
      t,
    ) async {
      withLearn = true;
      await pump(t);
      await press(t, right);
      expect(ringOn(t, learn), isTrue);
      await change(t, () => skipIn = Duration.zero);
      expect(ringOn(t, skip), isTrue);
      await press(t, ok);
      expect((skips, toggles), (0, 0));
    });

    testWidgets('starts again with the next ad', (t) async {
      count = 2;
      skipIn = Duration.zero;
      await pump(t);
      await settle(t);
      await change(t, () => number = 2);
      await press(t, ok);
      expect(skips, 0);
      await settle(t);
      await press(t, ok);
      expect(skips, 1);
    });

    testWidgets('pressing OK twice skips one ad and pauses none', (t) async {
      count = 2;
      skipIn = Duration.zero;
      await pump(t);
      await settle(t);
      await press(t, ok);
      await press(t, ok); // before the app reacts
      expect(skips, 1);
      await change(t, () {
        number = 2;
        skipIn = s(5);
      });
      await press(t, ok);
      expect((skips, toggles), (1, 0));
      await settle(t);
      await press(t, ok);
      expect(toggles, 1);
    });

    for (final bool nextAd in <bool>[true, false]) {
      testWidgets('a double click skips one ad, next ad shown $nextAd', (
        t,
      ) async {
        count = 2;
        skipIn = Duration.zero;
        await pump(t);
        final TestGesture mouse = await pointer(t);
        await click(t, mouse, skip); // at once
        expect(skips, 1);
        if (nextAd) await change(t, () => number = 2);
        await click(t, mouse, skip);
        expect(skips, 1);
        await settle(t);
        await click(t, mouse, skip); // later it counts again
        expect(skips, 2);
      });
    }

    testWidgets('a key that moves to another control ends it', (t) async {
      withLearn = true;
      skipIn = Duration.zero;
      await pump(t);
      await press(t, right); // nowhere to go
      await press(t, ok);
      expect(skips, 0);
      await press(t, left);
      await press(t, ok);
      expect((skips, learns), (0, 1));
    });

    testWidgets('but not after a skip', (t) async {
      withLearn = true;
      skipIn = Duration.zero;
      await pump(t);
      await settle(t);
      await press(t, ok);
      await press(t, left);
      await press(t, ok);
      await press(t, right);
      await press(t, ok);
      expect((skips, learns), (1, 0));
    });

    testWidgets('new positions do not start it again', (t) async {
      skipIn = Duration.zero;
      await pump(t);
      for (int i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 250));
        await change(t, () => position += s(0.25));
      }
      await press(t, ok);
      expect(skips, 1);
    });

    testWidgets('a control that goes leaves no action to the press', (t) async {
      withLearn = true;
      await pump(t);
      await press(t, right);
      await settle(t);
      await change(t, () => withLearn = false);
      expect(ringOn(t, play), isTrue);
      await press(t, ok);
      expect(toggles, 0);
      await settle(t);
      await press(t, ok);
      expect(toggles, 1);
    });
  });

  testWidgets('the pointer reaches the same controls, at once', (t) async {
    withLearn = true;
    skipIn = Duration.zero;
    await pump(t);
    final TestGesture mouse = await pointer(t);
    await click(t, mouse, learn);
    expect((skips, toggles, learns), (0, 0, 1));
    expect(ringOn(t, learn), isTrue);
    await click(t, mouse, play);
    expect((skips, toggles, learns), (0, 1, 1));
    expect(ringOn(t, play), isTrue);
    await mouse.moveTo(t.getCenter(skip));
    await t.pump();
    expect(ringOn(t, skip), isTrue);
    expect(ringOn(t, play), isFalse);
    await click(t, mouse, skip);
    expect((skips, toggles, learns), (1, 1, 1));
  });

  testWidgets('a click on "Skip in 5" or on the bar does nothing', (t) async {
    skipIn = s(5);
    await pump(t);
    final TestGesture mouse = await pointer(t);
    await click(t, mouse, find.text('Skip in 5'));
    await click(t, mouse, find.byType(PlayerProgress));
    expect((skips, toggles, learns), (0, 0, 0));
    expect(ringOn(t, play), isTrue);
  });

  testWidgets('screen readers hear the controls, the time and the progress', (
    t,
  ) async {
    final SemanticsHandle semantics = t.ensureSemantics();
    count = 2;
    position = s(3);
    withLearn = true;
    skipIn = s(5);
    await pump(t);
    SemanticsNode label(String text) =>
        t.getSemantics(find.bySemanticsLabel(text));
    expect(label('Pause'), isSemantics(isButton: true, isFocused: true));
    expect(label('Learn more'), isSemantics(isButton: true, isFocused: false));
    expect(label('Ad 1 of 2'), isSemantics(isButton: false));
    expect(find.bySemanticsLabel('Time left 00:12'), findsOneWidget);
    expect(label('Skip in 5'), isSemantics(isButton: false));
    expect(label('Progress'), isSemantics(value: '20'));
    await change(t, () => skipIn = Duration.zero);
    expect(
      label('Skip ad'),
      isSemantics(isButton: true, isFocused: true, hasTapAction: true),
    );
    await change(t, () => paused = true);
    expect(label('Play'), isSemantics(isButton: true, hasTapAction: true));
    semantics.dispose();
  });

  for (final TextDirection direction in TextDirection.values) {
    testWidgets('${direction.name}: texts mirror, the progress does not', (
      t,
    ) async {
      skipIn = s(5);
      position = s(3);
      await pump(t, direction: direction);
      final double middle = t.getCenter(find.byType(TvAdControls)).dx;
      final bool ltr = direction == TextDirection.ltr;
      expect(t.getCenter(find.text('Ad')).dx < middle, ltr);
      expect(t.getCenter(find.text('Skip in 5')).dx > middle, ltr);
      // The buttons end where the progress bar ends.
      await change(t, () => skipIn = Duration.zero);
      final Rect progress = t.getRect(find.byType(PlayerProgress));
      ltr
          ? expect(t.getRect(skip).right, moreOrLessEquals(progress.right))
          : expect(t.getRect(skip).left, moreOrLessEquals(progress.left));
      // It fills from the left: the track first, then the part that was played.
      expect(
        find.byType(PlayerProgress),
        paints
          ..rect(rect: Offset.zero & progress.size)
          ..rect(
            rect:
                Offset.zero &
                Size(
                  progress.width *
                      t
                          .widget<PlayerProgress>(find.byType(PlayerProgress))
                          .value,
                  PlayerProgress.height,
                ),
          ),
      );
    });
  }

  for (final (Size size, double scale) in <(Size, double)>[
    (const Size(480, 270), 1),
    (const Size(960, 540), 1.5),
    (const Size(1920, 1080), 1),
  ]) {
    testWidgets('fits $size at text scale $scale', (t) async {
      useSize(t, size);
      number = count = 12;
      duration = const Duration(hours: 1);
      withLearn = loading = true;
      for (final Duration wait in <Duration>[s(100), Duration.zero]) {
        skipIn = wait;
        await pump(t, textScale: scale);
        expect(t.takeException(), isNull);
        final double margin = size.width == 480 ? 24 : 48;
        for (final Finder f in <Finder>[
          play,
          find.text('Ad 12 of 12'),
          find.text('1:00:00'),
          find.byType(Spinner),
          learn,
          wait == Duration.zero ? skip : find.text('Skip in 100'),
        ]) {
          final Rect r = t.getRect(f);
          expect(r.left, greaterThanOrEqualTo(margin - 0.01));
          expect(r.right, lessThanOrEqualTo(size.width - margin + 0.01));
          expect(r.bottom, lessThan(size.height - 24));
        }
        expect(
          t.getRect(find.byType(Spinner)).right,
          lessThanOrEqualTo(t.getRect(learn).left),
        );
        await t.pumpWidget(const SizedBox());
      }
    });
  }

  group('switching with TvPlayerControls', () {
    /// To the ad and back, twice; keys work on each side.
    Future<void> switches(WidgetTester t) async {
      for (int i = 0; i < 2; i++) {
        await change(t, () => ad = true);
        expect(focusName(), 'TvAdControls');
        final int before = toggles;
        await press(t, ok); // meant for the video
        expect(toggles, before);
        await press(t, LogicalKeyboardKey.mediaPlayPause);
        expect(toggles, before + 1);
        await settle(t);
        await press(t, ok);
        expect(toggles, before + 2);
        await change(t, () => ad = false);
        expect(focusName(), 'TvPlayerControls');
        h.isPlaying = true;
        await settle(t);
        await press(t, ok);
        expect(h.isPlaying, isFalse);
      }
    }

    testWidgets('focus moves along both ways', (t) async {
      ad = false;
      await pump(t);
      expect(focusName(), 'TvPlayerControls');
      await switches(t);
    });

    testWidgets('also after another widget of the screen had focus', (t) async {
      ad = false;
      final FocusNode other = FocusNode(debugLabel: 'other');
      addTearDown(other.dispose);
      await pump(
        t,
        before: <Widget>[
          TextButton(
            focusNode: other,
            onPressed: () {},
            child: const Text('b'),
          ),
        ],
      );
      other.requestFocus();
      await t.pump();
      expect(focusName(), 'other');
      Focus.of(t.element(find.byType(SizedBox).last)).requestFocus();
      await t.pump();
      expect(focusName(), 'TvPlayerControls');
      await switches(t);
      // Focus outside of them stays there.
      other.requestFocus();
      await t.pump();
      await change(t, () => ad = true);
      expect(focusName(), 'other');
      await change(t, () => ad = false);
      expect(focusName(), 'other');
    });

    testWidgets('from an open menu', (t) async {
      ad = false;
      await pump(t);
      await openMenu(t);
      expect(focusName(), 'TvPlayerMenu');
      await switches(t);
    });

    testWidgets('from an overlay, with the child kept', (t) async {
      ad = false;
      final GlobalKey video = GlobalKey();
      await pump(
        t,
        child: SizedBox.expand(key: video),
        overlays: <Widget>[
          TvNextUpCountdown(
            countdown: const Duration(minutes: 5),
            title: 'Episode 2',
            onPlayNext: () {},
            onCancel: () {},
          ),
        ],
      );
      expect(focusName(), 'TvNextUpCountdown');
      final Element element = t.element(find.byKey(video));
      await change(t, () => ad = true);
      expect(focusName(), 'TvAdControls');
      expect(t.element(find.byKey(video)), same(element));
      await change(t, () => ad = false);
      expect(focusName(), 'TvNextUpCountdown');
    });

    for (final bool toAd in <bool>[true, false]) {
      testWidgets('under a dialog the dialog keeps it, to the ad $toAd', (
        t,
      ) async {
        ad = !toAd;
        await pump(t);
        showDialog<void>(
          context: t.element(find.byType(StatefulBuilder)),
          builder: (_) => const Focus(
            autofocus: true,
            debugLabel: 'dialog',
            child: SizedBox(),
          ),
        ).ignore();
        await t.pumpAndSettle();
        expect(focusName(), 'dialog');
        await change(t, () => ad = toAd);
        expect(focusName(), 'dialog');
        t.state<NavigatorState>(find.byType(Navigator)).pop();
        await t.pumpAndSettle();
        expect(focusName(), toAd ? 'TvAdControls' : 'TvPlayerControls');
      });
    }

    testWidgets('presses to seek the video do not use the ad', (t) async {
      ad = false;
      withLearn = true;
      await pump(t);
      await press(t, right);
      await press(t, right);
      await change(t, () => ad = true);
      await press(t, right);
      await press(t, left);
      await press(t, right);
      await press(t, ok);
      expect((learns, toggles), (0, 0));
      expect(ringOn(t, play), isTrue);
      await settle(t);
      await press(t, right);
      await press(t, ok);
      expect(learns, 1);
    });

    testWidgets('a second OK on the countdown does not pause the ad', (
      t,
    ) async {
      ad = false;
      await pump(
        t,
        overlays: <Widget>[
          TvNextUpCountdown(
            countdown: const Duration(minutes: 5),
            title: 'Episode 2',
            onPlayNext: () => rebuild(() => ad = true),
            onCancel: () {},
          ),
        ],
      );
      await settle(t);
      await press(t, ok);
      expect(focusName(), 'TvAdControls');
      await press(t, ok);
      expect((toggles, paused), (0, false));
    });

    for (final bool handler in <bool>[true, false]) {
      testWidgets('a Back to close the menu does not leave, onBack $handler', (
        t,
      ) async {
        ad = false;
        withBack = handler;
        await pump(t);
        await openMenu(t);
        await change(t, () => ad = true);
        expect(await t.sendKeyEvent(back), isTrue);
        expect(backs, 0);
        await t.pump(const Duration(milliseconds: 900));
        expect(await t.sendKeyEvent(back), isTrue);
        expect(backs, 0);
        await t.pump(const Duration(milliseconds: 100));
        expect(await t.sendKeyEvent(back), handler);
        expect(backs, handler ? 1 : 0);
      });
    }

    testWidgets('ad controls for other ad controls use keys at once', (
      t,
    ) async {
      for (final int key in <int>[1, 2]) {
        await t.pumpWidget(
          MaterialApp(
            home: TvAdControls(
              key: ValueKey<int>(key),
              position: Duration.zero,
              onSkip: () {},
              onPlay: () {},
              onPause: () => calls.add('pause'),
              child: const SizedBox.expand(),
            ),
          ),
        );
        await t.pump();
        await press(t, ok);
        expect(calls.length, key);
      }
    });

    for (final bool flagged in <bool>[true, false]) {
      testWidgets('a Back held past the first second stays, flagged $flagged', (
        t,
      ) async {
        ad = false;
        withBack = false;
        int passed = 0;
        await t.pumpWidget(
          MaterialApp(
            home: Focus(
              onKeyEvent: (_, KeyEvent event) {
                if (event is! KeyUpEvent) passed++;
                return KeyEventResult.handled;
              },
              child: StatefulBuilder(
                builder: (BuildContext context, StateSetter setState) {
                  rebuild = setState;
                  return controls();
                },
              ),
            ),
          ),
        );
        await t.pump();
        await change(t, () => ad = true);
        await t.pump(const Duration(milliseconds: 900));
        if (flagged) {
          await t.sendKeyDownEvent(back);
          await t.pump(const Duration(milliseconds: 500));
          await t.sendKeyRepeatEvent(back);
          await t.sendKeyRepeatEvent(back);
          await t.sendKeyUpEvent(back);
        } else {
          await Remote(t).hold(back);
        }
        expect(passed, 0);
        await press(t, back);
        expect(passed, 1);
      });
    }

    testWidgets('clicks and media keys use the ad at once', (t) async {
      ad = false;
      withLearn = true;
      await pump(t);
      await change(t, () => ad = true);
      await press(t, LogicalKeyboardKey.mediaPause);
      await press(t, LogicalKeyboardKey.mediaPlay);
      expect(calls, <String>['pause', 'play']);
      final TestGesture mouse = await pointer(t);
      await click(t, mouse, learn);
      expect(learns, 1);
      await click(t, mouse, play);
      expect(calls.length, 3);
    });

    /// In an AnimatedSwitcher the old controls stay for a while.
    Future<void> pumpSwitcher(
      WidgetTester t, {
      AnimatedSwitcherTransitionBuilder transition =
          AnimatedSwitcher.defaultTransitionBuilder,
    }) async {
      final FocusNode other = FocusNode(debugLabel: 'other');
      addTearDown(other.dispose);
      ad = false;
      await t.pumpWidget(
        MaterialApp(
          home: Column(
            children: <Widget>[
              TextButton(
                focusNode: other,
                onPressed: () {},
                child: const Text('b'),
              ),
              Expanded(
                child: StatefulBuilder(
                  builder: (BuildContext context, StateSetter setState) {
                    rebuild = setState;
                    return AnimatedSwitcher(
                      duration: const Duration(milliseconds: 400),
                      transitionBuilder: transition,
                      // Without keys a fade drops the old child at once.
                      child: KeyedSubtree(
                        key: ValueKey<bool>(ad),
                        child: controls(
                          child: const SizedBox.expand(key: ValueKey<int>(1)),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
      other.requestFocus();
      await t.pump();
      Focus.of(t.element(find.byKey(const ValueKey<int>(1)))).requestFocus();
      await t.pump();
      expect(focusName(), 'TvPlayerControls');
    }

    testWidgets('a fade between them: the new ones get the keys', (t) async {
      await pumpSwitcher(t);
      for (int i = 0; i < 2; i++) {
        await change(t, () => ad = true);
        await t.pump(const Duration(milliseconds: 100));
        expect(find.byType(TvPlayerControls), findsOneWidget); // fading
        expect(focusName(), 'TvAdControls');
        final int before = toggles;
        await press(t, LogicalKeyboardKey.mediaPlayPause);
        expect(toggles, before + 1);
        await press(t, ok);
        expect(toggles, before + 1);
        await t.pump(const Duration(seconds: 1));
        await t.pump();
        expect(find.byType(TvPlayerControls), findsNothing);
        expect(focusName(), 'TvAdControls');

        h.isPlaying = true;
        await change(t, () => ad = false);
        await t.pump(const Duration(milliseconds: 100));
        expect(find.byType(TvAdControls), findsOneWidget); // fading
        expect(focusName(), 'TvPlayerControls');
        await press(t, ok);
        expect(h.isPlaying, isTrue);
        await t.pump(const Duration(seconds: 1));
        await t.pump();
        expect(find.byType(TvAdControls), findsNothing);
        expect(focusName(), 'TvPlayerControls');
        await press(t, ok);
        expect(h.isPlaying, isFalse);
      }
    });

    Widget slide(Widget child, Animation<double> a) => SlideTransition(
      position: a.drive(
        Tween<Offset>(begin: const Offset(3, 0), end: Offset.zero),
      ),
      child: child,
    );

    /// Lets [milliseconds] pass in frames, as on a screen.
    Future<void> run(WidgetTester t, int milliseconds) async {
      for (int at = 0; at < milliseconds; at += 20) {
        await t.pump(const Duration(milliseconds: 20));
      }
    }

    testWidgets('a slide between them: they get the keys in the end', (
      t,
    ) async {
      await pumpSwitcher(t, transition: slide);
      for (final bool toAd in <bool>[true, false]) {
        await change(t, () => ad = toAd);
        await run(t, 600);
        expect(focusName(), toAd ? 'TvAdControls' : 'TvPlayerControls');
      }
    });

    for (final (String name, AnimatedSwitcherTransitionBuilder transition)
        in <(String, AnimatedSwitcherTransitionBuilder)>[
          ('fade', AnimatedSwitcher.defaultTransitionBuilder),
          ('slide', slide),
        ]) {
      for (final bool toAd in <bool>[true, false]) {
        testWidgets('a $name turned round half way, to the ad $toAd', (
          t,
        ) async {
          await pumpSwitcher(t, transition: transition);
          if (!toAd) {
            await change(t, () => ad = true);
            await run(t, 600);
          }
          await change(t, () => ad = toAd);
          await run(t, 200);
          await change(t, () => ad = !toAd);
          await run(t, 600);
          expect(focusName(), toAd ? 'TvPlayerControls' : 'TvAdControls');
        });
      }
    }

    testWidgets('a player beside another does not get its focus later', (
      t,
    ) async {
      final FocusNode other = FocusNode(debugLabel: 'other');
      addTearDown(other.dispose);
      const Key first = ValueKey<int>(1);
      const Key second = ValueKey<int>(2);
      Future<void> show(List<Key> players) async {
        await t.pumpWidget(
          MaterialApp(
            home: Column(
              children: <Widget>[
                TextButton(
                  focusNode: other,
                  onPressed: () {},
                  child: const Text('b'),
                ),
                Expanded(
                  child: Row(
                    children: <Widget>[
                      for (final Key key in players)
                        Expanded(
                          key: key,
                          child: TvPlayerControls(
                            handle: Player(),
                            child: SizedBox.expand(
                              key: key == first
                                  ? const ValueKey<String>('in')
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
        await t.pump();
      }

      await show(<Key>[first]);
      other.requestFocus();
      await t.pump();
      Focus.of(
        t.element(find.byKey(const ValueKey<String>('in'))),
      ).requestFocus();
      await t.pump();
      expect(focusName(), 'TvPlayerControls');
      await show(<Key>[first, second]);
      await run(t, 1000);
      await show(<Key>[second]);
      expect(focusName(), 'other');
    });

    testWidgets('an ad beside another player leaves its focus alone', (
      t,
    ) async {
      ad = false;
      await t.pumpWidget(
        MaterialApp(
          home: Row(
            children: <Widget>[
              Expanded(
                child: TvPlayerControls(
                  handle: Player(),
                  child: const SizedBox.expand(),
                ),
              ),
              Expanded(
                child: StatefulBuilder(
                  builder: (BuildContext context, StateSetter setState) {
                    rebuild = setState;
                    return ad ? controls() : const SizedBox();
                  },
                ),
              ),
            ],
          ),
        ),
      );
      await t.pump();
      expect(focusName(), 'TvPlayerControls');
      await change(t, () => ad = true);
      expect(focusName(), 'TvPlayerControls');
    });

    testWidgets('new player controls leave focus in a kept child', (t) async {
      final FocusNode inner = FocusNode(debugLabel: 'inner');
      addTearDown(inner.dispose);
      final GlobalKey video = GlobalKey();
      Future<void> episode(int number) async {
        await t.pumpWidget(
          MaterialApp(
            home: TvPlayerControls(
              key: ValueKey<int>(number),
              handle: h,
              child: Focus(
                key: video,
                focusNode: inner,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
        await t.pump();
        await t.pump();
      }

      await episode(1);
      inner.requestFocus();
      await t.pump();
      await episode(2);
      expect(focusName(), 'inner');
    });

    testWidgets('a second OK after the last skip does not pause', (t) async {
      skipIn = Duration.zero;
      await pump(t);
      await settle(t);
      await press(t, ok);
      expect(skips, 1);
      await change(t, () => ad = false);
      await press(t, ok);
      expect(h.isPlaying, isTrue);
      await t.pump(const Duration(milliseconds: 900));
      await press(t, LogicalKeyboardKey.enter);
      expect(h.isPlaying, isTrue);
      await press(t, LogicalKeyboardKey.mediaPlayPause); // at once
      expect(h.isPlaying, isFalse);
      await press(t, LogicalKeyboardKey.mediaPlay);
      await t.pump(const Duration(milliseconds: 100));
      await press(t, ok);
      expect(h.isPlaying, isFalse);
    });

    testWidgets('nor does an OK as the ad ends by itself', (t) async {
      await pump(t);
      await t.pump(const Duration(seconds: 15)); // nothing pressed before
      await change(t, () => ad = false);
      await press(t, ok);
      expect((h.isPlaying, toggles), (true, 0));
      await settle(t);
      await press(t, ok);
      expect(h.isPlaying, isFalse);
    });

    testWidgets('new player controls for old ones use OK at once', (t) async {
      for (final Key key in <Key>[const ValueKey<int>(1), UniqueKey()]) {
        h.isPlaying = true;
        await t.pumpWidget(
          MaterialApp(
            home: TvPlayerControls(
              key: key,
              handle: h,
              child: const SizedBox.expand(),
            ),
          ),
        );
        await t.pump();
        await press(t, ok);
        expect(h.isPlaying, isFalse);
      }
    });

    testWidgets('without an ad before, OK works at once', (t) async {
      ad = false;
      await pump(t);
      await press(t, ok);
      expect(h.isPlaying, isFalse);
    });

    group('with a widget of the screen that had focus earlier', () {
      late FocusNode other;

      /// [body] shows the controls. Focus goes to `other`, then to them.
      Future<void> pumpAfterOther(WidgetTester t, WidgetBuilder body) async {
        other = FocusNode(debugLabel: 'other');
        addTearDown(other.dispose);
        await t.pumpWidget(
          MaterialApp(
            home: Column(
              children: <Widget>[
                TextButton(
                  focusNode: other,
                  autofocus: true,
                  onPressed: () {},
                  child: const Text('b'),
                ),
                Expanded(
                  child: StatefulBuilder(
                    builder: (BuildContext context, StateSetter setState) {
                      rebuild = setState;
                      return body(context);
                    },
                  ),
                ),
              ],
            ),
          ),
        );
        await t.pump();
        expect(focusName(), 'other');
        final TestGesture mouse = await pointer(t);
        await click(t, mouse, find.byType(StatefulBuilder));
        final Element at = t.element(find.byKey(const ValueKey<String>('in')));
        Focus.of(at).requestFocus();
        await t.pump();
        await t.pump();
      }

      const Widget inside = SizedBox.expand(key: ValueKey<String>('in'));

      testWidgets('two keys in a Stack', (t) async {
        ad = false;
        await pumpAfterOther(
          t,
          (_) => Stack(
            children: <Widget>[
              KeyedSubtree(
                key: ValueKey<bool>(ad),
                child: controls(child: inside),
              ),
            ],
          ),
        );
        expect(focusName(), 'TvPlayerControls');
        await switches(t);
      });

      for (final String from in <String>['TvPlayerMenu', 'TvNextUpCountdown']) {
        testWidgets('from a focused $from', (t) async {
          ad = false;
          await pumpAfterOther(
            t,
            (_) => controls(
              child: inside,
              overlays: <Widget>[
                if (from == 'TvNextUpCountdown')
                  TvNextUpCountdown(
                    countdown: const Duration(minutes: 5),
                    title: 'Episode 2',
                    onPlayNext: () {},
                    onCancel: () {},
                  ),
              ],
            ),
          );
          if (from == 'TvPlayerMenu') await openMenu(t);
          expect(focusName(), from);
          await change(t, () => ad = true);
          expect(focusName(), 'TvAdControls');
        });
      }

      for (final bool toAd in <bool>[true, false]) {
        testWidgets('under a dialog, to the ad $toAd', (t) async {
          ad = !toAd;
          final String now = toAd ? 'TvAdControls' : 'TvPlayerControls';
          await pumpAfterOther(t, (_) => controls(child: inside));
          showDialog<void>(
            context: t.element(find.byType(StatefulBuilder)),
            builder: (_) => const Focus(
              autofocus: true,
              debugLabel: 'dialog',
              child: SizedBox(),
            ),
          ).ignore();
          await t.pumpAndSettle();
          await change(t, () => ad = toAd);
          expect(focusName(), 'dialog');
          t.state<NavigatorState>(find.byType(Navigator)).pop();
          await t.pumpAndSettle();
          expect(focusName(), now);
        });
      }
    });

    testWidgets('from a focused widget in a kept child', (t) async {
      ad = false;
      skipIn = Duration.zero;
      final FocusNode inner = FocusNode(debugLabel: 'inner');
      addTearDown(inner.dispose);
      await pump(
        t,
        child: Focus(
          key: GlobalKey(),
          focusNode: inner,
          child: const SizedBox.expand(),
        ),
      );
      inner.requestFocus();
      await t.pump();
      await change(t, () => ad = true);
      expect(focusName(), 'TvAdControls');
      expect(ringOn(t, skip), isTrue);
    });

    testWidgets('an OK held through it does not use the skip button', (
      t,
    ) async {
      ad = false;
      skipIn = Duration.zero;
      await pump(t);
      final Remote remote = Remote(t);
      await remote.down(ok);
      expect(h.isPlaying, isFalse);
      await change(t, () => ad = true);
      await remote.stillHeld(ok, repeats: 20);
      expect(skips, 0);
    });
  });
}
