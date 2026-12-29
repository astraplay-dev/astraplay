import 'dart:io';

import 'package:astraplay/astraplay.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const Key _play = ValueKey<String>('tv-controls-playpause');

TextStyle _styleOf(WidgetTester t, String text) => t
    .widget<RichText>(
      find.descendant(of: find.text(text), matching: find.byType(RichText)),
    )
    .text
    .style!;

Widget _controls({List<Widget> overlays = const <Widget>[]}) =>
    TvPlayerControls(
      handle: Player(),
      menu: <PlayerMenuSection>[
        PlayerMenuSection(
          id: 'quality',
          title: 'Quality',
          selectedId: 'auto',
          options: const <PlayerMenuOption>[
            PlayerMenuOption(id: 'auto', label: 'Auto'),
          ],
          onSelect: (_) {},
        ),
      ],
      overlays: overlays,
      child: const SizedBox.expand(),
    );

void main() {
  test('the package imports neither Material nor Cupertino', () {
    final Iterable<File> files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.dart'));
    expect(files, isNotEmpty);
    for (final File f in files) {
      expect(
        f.readAsStringSync(),
        isNot(matches(RegExp('package:(flutter/)?(material|cupertino)'))),
        reason: f.path,
      );
    }
  });

  // An app may use another copy of Material, whose theme cannot be seen here.
  // The text around the player is there for every app.
  testWidgets('texts have the font of the text around the player', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: DefaultTextStyle(
          style: const TextStyle(
            fontFamily: 'Brand',
            fontFamilyFallback: <String>['Second'],
          ),
          child: _controls(),
        ),
      ),
    );
    await press(t, LogicalKeyboardKey.arrowUp);
    expect(_styleOf(t, '00:30').fontFamily, 'Brand');
    await press(t, LogicalKeyboardKey.arrowDown);
    expect(_styleOf(t, 'Auto').fontFamily, 'Brand');
    expect(_styleOf(t, 'Auto').fontFamilyFallback, <String>['Second']);
    expect(_styleOf(t, 'Quality').fontFamily, 'Brand');
  });

  testWidgets("a theme's font reaches the texts through a Scaffold", (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Brand'),
        home: Scaffold(body: _controls()),
      ),
    );
    await press(t, LogicalKeyboardKey.arrowUp);
    await press(t, LogicalKeyboardKey.arrowDown);
    expect(_styleOf(t, 'Auto').fontFamily, 'Brand');
  });

  // MaterialApp gives texts outside a Scaffold a red, underlined style.
  testWidgets("the warning style of MaterialApp is not used", (t) async {
    await t.pumpWidget(
      MaterialApp(home: _controls(overlays: const <Widget>[Text('mine')])),
    );
    await press(t, LogicalKeyboardKey.arrowUp);
    await press(t, LogicalKeyboardKey.arrowDown);
    for (final String text in <String>['00:30', 'mine', 'Quality', 'Auto']) {
      final TextStyle style = _styleOf(t, text);
      expect(style.fontFamily, isNot('monospace'), reason: text);
      expect(style.decoration, isNot(TextDecoration.underline), reason: text);
      expect(style.color, isNot(const Color(0xD0FF0000)), reason: text);
    }
  });

  testWidgets('everything works in an app without Material', (t) async {
    await t.pumpWidget(
      CupertinoApp(
        home: _controls(
          overlays: <Widget>[
            TvSkipButton(
              handle: Player(),
              from: Duration.zero,
              to: const Duration(minutes: 1),
              label: 'Skip intro',
            ),
          ],
        ),
      ),
    );
    final TestGesture mouse = await t.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await mouse.addPointer(location: const Offset(10, 10));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(const Offset(200, 200));
    await t.pump();
    await mouse.moveTo(t.getCenter(find.byKey(_play)));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Pause'), findsOneWidget);
    await press(t, LogicalKeyboardKey.arrowDown);
    expect(find.text('Auto'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a button lights up under the pointer and when pressed', (
    t,
  ) async {
    await t.pumpWidget(MaterialApp(home: _controls()));
    final TestGesture mouse = await t.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await mouse.addPointer(location: const Offset(10, 10));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(const Offset(200, 200));
    await t.pump();
    Color? light() => t
        .widgetList<DecoratedBox>(
          find.descendant(
            of: find.byKey(_play),
            matching: find.byType(DecoratedBox),
          ),
        )
        .map((DecoratedBox box) => box.decoration)
        .whereType<ShapeDecoration>()
        .single
        .color;
    expect(light()!.a, 0);
    await mouse.moveTo(t.getCenter(find.byKey(_play)));
    await t.pump();
    final double hovered = light()!.a;
    expect(hovered, greaterThan(0));
    await mouse.down(t.getCenter(find.byKey(_play)));
    await t.pump(const Duration(milliseconds: 200));
    expect(light()!.a, greaterThan(hovered));
    await mouse.up();
    await t.pump();
    expect(light()!.a, hovered);
    // A key switches to key mode while the button is held.
    await mouse.down(t.getCenter(find.byKey(_play)));
    await t.pump(const Duration(milliseconds: 200));
    await press(t, LogicalKeyboardKey.arrowUp);
    await mouse.up();
    await t.pump();
    expect(light()!.a, 0);
    await mouse.moveTo(t.getCenter(find.byKey(_play)) + const Offset(1, 0));
    await t.pump();
    expect(light()!.a, hovered);
    await mouse.moveTo(const Offset(200, 200));
    await t.pump();
    expect(light()!.a, 0);
  });

  testWidgets('the bar may hide while a button is held', (t) async {
    await t.pumpWidget(MaterialApp(home: _controls()));
    await press(t, LogicalKeyboardKey.arrowUp);
    final TestGesture finger = await t.startGesture(
      t.getCenter(find.byKey(_play)),
    );
    await t.pump(const Duration(milliseconds: 200));
    await t.pump(const Duration(seconds: 6));
    expect(find.byKey(_play), findsNothing);
    await finger.up();
    expect(t.takeException(), isNull);
  });

  testWidgets('a button is one node with its name for screen readers', (
    t,
  ) async {
    final SemanticsHandle semantics = t.ensureSemantics();
    await t.pumpWidget(MaterialApp(home: _controls()));
    await press(t, LogicalKeyboardKey.arrowUp);
    expect(
      t.getSemantics(find.byKey(_play)),
      isSemantics(
        label: 'Pause',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        tooltip: '',
      ),
    );
    final TestGesture mouse = await t.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await mouse.addPointer(location: const Offset(10, 10));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(const Offset(200, 200));
    await t.pump();
    // The tooltip belongs to the button, not to the whole player.
    expect(
      t.getSemantics(find.byKey(_play)),
      isSemantics(label: 'Pause', tooltip: 'Pause', isButton: true),
    );
    semantics.dispose();
  });

  testWidgets('buttons are big enough to touch on a small player', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(width: 400, height: 240, child: _controls()),
        ),
      ),
    );
    await press(t, LogicalKeyboardKey.arrowUp);
    expect(t.getSize(find.byKey(_play)), const Size(48, 48));
  });
}
