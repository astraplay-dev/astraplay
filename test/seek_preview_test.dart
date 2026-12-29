import 'dart:ui' as ui;

import 'package:astraplay/astraplay.dart';
import 'package:astraplay/src/controls/controls_bar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

base class Handle extends TvPlaybackHandle with ChangeNotifier {
  @override
  bool isPlaying = true;
  @override
  Duration position = const Duration(seconds: 30);
  @override
  Duration duration = const Duration(minutes: 2);
  bool fail = false;

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> seekTo(Duration p) async {
    if (fail) throw StateError('no seek');
    position = p;
    notifyListeners();
  }
}

/// One 160x90 tile every ten seconds, with no thumbnail from 1:40 to 1:50.
final ThumbnailTrack track = ThumbnailTrack.parse(
  <String>[
    'WEBVTT',
    for (int i = 0; i < 12; i++)
      if (i != 10)
        '\n${_time(i * 10)} --> ${_time(i * 10 + 10)}\n'
            'sheet.jpg#xywh=${i * 160},0,160,90',
  ].join('\n'),
  baseUrl: Uri.parse('https://cdn.example.com/thumbs.vtt'),
);

String _time(int s) =>
    '${(s ~/ 60).toString().padLeft(2, '0')}:'
    '${(s % 60).toString().padLeft(2, '0')}.000';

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
  late Handle h;
  final Finder preview = find.byType(SeekThumbnail);

  Widget app({
    TvPlaybackHandle? handle,
    ThumbnailTrack? thumbnails,
    TextDirection direction = TextDirection.ltr,
  }) => MaterialApp(
    home: Directionality(
      textDirection: direction,
      child: TvPlayerControls(
        handle: handle ?? h,
        thumbnails: thumbnails,
        child: const SizedBox.expand(),
      ),
    ),
  );

  Future<void> pump(
    WidgetTester t, {
    Duration position = const Duration(seconds: 30),
    TextDirection direction = TextDirection.ltr,
  }) async {
    h = Handle()..position = position;
    await t.pumpWidget(app(thumbnails: track, direction: direction));
    await t.pump();
  }

  Future<void> press(WidgetTester t, LogicalKeyboardKey key) async {
    await t.sendKeyEvent(key);
    await t.pump();
  }

  Future<void> right(WidgetTester t) => press(t, LogicalKeyboardKey.arrowRight);
  Future<void> left(WidgetTester t) => press(t, LogicalKeyboardKey.arrowLeft);

  Duration shown(WidgetTester t) =>
      t.widget<SeekThumbnail>(preview).thumbnail.start;

  /// Where on the screen the progress bar draws [seconds] of two minutes.
  double xOf(WidgetTester t, int seconds) {
    final Rect bar = t.getRect(find.byType(PlayerProgress));
    return bar.left + bar.width * seconds / 120;
  }

  testWidgets('thumbnailImageProvider loads the pictures', (t) async {
    h = Handle();
    final List<Uri> asked = <Uri>[];
    ImageProvider load(Uri uri) {
      asked.add(uri);
      return MemoryImage(Uint8List(0));
    }

    await t.pumpWidget(
      MaterialApp(
        home: TvPlayerControls(
          handle: h,
          thumbnails: track,
          thumbnailImageProvider: load,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await t.pump();
    await right(t);
    expect(asked, contains(Uri.parse('https://cdn.example.com/sheet.jpg')));
    expect(t.takeException(), isNull);
  });

  testWidgets('without thumbnails there is no preview', (t) async {
    h = Handle();
    await t.pumpWidget(app());
    await t.pump();
    await right(t);
    expect(preview, findsNothing);
  });

  testWidgets('a seek shows the target above the bar, a plain show does not', (
    t,
  ) async {
    await pump(t);
    await press(t, LogicalKeyboardKey.arrowUp);
    expect(preview, findsNothing);
    await right(t);
    expect(shown(t), const Duration(seconds: 40));
    await right(t);
    expect(shown(t), const Duration(seconds: 50));
    expect(t.getCenter(preview).dx, moreOrLessEquals(xOf(t, 50)));
    expect(
      t.getRect(preview).bottom,
      lessThanOrEqualTo(t.getRect(find.byType(PlayerProgress)).top),
    );
  });

  testWidgets('the preview goes shortly after the last seek; the bar stays', (
    t,
  ) async {
    await pump(t);
    await right(t);
    await t.pump(const Duration(seconds: 1));
    await right(t);
    await t.pump(const Duration(seconds: 1));
    expect(preview, findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    expect(preview, findsNothing);
    expect(find.byKey(const ValueKey('tv-controls-bar')), findsOneWidget);
  });

  testWidgets('the preview stays inside the margins of the bar', (t) async {
    await pump(t, position: const Duration(seconds: 10));
    await left(t);
    final Rect progress = t.getRect(find.byType(PlayerProgress));
    expect(progress.left, greaterThan(0));
    expect(t.getRect(preview).left, progress.left);
    for (int i = 0; i < 12; i++) {
      await right(t);
    }
    expect(shown(t), const Duration(seconds: 110));
    expect(t.getRect(preview).right, progress.right);
  });

  testWidgets('in RTL the preview follows the left-to-right bar', (t) async {
    await pump(t, direction: TextDirection.rtl);
    await right(t);
    expect(t.getCenter(preview).dx, moreOrLessEquals(xOf(t, 40)));
    expect(t.getCenter(preview).dx, lessThan(400));
  });

  testWidgets('no preview in a gap between cues', (t) async {
    await pump(t, position: const Duration(seconds: 80));
    await right(t);
    expect(preview, findsOneWidget);
    await right(t); // 1:40
    expect(preview, findsNothing);
    await right(t); // 1:50
    expect(shown(t), const Duration(seconds: 110));
  });

  testWidgets('no preview while the duration is unknown', (t) async {
    await pump(t);
    h.duration = Duration.zero;
    await right(t);
    expect(preview, findsNothing);
  });

  testWidgets('Back hides the preview with the bar, and it stays hidden', (
    t,
  ) async {
    await pump(t);
    await right(t);
    await press(t, LogicalKeyboardKey.escape);
    await press(t, LogicalKeyboardKey.arrowUp);
    expect(preview, findsNothing);
  });

  testWidgets('a failed seek takes the preview away', (t) async {
    final List<String> logs = await logged(() async {
      await pump(t);
      h.fail = true;
      await right(t);
      await t.pump();
      expect(preview, findsNothing);
    });
    expect(logs, <Matcher>[contains('seek failed: Bad state: no seek')]);
  });

  testWidgets('a new handle takes the preview away', (t) async {
    await pump(t);
    await right(t);
    await t.pumpWidget(app(handle: Handle(), thumbnails: track));
    expect(preview, findsNothing);
  });

  testWidgets('the pointer buttons show it too', (t) async {
    await pump(t);
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(10, 10));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(const Offset(200, 200));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('tv-controls-rewind')));
    await t.pump();
    expect(shown(t), const Duration(seconds: 20));
  });

  testWidgets('presses reuse the same image and sheet provider', (t) async {
    await pump(t);
    final Finder image = find.descendant(
      of: preview,
      matching: find.byType(Image),
    );
    await right(t);
    final Element first = t.element(image);
    final ImageProvider provider = t.widget<Image>(image).image;
    expect(provider, const NetworkImage('https://cdn.example.com/sheet.jpg'));
    await right(t);
    expect(t.element(image), same(first));
    expect(t.widget<Image>(image).image, provider);
  });

  group('the preview fits the player', () {
    final Finder progressBar = find.byType(PlayerProgress);

    /// A track of one tile, [width] by [height], for the whole video.
    ThumbnailTrack tiles(int width, int height) => ThumbnailTrack.parse(
      'WEBVTT\n\n00:00.000 --> 02:00.000\n'
      'sheet.jpg#xywh=0,0,$width,$height',
      baseUrl: Uri.parse('https://cdn.example.com/thumbs.vtt'),
    );

    Future<void> show(
      WidgetTester t,
      Size player,
      ThumbnailTrack thumbnails,
    ) async {
      t.view.physicalSize = player;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      h = Handle();
      await t.pumpWidget(app(thumbnails: thumbnails));
      await t.pump();
      await right(t);
      expect(t.takeException(), isNull);
    }

    /// Presses [key] often enough to reach that end of the video.
    Future<void> toEnd(WidgetTester t, LogicalKeyboardKey key) async {
      for (int i = 0; i < 12; i++) {
        await press(t, key);
      }
      expect(t.takeException(), isNull);
    }

    for (final (name, player, tile, size) in <(String, Size, Size, Size)>[
      (
        'a 9:16 tile at 960x540',
        const Size(960, 540),
        const Size(90, 160),
        const Size(101.25, 180),
      ),
      (
        'a 16:9 tile at 480x270',
        const Size(480, 270),
        const Size(160, 90),
        const Size(160, 90),
      ),
    ]) {
      testWidgets(name, (t) async {
        await show(t, player, tiles(tile.width.toInt(), tile.height.toInt()));
        Rect rect = t.getRect(preview);
        expect(rect.size.width, moreOrLessEquals(size.width));
        expect(rect.size.height, moreOrLessEquals(size.height));
        expect(rect.center.dx, moreOrLessEquals(xOf(t, 40)));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(t.getRect(progressBar).top));

        await toEnd(t, LogicalKeyboardKey.arrowLeft);
        final Rect progress = t.getRect(progressBar);
        expect(t.getRect(preview).left, moreOrLessEquals(progress.left));
        await toEnd(t, LogicalKeyboardKey.arrowRight);
        expect(t.getRect(preview).right, moreOrLessEquals(progress.right));
      });
    }

    testWidgets('only as high as the room above the bar', (t) async {
      await show(t, const Size(960, 220), tiles(160, 90));
      final Rect rect = t.getRect(preview);
      expect(rect.height, lessThanOrEqualTo(220 / 3));
      expect(rect.top, greaterThanOrEqualTo(0));
    });

    testWidgets('and is left out when there is no sensible room', (t) async {
      await show(t, const Size(960, 180), tiles(160, 90));
      expect(preview, findsNothing);
    });

    for (final (String name, int width, int height, Size size)
        in <(String, int, int, Size)>[
          ('portrait', 90, 160, const Size(101.25, 180)),
          ('large portrait', 900, 1600, const Size(101.25, 180)),
          ('landscape', 320, 180, const Size(240, 135)),
          ('small landscape', 32, 18, const Size(240, 135)),
        ]) {
      testWidgets('a $name image without a region gets a box of its shape', (
        t,
      ) async {
        final ui.Image image = (await t.runAsync(
          () => createTestImage(width: width, height: height),
        ))!;
        const NetworkImage sheet = NetworkImage(
          'https://cdn.example.com/whole.jpg',
        );
        imageCache.putIfAbsent(
          sheet,
          () => OneFrameImageStreamCompleter(
            SynchronousFuture<ImageInfo>(ImageInfo(image: image)),
          ),
        );
        addTearDown(imageCache.clear);
        await show(
          t,
          const Size(960, 540),
          ThumbnailTrack.parse(
            'WEBVTT\n\n00:00.000 --> 02:00.000\nwhole.jpg',
            baseUrl: Uri.parse('https://cdn.example.com/thumbs.vtt'),
          ),
        );
        final Rect rect = t.getRect(preview);
        expect(rect.width, moreOrLessEquals(size.width));
        expect(rect.height, moreOrLessEquals(size.height));
        expect(rect.center.dx, moreOrLessEquals(xOf(t, 40)));
        expect(rect.bottom, lessThanOrEqualTo(t.getRect(progressBar).top));
        await toEnd(t, LogicalKeyboardKey.arrowLeft);
        final Rect progress = t.getRect(progressBar);
        expect(t.getRect(preview).left, moreOrLessEquals(progress.left));
        await toEnd(t, LogicalKeyboardKey.arrowRight);
        expect(t.getRect(preview).right, moreOrLessEquals(progress.right));
      });
    }
  });

  testWidgets('at the very end the last thumbnail shows', (t) async {
    await pump(t, position: const Duration(seconds: 115));
    await right(t);
    expect(shown(t), const Duration(seconds: 110));
  });

  for (final (String cueEnd, bool shows) in <(String, bool)>[
    ('01:59.500', true),
    ('01:59.000', true),
    ('01:58.999', false),
  ]) {
    testWidgets('at the end, a last cue that ends at $cueEnd', (t) async {
      h = Handle()..position = const Duration(seconds: 115);
      final ThumbnailTrack early = ThumbnailTrack.parse(
        'WEBVTT\n\n00:00.000 --> $cueEnd\nsheet.jpg#xywh=0,0,160,90',
        baseUrl: Uri.parse('https://cdn.example.com/thumbs.vtt'),
      );
      await t.pumpWidget(app(thumbnails: early));
      await t.pump();
      await right(t);
      expect(preview, shows ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('at the end, a short last cue that ends early', (t) async {
    h = Handle()..position = const Duration(seconds: 115);
    final ThumbnailTrack early = ThumbnailTrack.parse(
      'WEBVTT\n\n00:00.000 --> 01:59.200\nsheet.jpg#xywh=0,0,160,90\n\n'
      '01:59.200 --> 01:59.600\nsheet.jpg#xywh=160,0,160,90',
      baseUrl: Uri.parse('https://cdn.example.com/thumbs.vtt'),
    );
    await t.pumpWidget(app(thumbnails: early));
    await t.pump();
    await right(t);
    expect(shown(t), const Duration(milliseconds: 119200));
  });

  for (final (Size size, double scale) in <(Size, double)>[
    (const Size(480, 270), 1),
    (const Size(960, 540), 1.5),
  ]) {
    testWidgets('the bar fits $size at text scale $scale', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      h = Handle()..duration = const Duration(hours: 2);
      await t.pumpWidget(
        MediaQuery.withClampedTextScaling(minScaleFactor: scale, child: app()),
      );
      await t.pump();
      await right(t);
      expect(t.takeException(), isNull);
      expect(
        t.getRect(find.text('2:00:00')).right,
        lessThanOrEqualTo(size.width),
      );
      expect(t.getRect(find.text('00:40')).left, greaterThanOrEqualTo(0));
    });
  }
}
