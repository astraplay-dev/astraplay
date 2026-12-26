import 'dart:async';

import 'package:astraplay/astraplay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';

import 'support.dart';

/// A controller without a platform, whose seeks end when the test says so.
class FakeController extends VideoPlayerController {
  FakeController() : super.networkUrl(Uri.parse('https://example.com/a.mp4')) {
    at(20);
  }

  final List<int> seeks = <int>[];
  Completer<void> slow = Completer<void>();

  void at(int seconds) => value = VideoPlayerValue(
    duration: const Duration(minutes: 2),
    position: Duration(seconds: seconds),
    isInitialized: true,
    isPlaying: true,
  );

  @override
  Future<void> seekTo(Duration position) {
    seeks.add(position.inSeconds);
    return slow.future;
  }
}

void main() {
  late FakeController c;
  late StateSetter rebuild;

  /// Creates new handles in every build.
  Future<void> pump(WidgetTester t, {bool skip = false}) async {
    c = FakeController();
    addTearDown(c.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            rebuild = setState;
            return TvPlayerControls(
              handle: VideoControllerHandle(c),
              overlays: <Widget>[
                if (skip)
                  TvSkipButton(
                    handle: VideoControllerHandle(c),
                    from: const Duration(seconds: 10),
                    to: const Duration(seconds: 60),
                    label: 'Skip intro',
                  ),
              ],
              child: const SizedBox.expand(),
            );
          },
        ),
      ),
    );
    await t.pump();
  }

  test('handles are equal for the same controller only', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final FakeController a = FakeController();
    final FakeController b = FakeController();
    expect(VideoControllerHandle(a), VideoControllerHandle(a));
    expect(
      VideoControllerHandle(a).hashCode,
      VideoControllerHandle(a).hashCode,
    );
    expect(VideoControllerHandle(a), isNot(VideoControllerHandle(b)));
  });

  testWidgets('a handle made in build does not reset the seeking', (t) async {
    await pump(t);
    for (int i = 0; i < 3; i++) {
      await press(t, LogicalKeyboardKey.arrowRight);
      rebuild(() {});
      await t.pump();
    }
    expect(find.text('00:50'), findsOneWidget);
    expect(c.seeks, <int>[30]);
    c.slow.complete();
    await t.pump();
    await t.pump();
    expect(c.seeks, <int>[30, 50]);
    c.at(50);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('nor does it bring the skip button back', (t) async {
    await pump(t, skip: true);
    await pressOk(t);
    expect(c.seeks, <int>[60]);
    rebuild(() {});
    await t.pump();
    await t.pump();
    expect(find.text('Skip intro'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
