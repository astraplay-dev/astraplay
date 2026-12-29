import 'package:astraplay/astraplay.dart';
import 'package:astraplay/src/look/player_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const up = LogicalKeyboardKey.arrowUp;
const down = LogicalKeyboardKey.arrowDown;
const left = LogicalKeyboardKey.arrowLeft;
const right = LogicalKeyboardKey.arrowRight;
const ok = LogicalKeyboardKey.select;
const back = LogicalKeyboardKey.escape;

void main() {
  late Player h;
  late int backs;
  late List<String> picked;
  // The menu's data, as an app would keep it.
  late Map<String, List<String>> options;
  late Map<String, String?> selected;
  late StateSetter rebuild;

  setUp(() {
    h = Player();
    backs = 0;
    picked = <String>[];
    options = <String, List<String>>{
      'speed': <String>['0.5x', '1x', '2x'],
      'empty': <String>[],
      'audio': <String>['English', 'Hindi'],
    };
    selected = <String, String?>{'speed': '1x', 'audio': 'Hindi'};
  });

  List<PlayerMenuSection> sections() => <PlayerMenuSection>[
    for (final MapEntry(key: id, value: labels) in options.entries)
      PlayerMenuSection(
        id: id,
        title: 'title $id',
        selectedId: selected[id],
        options: <PlayerMenuOption>[
          for (final String l in labels) PlayerMenuOption(id: l, label: l),
        ],
        onSelect: (PlayerMenuOption o) {
          picked.add(o.id);
          rebuild(() => selected[id] = o.id);
        },
      ),
  ];

  Future<void> pump(
    WidgetTester t, {
    TextDirection direction = TextDirection.ltr,
    List<PlayerMenuSection> Function()? menu,
    double textScale = 1,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale == 1 ? 1 : textScale,
          child: Directionality(
            textDirection: direction,
            child: StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) {
                rebuild = setState;
                return TvPlayerControls(
                  handle: h,
                  onBack: () => backs++,
                  menu: (menu ?? sections)(),
                  child: const SizedBox.expand(),
                );
              },
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  Future<void> open(WidgetTester t) async {
    await openMenu(t);
    expect(find.byType(TvPlayerMenu), findsOneWidget);
    expect(focusName(), 'TvPlayerMenu');
  }

  /// The label in the row with the focus marker.
  String focused(WidgetTester t) {
    final Finder row = find.ancestor(
      of: findIcon(PlayerIconShape.chevron),
      matching: find.byType(Row),
    );
    expect(row, findsOneWidget);
    return t
        .widget<Text>(find.descendant(of: row, matching: find.byType(Text)))
        .data!;
  }

  /// The labels with a check mark.
  List<String> checked(WidgetTester t) => <String>[
    for (final Element e in findIcon(PlayerIconShape.check).evaluate())
      t
          .widget<Text>(
            find.descendant(
              of: find
                  .ancestor(
                    of: find.byElementPredicate((Element x) => x == e),
                    matching: find.byType(Row),
                  )
                  .first,
              matching: find.byType(Text),
            ),
          )
          .data!,
  ];

  testWidgets('screen readers hear which option has focus', (t) async {
    final SemanticsHandle semantics = t.ensureSemantics();
    await pump(t);
    await open(t);
    expect(
      t.getSemantics(find.text('1x')),
      isSemantics(isFocused: true, isSelected: true),
    );
    expect(
      t.getSemantics(find.text('2x')),
      isSemantics(isFocused: false, isSelected: false),
    );
    semantics.dispose();
  });

  testWidgets('Down shows the bar first, then opens the menu', (t) async {
    await pump(t);
    await press(t, down);
    expect(find.byKey(bar), findsOneWidget);
    expect(find.byType(TvPlayerMenu), findsNothing);
    await press(t, down);
    expect(find.byType(TvPlayerMenu), findsOneWidget);
    expect(focusName(), 'TvPlayerMenu');
    expect(find.byKey(bar), findsOneWidget);
  });

  for (final int first in <int>[574, 643]) {
    testWidgets('a Down held without repeat flags, first repeat after $first '
        'ms, does not open it from a hidden bar', (t) async {
      await pump(t);
      final Remote remote = Remote(t);
      await remote.hold(down, first: first);
      expect(find.byKey(bar), findsOneWidget);
      expect(find.byType(TvPlayerMenu), findsNothing);
      await remote.wait(100);
      await remote.tap(down);
      expect(find.byType(TvPlayerMenu), findsOneWidget);
      expect(focused(t), '1x');
    });

    testWidgets('a Down held without repeat flags, first repeat after $first '
        'ms, opens it once with the bar shown', (t) async {
      await pump(t);
      final Remote remote = Remote(t);
      await remote.tap(up);
      await remote.hold(down, first: first);
      expect(find.byType(TvPlayerMenu), findsOneWidget);
      expect(focused(t), '1x');
      await remote.wait(100);
      await remote.tap(down);
      expect(focused(t), '2x');
    });
  }

  for (final int gap in <int>[100, 300, 600, 650]) {
    testWidgets('presses $gap ms apart all count', (t) async {
      await pump(t);
      final Remote remote = Remote(t);
      await remote.tap(down);
      expect(find.byKey(bar), findsOneWidget);
      expect(find.byType(TvPlayerMenu), findsNothing);
      await remote.wait(gap - 60);
      await remote.tap(down);
      expect(find.byType(TvPlayerMenu), findsOneWidget);
      final List<String> seen = <String>[];
      for (int i = 0; i < 3; i++) {
        await remote.wait(gap - 60);
        await remote.tap(down);
        seen.add(focused(t));
      }
      expect(seen, <String>['2x', 'English', 'Hindi']);
    });
  }

  testWidgets('holds without repeat flags act as repeats in the menu', (
    t,
  ) async {
    await pump(t);
    final Remote remote = Remote(t);
    await open(t);
    await remote.hold(down);
    expect(focused(t), 'Hindi');
    selected['audio'] = null;
    await remote.hold(ok);
    expect(picked, <String>['Hindi']);
    await remote.hold(back);
    expect(find.byType(TvPlayerMenu), findsNothing);
    expect(find.byKey(bar), findsOneWidget);
    expect(backs, 0);
  });

  testWidgets('a press after a lost key-up counts', (t) async {
    await pump(t);
    final Remote remote = Remote(t);
    await remote.down(down);
    expect(find.byKey(bar), findsOneWidget);
    await remote.wait(1001); // the release never came
    await remote.up(down, synthesized: true);
    await remote.down(down);
    expect(find.byType(TvPlayerMenu), findsOneWidget);
  });

  testWidgets('Back closes it at once after the Down that opened it', (
    t,
  ) async {
    await pump(t);
    final Remote remote = Remote(t);
    await remote.tap(up);
    await remote.down(down);
    await remote.tap(back);
    expect(find.byType(TvPlayerMenu), findsNothing);
    expect(focusName(), 'TvPlayerControls');
    expect(backs, 0);
  });

  for (final Brightness brightness in Brightness.values) {
    testWidgets('the menu reads well under a ${brightness.name} theme', (
      t,
    ) async {
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: TvPlayerMenu(
            sections: <PlayerMenuSection>[
              PlayerMenuSection(
                id: 's',
                title: 'Speed',
                options: const <PlayerMenuOption>[
                  PlayerMenuOption(id: 'a', label: 'a'),
                  PlayerMenuOption(id: 'b', label: 'b'),
                ],
                onSelect: (_) {},
              ),
            ],
            onClose: () {},
          ),
        ),
      );
      await t.pump();
      expect(inkOf(t, find.text('Speed')), Colors.white70);
      expect(inkOf(t, find.text('a')), Colors.black); // on white
      expect(inkOf(t, find.text('b')), Colors.white);
      // Bright video must not shine through.
      final Color panel = t
          .widgetList<ColoredBox>(
            find.ancestor(
              of: find.text('Speed'),
              matching: find.byType(ColoredBox),
            ),
          )
          .first
          .color;
      expect(panel.a, greaterThanOrEqualTo(0.9));
      expect(panel.computeLuminance(), lessThan(0.05));
    });
  }

  testWidgets('holding Down only shows the bar', (t) async {
    await pump(t);
    await hold(t, down);
    expect(find.byKey(bar), findsOneWidget);
    expect(find.byType(TvPlayerMenu), findsNothing);
  });

  testWidgets('holding the Down that opens the menu does not run through it', (
    t,
  ) async {
    await pump(t);
    await press(t, down);
    await hold(t, down);
    expect(focused(t), '1x');
    await hold(t, down, repeats: 1);
    expect(focused(t), 'English');
  });

  testWidgets('without options there is no menu and no menu button', (t) async {
    options = <String, List<String>>{'empty': <String>[]};
    await pump(t);
    await openMenu(t);
    expect(find.byType(TvPlayerMenu), findsNothing);
    expect(find.byKey(const ValueKey('tv-controls-menu')), findsNothing);
    expect(find.byKey(bar), findsOneWidget);
  });

  testWidgets('focus starts on the selected option of the first section', (
    t,
  ) async {
    await pump(t);
    await open(t);
    expect(focused(t), '1x');
  });

  testWidgets('focus starts on the first option if none is selected', (
    t,
  ) async {
    selected['speed'] = null;
    await pump(t);
    await open(t);
    expect(focused(t), '0.5x');
  });

  testWidgets('Up and Down move across sections, skip empty ones and stop', (
    t,
  ) async {
    await pump(t);
    await open(t);
    expect(find.text('title empty'), findsNothing);
    final List<String> seen = <String>[];
    for (int i = 0; i < 5; i++) {
      await press(t, down);
      seen.add(focused(t));
    }
    expect(seen, <String>['2x', 'English', 'Hindi', 'Hindi', 'Hindi']);
    seen.clear();
    for (int i = 0; i < 5; i++) {
      await press(t, up);
      seen.add(focused(t));
    }
    expect(seen, <String>['English', '2x', '1x', '0.5x', '0.5x']);
  });

  testWidgets('OK and Enter pick, and the check mark moves', (t) async {
    await pump(t);
    await open(t);
    expect(checked(t), <String>['1x', 'Hindi']);
    await press(t, down);
    await press(t, ok);
    expect(picked, <String>['2x']);
    expect(checked(t), <String>['2x', 'Hindi']);
    expect(focused(t), '2x');
    await press(t, down);
    await press(t, LogicalKeyboardKey.enter);
    expect(picked, <String>['2x', 'English']);
    expect(checked(t), <String>['2x', 'English']);
    expect(find.byType(TvPlayerMenu), findsOneWidget);
    expect(h.isPlaying, true);
  });

  testWidgets('holding OK picks once', (t) async {
    await pump(t);
    await open(t);
    await hold(t, ok);
    expect(picked, <String>['1x']);
    expect(h.isPlaying, true);
  });

  testWidgets('a failing onSelect is logged, thrown now or later', (t) async {
    final List<String> logs = await logged(() async {
      await pump(
        t,
        menu: () => <PlayerMenuSection>[
          PlayerMenuSection(
            id: 's',
            title: 's',
            options: const <PlayerMenuOption>[
              PlayerMenuOption(id: 'now', label: 'now'),
              PlayerMenuOption(id: 'later', label: 'later'),
            ],
            onSelect: (PlayerMenuOption o) => o.id == 'now'
                ? throw StateError('now')
                : Future<void>.error(StateError('later')),
          ),
        ],
      );
      await open(t);
      await press(t, ok);
      await press(t, down);
      await press(t, ok);
    });
    expect(logs, <String>[
      'TvPlayerControls: menu option s/now failed: Bad state: now',
      'TvPlayerControls: menu option s/later failed: Bad state: later',
    ]);
    expect(find.byType(TvPlayerMenu), findsOneWidget);
  });

  testWidgets('a failing onSelect that returns a bool is logged too', (
    t,
  ) async {
    Future<bool> fail(PlayerMenuOption o) async => throw StateError('bool');
    final List<String> logs = await logged(() async {
      await pump(
        t,
        menu: () => <PlayerMenuSection>[
          PlayerMenuSection(
            id: 's',
            title: 's',
            options: const <PlayerMenuOption>[
              PlayerMenuOption(id: 'a', label: 'a'),
            ],
            onSelect: fail,
          ),
        ],
      );
      await open(t);
      await press(t, ok);
    });
    expect(logs, <String>[
      'TvPlayerControls: menu option s/a failed: Bad state: bool',
    ]);
  });

  testWidgets('failing player calls that return a bool are logged', (t) async {
    final List<String> logs = await logged(() async {
      h = FailingBoolPlayer();
      await pump(t);
      await press(t, LogicalKeyboardKey.mediaPlay);
      await press(t, LogicalKeyboardKey.mediaPause);
      await press(t, right);
    });
    expect(logs, <String>[
      'TvPlayerControls: play failed: Bad state: play',
      'TvPlayerControls: pause failed: Bad state: pause',
      'TvPlayerControls: seek failed: Bad state: seek',
    ]);
  });

  for (final LogicalKeyboardKey key in <LogicalKeyboardKey>[
    back,
    LogicalKeyboardKey.goBack,
  ]) {
    testWidgets('${key.debugName} closes only the menu', (t) async {
      await pump(t);
      await open(t);
      final platform = key == back ? 'android' : 'web';
      await t.sendKeyEvent(
        key,
        platform: platform,
        physicalKey: PhysicalKeyboardKey.escape,
      );
      await t.pump();
      await t.pump();
      expect(find.byType(TvPlayerMenu), findsNothing);
      expect(find.byKey(bar), findsOneWidget);
      expect(backs, 0);
      expect(focusName(), 'TvPlayerControls');
      await press(t, right);
      expect(h.seeks, <int>[40]);
    });
  }

  testWidgets('holding Back closes only the menu', (t) async {
    await pump(t);
    await open(t);
    await hold(t, back);
    expect(find.byType(TvPlayerMenu), findsNothing);
    expect(find.byKey(bar), findsOneWidget);
    expect(backs, 0);
  });

  testWidgets('the bar stays while the menu is open, and hides after', (
    t,
  ) async {
    await pump(t);
    await open(t);
    await t.pump(const Duration(minutes: 1));
    expect(find.byKey(bar), findsOneWidget);
    // Neither a media key nor the pointer starts the timer again.
    await press(t, LogicalKeyboardKey.mediaPause);
    final mouse = await pointer(t);
    await mouse.moveTo(const Offset(20, 20));
    await t.pump(const Duration(minutes: 1));
    expect(find.byKey(bar), findsOneWidget);
    await press(t, back);
    await t.pump(const Duration(seconds: 6));
    expect(find.byKey(bar), findsNothing);
  });

  testWidgets('only the media Play and Pause keys reach the player', (t) async {
    await pump(t);
    await open(t);
    for (final LogicalKeyboardKey key in <LogicalKeyboardKey>[
      left,
      right,
      up,
      down,
      ok,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.mediaFastForward,
      LogicalKeyboardKey.mediaRewind,
      LogicalKeyboardKey.mediaStop,
      LogicalKeyboardKey.tab,
    ]) {
      await hold(t, key);
      expect(h.isPlaying, true, reason: key.debugName);
      expect(focusName(), 'TvPlayerMenu', reason: key.debugName);
    }
    expect(h.seeks, isEmpty);

    await press(t, LogicalKeyboardKey.mediaPlayPause);
    expect(h.isPlaying, false);
    await press(t, LogicalKeyboardKey.mediaPlay);
    expect(h.isPlaying, true);
    await press(t, LogicalKeyboardKey.mediaPause);
    expect(h.isPlaying, false);
    expect(find.byType(TvPlayerMenu), findsOneWidget);
    expect(focusName(), 'TvPlayerMenu');
  });

  testWidgets('keys pressed before the menu is drawn do not leak', (t) async {
    await pump(t);
    await press(t, up);
    await t.sendKeyEvent(down); // no frame after this
    await t.sendKeyEvent(ok);
    await t.sendKeyEvent(right);
    expect(h.isPlaying, true);
    expect(h.seeks, isEmpty);
    await t.sendKeyEvent(back);
    await t.pump();
    await t.pump();
    expect(find.byType(TvPlayerMenu), findsNothing);
    expect(find.byKey(bar), findsOneWidget);
    expect(focusName(), 'TvPlayerControls');
  });

  for (final (TextDirection direction, next, previous)
      in <(TextDirection, LogicalKeyboardKey, LogicalKeyboardKey)>[
        (TextDirection.ltr, right, left),
        (TextDirection.rtl, left, right),
      ]) {
    testWidgets('${direction.name}: the panel, its rows and Left/Right', (
      t,
    ) async {
      await pump(t, direction: direction);
      await open(t);
      final bool ltr = direction == TextDirection.ltr;
      final double middle = t.getCenter(find.byType(TvPlayerMenu)).dx;
      final double label = t.getCenter(find.text('1x')).dx;
      final double arrow = t.getCenter(findIcon(PlayerIconShape.chevron)).dx;
      final double check = t
          .getCenter(findIcon(PlayerIconShape.check).first)
          .dx;
      expect(label, ltr ? greaterThan(middle) : lessThan(middle));
      expect(arrow, ltr ? lessThan(label) : greaterThan(label));
      expect(check, ltr ? greaterThan(label) : lessThan(label));
      expect(
        find.descendant(
          of: findIcon(PlayerIconShape.chevron),
          matching: find.byType(CustomPaint),
        ),
        ltr
            ? isNot(paints..translate(x: 24.0, y: 0.0))
            : (paints
                ..translate(x: 24.0, y: 0.0)
                ..scale(x: -1.0, y: 1.0)),
      );

      await press(t, next);
      expect(focused(t), 'Hindi'); // the selected option there
      await press(t, next);
      expect(focused(t), 'Hindi');
      await press(t, previous);
      expect(focused(t), '1x');
      await press(t, previous);
      expect(focused(t), '1x');

      // The bar does not turn around with the menu.
      expect(
        t.getCenter(find.byKey(const ValueKey('tv-controls-rewind'))).dx,
        lessThan(
          t.getCenter(find.byKey(const ValueKey('tv-controls-forward'))).dx,
        ),
      );
    });
  }

  testWidgets('the focused option scrolls into view', (t) async {
    options['audio'] = <String>[for (int i = 0; i < 60; i++) 'track $i'];
    selected['audio'] = 'track 40';
    await pump(t);
    await open(t);
    final Rect panel = t.getRect(find.byType(SingleChildScrollView));
    void inView() {
      final Rect row = t.getRect(find.text(focused(t)));
      expect(row.top, greaterThanOrEqualTo(panel.top));
      expect(row.bottom, lessThanOrEqualTo(panel.bottom));
    }

    await press(t, right);
    expect(focused(t), 'track 40');
    inView();
    await hold(t, down, repeats: 30);
    expect(focused(t), 'track 59');
    inView();
    await hold(t, up, repeats: 80);
    expect(focused(t), '0.5x');
    inView();
    // The heading of the first section too.
    expect(t.getRect(find.text('title speed')).top, greaterThanOrEqualTo(0));
  });

  testWidgets('a scrollable around the player stays where it is', (t) async {
    options['speed'] = <String>[for (int i = 0; i < 60; i++) 'speed $i'];
    final ScrollController page = ScrollController();
    addTearDown(page.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: SingleChildScrollView(
          controller: page,
          child: Column(
            children: <Widget>[
              const SizedBox(height: 300),
              SizedBox(
                height: 600,
                child: TvPlayerControls(
                  handle: h,
                  menu: sections(),
                  child: const SizedBox.expand(),
                ),
              ),
              const SizedBox(height: 900),
            ],
          ),
        ),
      ),
    );
    await t.pump();
    await open(t);
    await hold(t, down, repeats: 30);
    expect(focused(t), 'speed 31');
    expect(page.offset, 0);
  });

  testWidgets('a selected option far down is in view at once', (t) async {
    options['speed'] = <String>[for (int i = 0; i < 60; i++) 'speed $i'];
    selected['speed'] = 'speed 50';
    await pump(t);
    await open(t);
    expect(focused(t), 'speed 50');
    expect(t.getRect(find.text('speed 50')).bottom, lessThan(600));
  });

  testWidgets('options that load late leave the focused one in place', (
    t,
  ) async {
    await pump(t);
    await open(t);
    await press(t, down);
    expect(focused(t), '2x');
    rebuild(() {
      options = <String, List<String>>{
        'quality': <String>[for (int i = 0; i < 40; i++) 'q$i'],
        ...options,
      };
    });
    await t.pump();
    await t.pump();
    expect(focused(t), '2x');
    expect(t.getRect(find.text('2x')).bottom, lessThan(600));
    expect(t.getRect(find.text('2x')).top, greaterThan(0));
    await press(t, ok);
    expect(picked, <String>['2x']);
  });

  testWidgets('when the focused option goes, another takes its place', (
    t,
  ) async {
    await pump(t);
    await open(t);
    rebuild(() => options['speed'] = <String>['0.5x', '2x']);
    await t.pump();
    expect(focused(t), '2x');
    rebuild(() => options.remove('audio'));
    await t.pump();
    rebuild(() => options['speed'] = <String>['0.5x']);
    await t.pump();
    expect(focused(t), '0.5x');
    expect(focusName(), 'TvPlayerMenu');
  });

  testWidgets('when every option goes the menu closes', (t) async {
    await pump(t);
    await open(t);
    rebuild(() => options = <String, List<String>>{});
    await t.pump();
    await t.pump();
    expect(find.byType(TvPlayerMenu), findsNothing);
    expect(focusName(), 'TvPlayerControls');
    await press(t, right);
    expect(h.seeks, <int>[40]);
    await t.pump(const Duration(seconds: 6));
    expect(find.byKey(bar), findsNothing);
  });

  testWidgets('options with the same id do not trap focus', (t) async {
    options['speed'] = <String>['same', 'same', 'last'];
    selected['speed'] = null;
    await pump(t);
    await open(t);
    await press(t, down);
    h.at(31); // rebuilds the menu
    await t.pump();
    await press(t, down);
    expect(focused(t), 'last');
  });

  testWidgets('a new player while the menu is open keeps it open', (t) async {
    await pump(t);
    await open(t);
    rebuild(() => h = Player());
    await t.pump();
    expect(focusName(), 'TvPlayerMenu');
    await press(t, LogicalKeyboardKey.mediaPause);
    expect(h.isPlaying, false);
  });

  testWidgets('leaving the screen with the menu open gives focus back', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (BuildContext context) => TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => StatefulBuilder(
                  builder: (_, StateSetter setState) {
                    rebuild = setState;
                    return TvPlayerControls(
                      handle: h,
                      menu: sections(),
                      child: const SizedBox.expand(),
                    );
                  },
                ),
              ),
            ),
            child: const Text('home'),
          ),
        ),
      ),
    );
    await t.pump();
    final FocusNode? home = FocusManager.instance.primaryFocus;
    await press(t, ok);
    await t.pumpAndSettle();
    await open(t);
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await t.pumpAndSettle();
    expect(find.byType(TvPlayerControls), findsNothing);
    expect(FocusManager.instance.primaryFocus, home);
  });

  group('pointer', () {
    final Finder button = find.byKey(const ValueKey('tv-controls-menu'));

    testWidgets('the menu button opens it, hover focuses, a click picks', (
      t,
    ) async {
      await pump(t);
      final mouse = await pointer(t);
      await mouse.moveTo(const Offset(100, 100));
      await t.pump();
      await click(t, mouse, button);
      expect(focusName(), 'TvPlayerMenu');
      expect(focused(t), '1x');
      await mouse.moveTo(t.getCenter(find.text('English')));
      await t.pump();
      expect(focused(t), 'English');
      expect(picked, isEmpty);
      await click(t, mouse, find.text('2x'));
      expect(picked, <String>['2x']);
      expect(focused(t), '2x');
      // Keys go on from there.
      await press(t, down);
      expect(focused(t), 'English');
    });

    testWidgets('a click beside the panel closes the menu and nothing else', (
      t,
    ) async {
      await pump(t);
      await open(t);
      final mouse = await pointer(t);
      await click(t, mouse, find.byKey(const ValueKey('tv-controls-rewind')));
      expect(find.byType(TvPlayerMenu), findsNothing);
      expect(h.seeks, isEmpty);
      expect(focusName(), 'TvPlayerControls');
    });

    testWidgets('a click on a heading does not close it', (t) async {
      await pump(t);
      await open(t);
      await click(t, await pointer(t), find.text('title speed'));
      expect(find.byType(TvPlayerMenu), findsOneWidget);
      expect(picked, isEmpty);
    });

    testWidgets('a still pointer does not take focus from the keys', (t) async {
      options['audio'] = <String>[for (int i = 0; i < 60; i++) 'track $i'];
      await pump(t);
      await open(t);
      final mouse = await pointer(t);
      await mouse.moveTo(t.getCenter(find.text('track 5')));
      await t.pump();
      for (int i = 0; i < 20; i++) {
        await press(t, down); // scrolls the list under the pointer
      }
      expect(focused(t), 'track 25');
    });
  });

  testWidgets('TvPlayerMenu works on its own', (t) async {
    int closed = 0;
    bool shown = false;
    await t.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            rebuild = setState;
            return Stack(
              children: <Widget>[
                Focus(
                  debugLabel: 'mine',
                  autofocus: true,
                  child: const SizedBox(),
                ),
                if (shown)
                  TvPlayerMenu(
                    sections: sections(),
                    onClose: () => rebuild(() {
                      closed++;
                      shown = false;
                    }),
                  ),
              ],
            );
          },
        ),
      ),
    );
    await t.pump();
    expect(focusName(), 'mine');
    rebuild(() => shown = true);
    await t.pump();
    await t.pump();
    expect(focusName(), 'TvPlayerMenu');
    await press(t, LogicalKeyboardKey.tab);
    expect(focusName(), 'TvPlayerMenu');
    await press(t, down);
    await press(t, ok);
    expect(picked, <String>['2x']);
    await press(t, back);
    expect(closed, 1);
    expect(focusName(), 'mine');
  });

  for (final (Size size, double scale) in <(Size, double)>[
    (const Size(480, 270), 1),
    (const Size(960, 540), 1.5),
    (const Size(1920, 1080), 1),
  ]) {
    testWidgets('fits $size at text scale $scale', (t) async {
      useSize(t, size);
      h.duration = const Duration(hours: 2);
      options['audio'] = <String>['A very long name for an audio track ' * 3];
      await pump(t, textScale: scale);
      await press(t, up);
      expect(t.takeException(), isNull);
      final Rect menu = t.getRect(
        find.byKey(const ValueKey('tv-controls-menu')),
      );
      final Rect forward = t.getRect(
        find.byKey(const ValueKey('tv-controls-forward')),
      );
      final Rect time = t.getRect(find.text('2:00:00'));
      expect(time.left, greaterThanOrEqualTo(forward.right));
      expect(time.right, lessThanOrEqualTo(menu.left));
      expect(menu.right, lessThanOrEqualTo(size.width));
      await press(t, down);
      await press(t, right);
      expect(t.takeException(), isNull);
      expect(
        t.getRect(findIcon(PlayerIconShape.chevron)).bottom,
        lessThanOrEqualTo(size.height),
      );
    });
  }
}
