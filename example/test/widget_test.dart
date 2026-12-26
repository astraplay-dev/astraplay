import 'dart:async';
import 'dart:io';

import 'package:astraplay/astraplay.dart';
import 'package:astraplay_example/ad_demo.dart';
import 'package:astraplay_example/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// A player backend that is ready at once and plays nothing.
class _FakeBackend extends VideoPlayerPlatform {
  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => 0;

  // An async onCancel keeps cancel() inside the test's fake clock.
  final events = StreamController<VideoEvent>(onCancel: () async {});

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    events.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(seconds: 10),
        size: const Size(1920, 1080),
      ),
    );
    return events.stream;
  }

  @override
  Future<void> dispose(int playerId) async {}
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> play(int playerId) async {}
  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  double speed = 1;
  Duration position = Duration.zero;

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async =>
      this.speed = speed;
  @override
  Future<void> seekTo(int playerId, Duration position) async =>
      this.position = position;
  @override
  Future<Duration> getPosition(int playerId) async => position;
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
}

void main() {
  testWidgets('a remote can open the video, show the bar and leave', (t) async {
    VideoPlayerPlatform.instance = _FakeBackend();
    const bar = ValueKey<String>('tv-controls-bar');
    await t.pumpWidget(const ExampleApp());
    await t.pump();

    await t.sendKeyEvent(LogicalKeyboardKey.select);
    await t.pumpAndSettle();
    expect(find.byType(PlayerPage), findsOneWidget);
    expect(find.byType(VideoPlayer), findsOneWidget);

    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    expect(find.byKey(bar), findsOneWidget);

    await t.sendKeyEvent(LogicalKeyboardKey.escape); // hides the bar
    await t.pump();
    expect(find.byKey(bar), findsNothing);

    await t.sendKeyEvent(LogicalKeyboardKey.escape); // leaves the screen
    await t.pumpAndSettle();
    expect(find.byType(PlayerPage), findsNothing);

    // On the first screen Back is not handled.
    expect(await t.sendKeyEvent(LogicalKeyboardKey.escape), isFalse);
  });

  testWidgets('a remote can use the menu, the skip button and the countdown', (
    t,
  ) async {
    final backend = _FakeBackend();
    VideoPlayerPlatform.instance = backend;
    Future<void> press(LogicalKeyboardKey key) async {
      await t.sendKeyEvent(key);
      await t.pump();
      await t.pump();
    }

    await t.pumpWidget(const ExampleApp());
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.select);
    await t.pumpAndSettle();

    // Speed: from 1x to 1.25x.
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    expect(find.byType(TvPlayerMenu), findsOneWidget);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.select);
    expect(backend.speed, 1.25);
    await press(LogicalKeyboardKey.escape);
    expect(find.byType(TvPlayerMenu), findsNothing);

    // The player asks for the position twice a second at most.
    backend.position = const Duration(seconds: 2);
    await t.pump(const Duration(milliseconds: 500));
    await t.pump();
    expect(find.text('Skip intro'), findsOneWidget);
    await t.pump(const Duration(seconds: 1)); // too new to use OK
    await press(LogicalKeyboardKey.select);
    expect(backend.position, const Duration(seconds: 4));
    expect(find.text('Skip intro'), findsNothing);

    backend.position = const Duration(seconds: 8);
    await t.pump(const Duration(milliseconds: 500));
    await t.pump();
    expect(find.byType(TvNextUpCountdown), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    await press(LogicalKeyboardKey.select);
    expect(backend.position, Duration.zero);
    expect(find.byType(PlayerPage), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a remote can open the ads, learn more, skip and come back', (
    t,
  ) async {
    VideoPlayerPlatform.instance = _FakeBackend();
    Future<void> press(LogicalKeyboardKey key) async {
      await t.sendKeyEvent(key);
      await t.pump();
      await t.pump();
    }

    await t.pumpWidget(const ExampleApp());
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.select);
    await t.pumpAndSettle();
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    for (int i = 0; i < 3; i++) {
      await press(LogicalKeyboardKey.arrowRight); // the last section
    }
    await press(LogicalKeyboardKey.select);
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(AdBreak), findsOneWidget);
    expect(find.text('Ad 1 of 2'), findsOneWidget);

    expect(find.byType(TvPlayerControls), findsNothing);

    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.select); // learn more
    await t.pump(const Duration(seconds: 1));
    expect(find.text('About this ad'), findsOneWidget);
    await press(LogicalKeyboardKey.select); // close
    await t.pump(const Duration(seconds: 1));
    expect(find.text('About this ad'), findsNothing);

    for (int ad = 1; ad <= 2; ad++) {
      expect(find.text('Ad $ad of 2'), findsOneWidget);
      expect(find.text('Skip ad'), findsNothing);
      await t.pump(const Duration(seconds: 6));
      expect(find.text('Skip ad'), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
      await press(LogicalKeyboardKey.select);
    }
    // The video is back, with focus. OK right after the skip is not for it.
    expect(find.byType(AdBreak), findsNothing);
    expect(find.byType(PlayerPage), findsOneWidget);
    final player = t.widget<TvPlayerControls>(find.byType(TvPlayerControls));
    await t.pump();
    expect(player.handle.isPlaying, isTrue);
    await press(LogicalKeyboardKey.select);
    expect(player.handle.isPlaying, isTrue);
    await t.pump(const Duration(seconds: 1));
    await press(LogicalKeyboardKey.select);
    expect(player.handle.isPlaying, isFalse);
    await t.pumpWidget(const SizedBox());
  });

  // A browser pauses a video that leaves the page.
  testWidgets('the video stays in the tree, covered, while the ads play', (
    t,
  ) async {
    VideoPlayerPlatform.instance = _FakeBackend();
    Future<void> press(LogicalKeyboardKey key) async {
      await t.sendKeyEvent(key);
      await t.pump();
      await t.pump();
    }

    await t.pumpWidget(const ExampleApp());
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.select);
    await t.pumpAndSettle();
    final video = find.byType(VideoPlayer);
    final element = t.element(video);
    final state = t.state(video);

    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    for (int i = 0; i < 3; i++) {
      await press(LogicalKeyboardKey.arrowRight);
    }
    await press(LogicalKeyboardKey.select);
    for (int ad = 1; ad <= 2; ad++) {
      expect(find.byType(AdBreak), findsOneWidget);
      expect(video, findsOneWidget);
      expect(t.element(video), same(element));
      expect(t.state(video), same(state));
      final cover = find.ancestor(
        of: find.text('Pretend ad $ad'),
        matching: find.byWidgetPredicate(
          (Widget w) => w is ColoredBox && w.color == Colors.black,
        ),
      );
      expect(t.getRect(cover), t.getRect(find.byType(AdBreak)));
      // Painted after the video, so over it.
      final both = find.descendant(
        of: find.byType(AdBreak),
        matching: find.byWidgetPredicate(
          (Widget w) =>
              w is VideoPlayer || w is ColoredBox && w.color == Colors.black,
        ),
      );
      expect(t.widget(both.first), isA<VideoPlayer>());
      await t.pump(const Duration(seconds: 6));
      await t.pump(const Duration(seconds: 1));
      await press(LogicalKeyboardKey.select);
    }
    expect(find.byType(TvPlayerControls), findsOneWidget);
    expect(t.element(video), same(element));
    expect(t.state(video), same(state));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a cancelled countdown does not come back after the ads', (
    t,
  ) async {
    final backend = _FakeBackend();
    VideoPlayerPlatform.instance = backend;
    Future<void> press(LogicalKeyboardKey key) async {
      await t.sendKeyEvent(key);
      await t.pump();
      await t.pump();
    }

    Future<void> at(int seconds) async {
      backend.position = Duration(seconds: seconds);
      await t.pump(const Duration(milliseconds: 500));
      await t.pump();
    }

    await t.pumpWidget(const ExampleApp());
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.select);
    await t.pumpAndSettle();
    await at(8);
    expect(find.text('Next: the same video'), findsOneWidget);
    await press(LogicalKeyboardKey.escape);
    expect(find.text('Next: the same video'), findsNothing);

    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    for (int i = 0; i < 3; i++) {
      await press(LogicalKeyboardKey.arrowRight);
    }
    await press(LogicalKeyboardKey.select);
    for (int ad = 1; ad <= 2; ad++) {
      await t.pump(const Duration(seconds: 6));
      await t.pump(const Duration(seconds: 1));
      await press(LogicalKeyboardKey.select);
    }
    expect(find.byType(TvPlayerControls), findsOneWidget);
    await at(8);
    expect(find.text('Next: the same video'), findsNothing);

    // Watched again, it is offered again.
    await at(1);
    await at(8);
    expect(find.text('Next: the same video'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a seek shows a picture, and a later error is shown and logged', (
    t,
  ) async {
    final backend = _FakeBackend();
    VideoPlayerPlatform.instance = backend;
    final logs = <String>[];
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => logs.add('$message');
    try {
      rootBundle.clear(); // may hold a load of an earlier test's zone
      await t.pumpWidget(const ExampleApp());
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.select);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.pump();
      final picture = t.widget<SeekThumbnail>(find.byType(SeekThumbnail));
      expect('${picture.thumbnail.uri}', 'assets/thumbs.png');
      expect(t.takeException(), isNull);

      backend.events.addError(
        PlatformException(code: 'error', message: 'connection lost'),
      );
      await t.pump();
      await t.pump();
      expect(find.text('Cannot play: connection lost'), findsOneWidget);
      expect(logs, contains(startsWith('video_error')));
      await t.pumpWidget(const SizedBox());
    } finally {
      debugPrint = original;
    }
  });

  test('the doc pages show this code', () {
    final analytics = File('../doc/analytics.md').readAsStringSync();
    expect(analytics, contains(File('lib/analytics.dart').readAsStringSync()));

    // The usage block is main.dart without the extras: each of its lines is
    // there, in the same order.
    final page = File('../doc/getting-started.md').readAsStringSync();
    final start = page.indexOf("```dart\nimport 'dart:async';");
    expect(start, isNonNegative);
    final block = page.substring(start + 8, page.indexOf('```\n', start + 8));
    final lines = File('lib/main.dart').readAsLinesSync();
    var next = 0;
    for (final line in block.trimRight().split('\n')) {
      final found = lines.indexOf(line, next);
      expect(found, isNonNegative, reason: 'not in main.dart: "$line"');
      next = found + 1;
    }
  });
}
