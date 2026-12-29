import 'package:astraplay/astraplay.dart';
import 'package:astraplay/src/controls/controls_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// Counts how often it is built and painted.
class Counter extends StatelessWidget {
  Counter({super.key});

  final Counts counts = Counts();

  @override
  Widget build(BuildContext context) {
    counts.builds++;
    return CustomPaint(painter: counts, child: const SizedBox(height: 20));
  }
}

class Counts extends CustomPainter {
  int builds = 0;
  int paints = 0;

  @override
  void paint(Canvas canvas, Size size) => paints++;

  @override
  bool shouldRepaint(Counts old) => true;
}

/// Counts how often the menu reads the title, once per build of its rows.
class CountingSection extends PlayerMenuSection {
  CountingSection()
    : super(
        id: 's',
        title: 'Speed',
        options: const <PlayerMenuOption>[
          PlayerMenuOption(id: 'a', label: 'a'),
        ],
        onSelect: (_) {},
      );

  int builds = 0;

  @override
  String get title {
    builds++;
    return super.title;
  }
}

void main() {
  for (final bool menuOpen in <bool>[false, true]) {
    testWidgets('a new position redraws only the bar and the preview, '
        'menu ${menuOpen ? 'open' : 'closed'}', (t) async {
      final Player h = Player();
      final Counter child = Counter();
      final Counter overlay = Counter();
      final Counter outside = Counter();
      final CountingSection section = CountingSection();
      await t.pumpWidget(
        MaterialApp(
          home: Column(
            children: <Widget>[
              outside,
              Expanded(
                child: TvPlayerControls(
                  handle: h,
                  thumbnails: ThumbnailTrack.parse(
                    'WEBVTT\n\n00:00.000 --> 02:00.000\nsheet.jpg',
                    baseUrl: Uri.parse('https://cdn.example.com/thumbs.vtt'),
                  ),
                  menu: <PlayerMenuSection>[section],
                  overlays: <Widget>[SizedBox(width: 50, child: overlay)],
                  child: child,
                ),
              ),
            ],
          ),
        ),
      );
      await t.pump();
      await press(t, LogicalKeyboardKey.arrowRight);
      if (menuOpen) await press(t, LogicalKeyboardKey.arrowDown);
      expect(find.byType(TvPlayerMenu), menuOpen ? findsOne : findsNothing);
      expect(find.byType(SeekThumbnail), findsOneWidget);
      expect(find.text('00:40'), findsOneWidget);

      List<int> counts() => <int>[
        for (final Counter c in <Counter>[child, overlay, outside]) ...<int>[
          c.counts.builds,
          c.counts.paints,
        ],
        section.builds,
      ];
      final List<int> before = counts();
      final List<RenderObject> painted = <RenderObject>[];
      debugOnProfilePaint = painted.add;
      try {
        for (int i = 41; i < 45; i++) {
          h.at(i);
          await t.pump();
          expect(find.text('00:$i'), findsOneWidget);
        }
      } finally {
        debugOnProfilePaint = null;
      }
      expect(counts(), before);
      final RenderObject progress = t.renderObject(find.byType(PlayerProgress));
      bool within(RenderObject? r, RenderObject ancestor) {
        while (r != null && r != ancestor) {
          r = r.parent;
        }
        return r != null;
      }

      expect(painted.any((RenderObject r) => within(r, progress)), isTrue);
      if (menuOpen) {
        final RenderObject menu = t.renderObject(find.byType(TvPlayerMenu));
        expect(painted.any((RenderObject r) => within(r, menu)), isFalse);
      }
      await t.pumpWidget(const SizedBox());
      t.takeException(); // the picture cannot be loaded here
    });
  }
}
