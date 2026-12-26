import 'dart:ui' as ui;

import 'package:astraplay/astraplay.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Serves an image that is already decoded.
class TestSheet extends ImageProvider<TestSheet> {
  TestSheet(this.image);

  final ui.Image image;

  @override
  Future<TestSheet> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<TestSheet>(this);

  @override
  ImageStreamCompleter loadImage(TestSheet key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
        SynchronousFuture<ImageInfo>(ImageInfo(image: image.clone())),
      );
}

/// A sheet that cannot be loaded.
class BrokenSheet extends ImageProvider<BrokenSheet> {
  @override
  Future<BrokenSheet> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<BrokenSheet>(this);

  @override
  ImageStreamCompleter loadImage(
    BrokenSheet key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(
    Future<ImageInfo>.error(StateError('no such image')),
  );
}

const Color red = Color(0xFFFF0000);
const Color green = Color(0xFF00FF00);
const Color blue = Color(0xFF0000FF);
const Color yellow = Color(0xFFFFFF00);

/// A 320x180 sheet of four 160x90 tiles.
Future<ui.Image> sheetImage(WidgetTester t) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  for (final (x, y, color) in <(double, double, Color)>[
    (0, 0, red),
    (160, 0, green),
    (0, 90, blue),
    (160, 90, yellow),
  ]) {
    canvas.drawRect(Rect.fromLTWH(x, y, 160, 90), Paint()..color = color);
  }
  final picture = recorder.endRecording();
  return (await t.runAsync(() => picture.toImage(320, 180)))!;
}

void main() {
  const Key boundary = ValueKey<String>('boundary');

  ThumbnailCue thumbnail([Rect? region]) => ThumbnailCue(
    Duration.zero,
    const Duration(seconds: 5),
    Uri.parse('https://cdn.example.com/sheet.png'),
    region,
  );

  Future<void> pump(WidgetTester t, Widget child) => t.pumpWidget(
    Directionality(
      textDirection: TextDirection.rtl,
      child: Center(
        child: RepaintBoundary(key: boundary, child: child),
      ),
    ),
  );

  /// The colour drawn at [at], in the thumbnail's own coordinates.
  Future<Color> colorAt(WidgetTester t, Offset at) async {
    final render = t.renderObject<RenderRepaintBoundary>(find.byKey(boundary));
    return (await t.runAsync(() async {
      final image = await render.toImage();
      final data = (await image.toByteData())!;
      final i = (at.dy.round() * image.width + at.dx.round()) * 4;
      image.dispose();
      return Color.fromARGB(
        data.getUint8(i + 3),
        data.getUint8(i),
        data.getUint8(i + 1),
        data.getUint8(i + 2),
      );
    }))!;
  }

  testWidgets('draws only the region, scaled to the width, keeping its '
      'shape', (t) async {
    final provider = TestSheet(await sheetImage(t));
    final asked = <Uri>[];
    await pump(
      t,
      SeekThumbnail(
        thumbnail: thumbnail(const Rect.fromLTWH(160, 90, 160, 90)),
        width: 320,
        imageProvider: (Uri uri) {
          asked.add(uri);
          return provider;
        },
      ),
    );
    await t.pump();
    expect(asked.toSet(), <Uri>{thumbnail().uri});

    final preview = t.getRect(find.byType(SeekThumbnail));
    expect(preview.size, const Size(320, 180));
    // The whole sheet at twice its size, moved so the tile fills the preview.
    expect(
      t.getRect(find.byType(RawImage)),
      (preview.topLeft - const Offset(320, 180)) & const Size(640, 360),
    );
    for (final corner in const <Offset>[
      Offset(2, 2),
      Offset(317, 2),
      Offset(2, 177),
      Offset(317, 177),
    ]) {
      expect(await colorAt(t, corner), yellow, reason: '$corner');
    }
  });

  testWidgets('picks each tile by its offset', (t) async {
    final provider = TestSheet(await sheetImage(t));
    for (final (x, y, color) in <(double, double, Color)>[
      (0, 0, red),
      (160, 0, green),
      (0, 90, blue),
    ]) {
      await pump(
        t,
        SeekThumbnail(
          thumbnail: thumbnail(Rect.fromLTWH(x, y, 160, 90)),
          width: 160,
          imageProvider: (_) => provider,
        ),
      );
      await t.pump();
      expect(await colorAt(t, const Offset(80, 45)), color);
    }
  });

  testWidgets('without a region the whole image is scaled to the width', (
    t,
  ) async {
    final provider = TestSheet(await sheetImage(t));
    await pump(
      t,
      SeekThumbnail(thumbnail: thumbnail(), imageProvider: (_) => provider),
    );
    await t.pump();
    expect(t.getSize(find.byType(SeekThumbnail)), const Size(240, 135));
  });

  testWidgets('an image that fails to load shows nothing', (t) async {
    for (final region in <Rect?>[null, const Rect.fromLTWH(0, 0, 160, 90)]) {
      await pump(
        t,
        SeekThumbnail(
          thumbnail: thumbnail(region),
          imageProvider: (_) => BrokenSheet(),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(RawImage), findsNothing);
    }
  });

  testWidgets('loads over the network by default', (t) async {
    await pump(t, SeekThumbnail(thumbnail: thumbnail()));
    expect(
      t.widget<Image>(find.byType(Image)).image,
      NetworkImage(thumbnail().uri.toString()),
    );
    await t.pumpAndSettle(); // the test HTTP client answers 400
    expect(t.takeException(), isNull);
  });
}
