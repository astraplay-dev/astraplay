# A complete app, and other players

## The app

A whole app: a home screen and a player screen with the controls.
[`example/lib/main.dart`](../example/lib/main.dart) is the same app with a menu, a
skip button, a next-up countdown, seek previews, two pretend ads and
playback analytics.

```dart
import 'dart:async';

import 'package:astraplay/astraplay.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// The video to play. Another one, such as an HLS stream:
/// `--dart-define=STREAM_URL=https://example.com/master.m3u8`.
const String videoUrl = String.fromEnvironment(
  'STREAM_URL',
  defaultValue:
      'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4',
);

void main() => runApp(const ExampleApp());

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) =>
      MaterialApp(theme: ThemeData.dark(), home: const HomePage());
}

/// The first screen. It leaves Back alone, so the platform can act on it.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(
        autofocus: true,
        // A border that is easy to see from the sofa.
        style: ButtonStyle(
          side: WidgetStateProperty.resolveWith(
            (Set<WidgetState> states) => states.contains(WidgetState.focused)
                ? const BorderSide(color: Colors.white, width: 4)
                : null,
          ),
        ),
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const PlayerPage())),
        child: const Text('Play video'),
      ),
    ),
  );
}

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key});

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  final VideoPlayerController _controller = VideoPlayerController.networkUrl(
    Uri.parse(videoUrl),
  );
  late final TvPlaybackHandle _handle = VideoControllerHandle(_controller);
  Object? _error;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onPlayer);
    unawaited(_start());
  }

  /// Playback can also fail after it has started.
  void _onPlayer() {
    final VideoPlayerValue v = _controller.value;
    if (v.hasError && _error == null) {
      setState(() => _error = v.errorDescription);
    }
  }

  Future<void> _start() async {
    try {
      await _controller.initialize();
      // Back may have closed the screen while the video was loading.
      if (!mounted) return;
      setState(() {});
      await _controller.play();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onPlayer);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: TvPlayerControls(
        handle: _handle,
        onBack: () => Navigator.of(context).maybePop(),
        child: Center(
          child: _error != null
              ? Text('Cannot play: $_error')
              : _controller.value.isInitialized
              ? AspectRatio(
                  aspectRatio: _controller.value.aspectRatio,
                  child: VideoPlayer(_controller),
                )
              : const Text('Loading'),
        ),
      ),
    );
  }
}
```

## Another player

Extend `TvPlaybackHandle`. Your class must be `base` or `final`:

```dart
final class MyHandle extends TvPlaybackHandle with ChangeNotifier {
  // isPlaying, position, duration, play(), pause() and seekTo().
  // Call notifyListeners() when a value changes.
}
```

Keep one object per player, for example in your `State`. A new object is a new
player to the controls: it ends the seek under way. `VideoControllerHandle` may
be created in `build`, as two of them for one controller are equal.
