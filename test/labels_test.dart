import 'package:astraplay/astraplay.dart';
import 'package:astraplay/src/controls/controls_bar.dart';
import 'package:astraplay/src/look/player_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const TvPlayerLabels french = TvPlayerLabels(
  rewind: 'Reculer',
  forward: 'Avancer',
  play: 'Lire',
  pause: 'Suspendre',
  settings: 'Options',
  closeSettings: 'Fermer',
  playNow: 'Lire maintenant',
  cancel: 'Annuler',
  progress: 'Avancement',
);

void main() {
  Future<Player> pump(WidgetTester t, {TvPlayerLabels? labels}) async {
    final Player h = Player();
    final List<PlayerMenuSection> menu = <PlayerMenuSection>[
      PlayerMenuSection(
        id: 's',
        title: 's',
        options: const <PlayerMenuOption>[
          PlayerMenuOption(id: 'a', label: 'a'),
        ],
        onSelect: (_) {},
      ),
    ];
    final List<Widget> overlays = <Widget>[
      TvNextUpCountdown(
        countdown: const Duration(minutes: 1),
        title: 'Episode 2',
        onPlayNext: () {},
        onCancel: () {},
      ),
    ];
    await t.pumpWidget(
      MaterialApp(
        home: labels == null
            ? TvPlayerControls(
                handle: h,
                menu: menu,
                overlays: overlays,
                child: const SizedBox.expand(),
              )
            : TvPlayerControls(
                handle: h,
                menu: menu,
                overlays: overlays,
                labels: labels,
                child: const SizedBox.expand(),
              ),
      ),
    );
    await t.pump();
    return h;
  }

  /// Every label an icon carries for screen readers.
  Set<String> icons(WidgetTester t) => <String>{
    for (final PlayerIcon i in t.widgetList<PlayerIcon>(
      find.byType(PlayerIcon),
    ))
      ?i.semanticLabel,
  };

  for (final (String name, TvPlayerLabels? labels, List<String> expected)
      in <(String, TvPlayerLabels?, List<String>)>[
        (
          'English by default',
          null,
          <String>[
            'Rewind',
            'Pause',
            'Forward',
            'Settings',
            'Play now',
            'Cancel',
            'Play',
            'Close settings',
          ],
        ),
        (
          'the given labels everywhere',
          french,
          <String>[
            'Reculer',
            'Suspendre',
            'Avancer',
            'Options',
            'Lire maintenant',
            'Annuler',
            'Lire',
            'Fermer',
          ],
        ),
      ]) {
    testWidgets(name, (t) async {
      final Player h = await pump(t, labels: labels);
      final mouse = await pointer(t);
      await mouse.moveTo(const Offset(100, 100));
      await t.pump();
      expect(icons(t), expected.take(6).toSet());
      expect(
        t
            .widgetList<RawTooltip>(find.byType(RawTooltip))
            .map((x) => x.semanticsTooltip),
        <String>[expected[0], expected[1], expected[2], expected[3]],
      );
      await h.pause();
      await t.pump();
      expect(icons(t), contains(expected[6]));
      await press(t, LogicalKeyboardKey.arrowDown);
      expect(
        t
            .widgetList<ModalBarrier>(
              find.descendant(
                of: find.byType(TvPlayerMenu),
                matching: find.byType(ModalBarrier),
              ),
            )
            .single
            .semanticsLabel,
        expected[7],
      );
    });
  }

  test('labels with the same texts are equal', () {
    // ignore: prefer_const_constructors
    final TvPlayerLabels a = TvPlayerLabels(rewind: 'Reculer');
    // ignore: prefer_const_constructors
    final TvPlayerLabels b = TvPlayerLabels(rewind: 'Reculer');
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(const TvPlayerLabels()));
    expect(a, isNot(const TvPlayerLabels(rewind: 'Reculer', progress: 'x')));
  });

  testWidgets('the progress bar has a label and a value', (t) async {
    final SemanticsHandle semantics = t.ensureSemantics();
    await pump(t, labels: french);
    await press(t, LogicalKeyboardKey.arrowUp);
    expect(
      t.getSemantics(find.byType(PlayerProgress)),
      isSemantics(label: 'Avancement', value: '25'),
    );
    semantics.dispose();
  });

  testWidgets('a countdown on its own holds while its handle is paused', (
    t,
  ) async {
    final Player h = Player();
    int played = 0;
    await t.pumpWidget(
      MaterialApp(
        home: TvNextUpCountdown(
          countdown: const Duration(seconds: 3),
          title: 'Episode 2',
          handle: h,
          onPlayNext: () => played++,
          onCancel: () {},
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    await h.pause();
    await t.pump(const Duration(minutes: 1));
    expect(played, 0);
    expect(find.text('2'), findsOneWidget);
    await h.play();
    await t.pump(const Duration(seconds: 2));
    expect(played, 1);
    await t.pumpWidget(const SizedBox());
    // ignore: invalid_use_of_protected_member
    expect(h.hasListeners, isFalse);
  });
}
