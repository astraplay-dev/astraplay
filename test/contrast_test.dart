import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:astraplay/astraplay.dart';
import 'package:astraplay/src/controls/controls_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// The pixels of a frame.
class Frame {
  Frame(this.width, this._bytes);

  final int width;
  final ByteData _bytes;

  double luminance(double x, double y) {
    final int i = (y.floor() * width + x.floor()) * 4;
    return Color.fromARGB(
      255,
      _bytes.getUint8(i),
      _bytes.getUint8(i + 1),
      _bytes.getUint8(i + 2),
    ).computeLuminance();
  }

  /// The brightest pixel of [area], the worst one behind something white.
  double brightest(Rect area) {
    double most = 0;
    for (double y = area.top.ceilToDouble(); y < area.bottom; y++) {
      for (double x = area.left.ceilToDouble(); x < area.right; x++) {
        most = math.max(most, luminance(x, y));
      }
    }
    return most;
  }
}

double contrast(double a, double b) =>
    (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);

/// Small tiles in bright, dark and saturated colours.
class Busy extends CustomPainter {
  const Busy();

  static const List<Color> _colors = <Color>[
    Colors.white,
    Colors.black,
    Colors.yellow,
    Colors.blue,
    Colors.white,
    Colors.red,
    Colors.cyanAccent,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (int y = 0; y * 7 < size.height; y++) {
      for (int x = 0; x * 7 < size.width; x++) {
        canvas.drawRect(
          Rect.fromLTWH(x * 7, y * 7, 7, 7),
          Paint()..color = _colors[(x + 3 * y) % _colors.length],
        );
      }
    }
  }

  @override
  bool shouldRepaint(Busy old) => false;
}

void main() {
  final GlobalKey screen = GlobalKey();

  Future<Frame> frame(WidgetTester t) async => (await t.runAsync(() async {
    final RenderRepaintBoundary boundary =
        screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final ui.Image image = await boundary.toImage();
    final ByteData bytes = (await image.toByteData())!;
    final int width = image.width;
    image.dispose();
    return Frame(width, bytes);
  }))!;

  for (final Size size in const <Size>[
    Size(480, 270),
    Size(960, 540),
    Size(1920, 1080),
  ]) {
    for (final (String name, Widget picture) in <(String, Widget)>[
      ('white', const ColoredBox(color: Colors.white)),
      ('black', const ColoredBox(color: Colors.black)),
      ('a busy picture', const CustomPaint(painter: Busy())),
    ]) {
      testWidgets('the bar is easy to see over $name at $size', (t) async {
        useSize(t, size);
        await t.pumpWidget(
          RepaintBoundary(
            key: screen,
            child: MaterialApp(
              home: TvPlayerControls(
                handle: Player(), // at 0:30 of 2:00
                child: picture,
              ),
            ),
          ),
        );
        await t.pump();
        final Frame plain = await frame(t);
        await press(t, LogicalKeyboardKey.arrowUp);
        final Frame shown = await frame(t);

        final Map<String, double> labels = <String, double>{};
        for (final String text in <String>['00:30', '02:00']) {
          final Rect r = t.getRect(find.text(text));
          // The test font fills its boxes. Behind it is what is beside it.
          final double behind = math.max(
            shown.brightest(
              Rect.fromLTRB(r.left - 4, r.top, r.left - 1, r.bottom),
            ),
            shown.brightest(
              Rect.fromLTRB(r.right + 1, r.top, r.right + 4, r.bottom),
            ),
          );
          labels[text] = contrast(shown.brightest(r), behind);
        }

        final Rect p = t.getRect(find.byType(PlayerProgress));
        double above = 21;
        double below = 21;
        for (double x = p.left + 2; x < p.left + p.width / 4 - 2; x++) {
          final double played = shown.luminance(x, p.center.dy);
          above = math.min(
            above,
            contrast(played, shown.luminance(x, p.top.floorToDouble() - 1)),
          );
          below = math.min(
            below,
            contrast(played, shown.luminance(x, p.bottom.ceilToDouble())),
          );
        }
        final double track = contrast(
          shown.luminance(p.left + 4, p.center.dy),
          shown.luminance(p.right - 4, p.center.dy),
        );
        double trackAbove = 21;
        double trackBelow = 21;
        for (double x = p.left + p.width / 4 + 2; x < p.right - 2; x++) {
          final double unplayed = shown.luminance(x, p.center.dy);
          trackAbove = math.min(
            trackAbove,
            contrast(unplayed, shown.luminance(x, p.top.floorToDouble() - 1)),
          );
          trackBelow = math.min(
            trackBelow,
            contrast(unplayed, shown.luminance(x, p.bottom.ceilToDouble())),
          );
        }
        final String all =
            '$name $size: labels $labels, played/above $above, '
            'played/below $below, played/unplayed $track, '
            'unplayed/above $trackAbove, unplayed/below $trackBelow';
        expect(
          labels.values,
          everyElement(greaterThanOrEqualTo(4.5)),
          reason: all,
        );
        expect(above, greaterThanOrEqualTo(3), reason: all);
        expect(below, greaterThanOrEqualTo(3), reason: all);
        expect(track, greaterThanOrEqualTo(3), reason: all);
        expect(trackAbove, greaterThanOrEqualTo(3), reason: all);
        expect(trackBelow, greaterThanOrEqualTo(3), reason: all);

        // Hidden again, the picture is as it was.
        await press(t, LogicalKeyboardKey.escape);
        expect(find.byKey(bar), findsNothing);
        final Frame hidden = await frame(t);
        for (double y = 0; y < size.height; y += 3) {
          for (double x = 0; x < size.width; x += 11) {
            if (hidden.luminance(x, y) != plain.luminance(x, y)) {
              fail('the picture changed at $x, $y');
            }
          }
        }
      });
    }
  }

  Widget controls({
    required Color picture,
    List<Widget> overlays = const <Widget>[],
  }) => RepaintBoundary(
    key: screen,
    child: MaterialApp(
      home: TvPlayerControls(
        handle: Player(),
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
        overlays: overlays,
        child: ColoredBox(color: picture),
      ),
    ),
  );

  final TvNextUpCountdown countdown = TvNextUpCountdown(
    countdown: const Duration(minutes: 1),
    title: 'Episode 2',
    onPlayNext: () {},
    onCancel: () {},
  );

  for (final Color picture in <Color>[Colors.white, Colors.black]) {
    testWidgets('the ring of a focused overlay stands out over $picture', (
      t,
    ) async {
      await t.pumpWidget(
        controls(picture: picture, overlays: <Widget>[countdown]),
      );
      await t.pump();
      final Frame shown = await frame(t);
      final Rect pill = t.getRect(find.byType(TvNextUpCountdown));
      final double y = pill.center.dy;
      final double ring = shown.luminance(pill.left + 6, y);
      expect(contrast(ring, shown.luminance(pill.left + 2, y)), greaterThan(3));
      expect(
        contrast(ring, shown.luminance(pill.left + 9.5, y)),
        greaterThan(3),
      );
      final double x = pill.center.dx;
      expect(
        contrast(
          shown.luminance(x, pill.top + 6),
          shown.luminance(x, pill.top + 2),
        ),
        greaterThan(3),
      );
    });
  }

  testWidgets('no overlay shows through the open menu', (t) async {
    final List<Frame> frames = <Frame>[];
    late Rect panel;
    for (final List<Widget> overlays in <List<Widget>>[
      const <Widget>[],
      <Widget>[countdown],
    ]) {
      await t.pumpWidget(controls(picture: Colors.black, overlays: overlays));
      await t.pump();
      await openMenu(t);
      frames.add(await frame(t));
      panel = t.getRect(find.byType(SingleChildScrollView));
      await t.pumpWidget(const SizedBox());
    }
    for (double y = panel.top; y < panel.bottom; y += 2) {
      for (double x = panel.left + 1; x < panel.right; x += 3) {
        if (frames[0].luminance(x, y) != frames[1].luminance(x, y)) {
          fail('the countdown shows at $x, $y');
        }
      }
    }
  });

  for (final Size size in const <Size>[
    Size(480, 270),
    Size(960, 540),
    Size(1920, 1080),
  ]) {
    for (final (String name, Widget picture) in <(String, Widget)>[
      ('white', const ColoredBox(color: Colors.white)),
      ('black', const ColoredBox(color: Colors.black)),
      ('a busy picture', const CustomPaint(painter: Busy())),
    ]) {
      testWidgets('the ad bar is easy to see over $name at $size', (t) async {
        useSize(t, size);
        Future<Frame> show(Duration skipIn, {bool learnMore = false}) async {
          await t.pumpWidget(
            RepaintBoundary(
              key: screen,
              child: MaterialApp(
                home: TvAdControls(
                  adCount: 2,
                  position: const Duration(seconds: 5),
                  duration: const Duration(seconds: 20),
                  skipIn: skipIn,
                  onSkip: () {},
                  onPlay: () {},
                  onPause: () {},
                  onLearnMore: learnMore ? () {} : null,
                  child: picture,
                ),
              ),
            ),
          );
          await t.pump();
          await t.pump();
          return frame(t);
        }

        /// The least contrast of [text] with what is beside it.
        double read(Frame f, String text) {
          final Rect r = t.getRect(find.text(text));
          // The test font fills its boxes.
          final double ink = f.luminance(r.left + r.height / 2, r.center.dy);
          double least = 21;
          for (double y = r.top; y < r.bottom; y++) {
            for (final double x in <double>[r.left - 3, r.right + 2]) {
              least = math.min(least, contrast(ink, f.luminance(x, y)));
            }
          }
          return least;
        }

        final Frame waiting = await show(const Duration(seconds: 5));
        for (final String text in <String>['Ad 1 of 2', '00:15', 'Skip in 5']) {
          expect(read(waiting, text), greaterThanOrEqualTo(4.5), reason: text);
        }
        // The ring on play/pause, at its top.
        final Rect ring = t.getRect(
          find.byKey(const ValueKey<String>('tv-ad-playpause')),
        );
        final double x = ring.center.dx;
        final double white = waiting.luminance(x, ring.top + 2);
        for (final double y in <double>[ring.top - 2, ring.top + 6]) {
          expect(
            contrast(white, waiting.luminance(x, y)),
            greaterThanOrEqualTo(3),
          );
        }

        final Rect p = t.getRect(find.byType(PlayerProgress));
        final double played = waiting.luminance(p.left + 4, p.center.dy);
        final double rest = waiting.luminance(p.right - 4, p.center.dy);
        expect(contrast(played, rest), greaterThanOrEqualTo(3));
        for (double x = p.left + 2; x < p.right - 2; x++) {
          for (final double y in <double>[
            p.top.floorToDouble() - 1,
            p.bottom.ceilToDouble(),
          ]) {
            expect(
              contrast(
                waiting.luminance(x, p.center.dy),
                waiting.luminance(x, y),
              ),
              greaterThanOrEqualTo(3),
              reason: 'the progress bar at $x, $y',
            );
          }
        }

        final Frame skippable = await show(Duration.zero, learnMore: true);
        for (final String text in <String>['Learn more', 'Skip ad']) {
          expect(read(skippable, text), greaterThanOrEqualTo(4.5));
        }
        final Rect pill = t.getRect(
          find.byKey(const ValueKey<String>('tv-ad-skip')),
        );
        final double scale =
            pill.height /
            t.getSize(find.byKey(const ValueKey<String>('tv-ad-skip'))).height;
        final double y = pill.center.dy;
        for (final double x in <double>[2, 9.5]) {
          expect(
            contrast(
              skippable.luminance(pill.left + 6 * scale, y),
              skippable.luminance(pill.left + x * scale, y),
            ),
            greaterThanOrEqualTo(3),
          );
        }
      });
    }
  }
}
