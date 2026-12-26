import 'package:astraplay/astraplay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const LogicalKeyboardKey ok = LogicalKeyboardKey.select;
const LogicalKeyboardKey down = LogicalKeyboardKey.arrowDown;

/// Says when its [synthesized] is read. In a test only the package does that.
class _ProbeUp extends KeyUpEvent {
  const _ProbeUp(this.onRead)
    : super(
        physicalKey: PhysicalKeyboardKey.select,
        logicalKey: ok,
        timeStamp: Duration.zero,
      );

  final VoidCallback onRead;

  @override
  bool get synthesized {
    onRead();
    return false;
  }
}

void main() {
  late Player h;
  late List<String> picked;

  Widget controls() => MaterialApp(
    home: TvPlayerControls(handle: h, child: const SizedBox.expand()),
  );

  Widget menu() => MaterialApp(
    home: TvPlayerMenu(
      sections: <PlayerMenuSection>[
        PlayerMenuSection(
          id: 'speed',
          title: 'Speed',
          selectedId: '0',
          options: <PlayerMenuOption>[
            for (int i = 0; i < 9; i++)
              PlayerMenuOption(id: '$i', label: 'Speed $i'),
          ],
          onSelect: (PlayerMenuOption o) => picked.add(o.id),
        ),
      ],
      onClose: () {},
    ),
  );

  setUp(() {
    h = Player();
    picked = <String>[];
  });

  /// Builds [app] as a press of [key] on the screen before it would.
  Future<Remote> openWith(
    WidgetTester t,
    LogicalKeyboardKey key,
    Widget app,
  ) async {
    await t.pumpWidget(const SizedBox());
    final Remote remote = Remote(t);
    await remote.down(key);
    await t.pumpWidget(app);
    await t.pump();
    return remote;
  }

  group('a key held from before, without repeat flags', () {
    for (final bool playing in <bool>[true, false]) {
      testWidgets('OK does not reach the controls, playing $playing', (
        t,
      ) async {
        h.isPlaying = playing;
        final Remote remote = await openWith(t, ok, controls());
        await remote.stillHeld(ok);
        expect(h.isPlaying, playing);
        await remote.tap(ok);
        expect(h.isPlaying, !playing);
      });
    }

    testWidgets('OK does not pick in a menu on its own', (t) async {
      final Remote remote = await openWith(t, ok, menu());
      await remote.stillHeld(ok);
      expect(picked, isEmpty);
      await remote.tap(ok);
      expect(picked, <String>['0']);
    });

    testWidgets('Down does not move in a menu on its own', (t) async {
      final Remote remote = await openWith(t, down, menu());
      await remote.stillHeld(down);
      await remote.tap(ok);
      await remote.tap(down);
      await remote.tap(ok);
      expect(picked, <String>['0', '1']);
    });
  });

  testWidgets('a first press counts at once if the last release was real', (
    t,
  ) async {
    final Remote remote = await openWith(t, ok, controls());
    await remote.up(ok);
    await remote.tap(ok);
    expect(h.isPlaying, isFalse);
  });

  for (final String name in <String>['controls', 'menu']) {
    testWidgets('the $name on their own stop watching keys when they go', (
      t,
    ) async {
      int reads = 0;
      Future<void> send() async {
        await Remote(t).down(ok);
        HardwareKeyboard.instance.handleKeyEvent(_ProbeUp(() => reads++));
      }

      await t.pumpWidget(name == 'menu' ? menu() : controls());
      await t.pump();
      await send();
      expect(reads, isPositive);
      await t.pumpWidget(const SizedBox());
      reads = 0;
      await send();
      expect(reads, 0);
    });
  }
}
