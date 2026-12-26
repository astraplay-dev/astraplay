# astraplay example

A home screen and a player screen, with a settings menu, a skip button, a
next-up countdown, seek previews, two pretend ads and playback analytics. All of
it is in
[`example/lib/main.dart`](https://github.com/astraplay-dev/astraplay/blob/main/example/lib/main.dart).

## Run it

It has a web runner only. In the `example` folder:

```sh
flutter run -d chrome
```

Use the arrow keys, Enter and Escape in place of the remote.

- Press Down twice for the settings menu. Speed works; audio and subtitles are
  demo sections that only move the check mark. "Show two ads" is in the last
  section.
- "Skip intro" shows from 1 s to 4 s.
- Left and Right show a preview picture, made for this example. The pictures
  are numbers, one for each second.
- A countdown of 5 s to the next video starts 3 s before the end. The next
  video is the same one.

A new button or countdown ignores OK for its first second. With the bar shown,
Up moves between them and play/pause.

The console shows what `PlaybackQoe` measures.

To play another video, such as an HLS stream (without preview pictures):

```sh
flutter run -d chrome --dart-define=STREAM_URL=https://example.com/master.m3u8
```

HLS plays only where the browser itself can play it.

## The smallest version

One video with the controls and a skip button:

```dart
import 'package:astraplay/astraplay.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

void main() => runApp(const MaterialApp(home: PlayerPage()));

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key});

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  final controller = VideoPlayerController.networkUrl(
    Uri.parse(
      'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4',
    ),
  );
  late final handle = VideoControllerHandle(controller);
  late final Future<void> loading = controller.initialize();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    body: TvPlayerControls(
      handle: handle,
      overlays: [
        TvSkipButton(
          handle: handle,
          from: const Duration(seconds: 1),
          to: const Duration(seconds: 4),
          label: 'Skip intro',
        ),
      ],
      child: FutureBuilder<void>(
        future: loading,
        builder: (context, video) => video.hasError
            ? const Center(child: Text('Cannot play this video'))
            : VideoPlayer(controller),
      ),
    ),
  );
}
```

Press OK to play.
