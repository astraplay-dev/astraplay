import 'dart:async';

import 'package:astraplay/astraplay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'ad_demo.dart';
import 'analytics.dart';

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

  /// Measures this controller, and prints what it finds.
  late final PlaybackQoe _qoe;

  /// Seek previews. They are made for the default video only.
  ThumbnailTrack? _thumbnails;

  // Demo choices: they only move the check mark. An app would fill these
  // sections from its player.
  String _audio = 'English';
  String _subtitles = 'Off';

  /// Moves the picture along when the ads take the place of the controls, so that
  /// it is never taken out of the page: a browser pauses a video that is, and one
  /// that is told to play before it is back stays paused.
  final GlobalKey _pictureKey = GlobalKey();

  /// Whether the pretend ads are shown.
  bool _ads = false;

  /// Whether the video is in its last three seconds.
  bool _ending = false;

  /// Whether the viewer cancelled the countdown to the next video.
  bool _nextCancelled = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onPlayer);
    _qoe = trackPlayback(
      _controller,
      (String name, Map<String, Object> data) => debugPrint('$name $data'),
    );
    if (!const bool.hasEnvironment('STREAM_URL')) unawaited(_loadThumbnails());
    unawaited(_start());
  }

  /// Playback can also fail after it has started.
  void _onPlayer() {
    final VideoPlayerValue v = _controller.value;
    if (v.hasError && _error == null) {
      setState(() => _error = v.errorDescription);
    }
    final bool ending =
        v.duration > Duration.zero &&
        v.duration - v.position <= const Duration(seconds: 3);
    if (ending != _ending) {
      setState(() {
        _ending = ending;
        _nextCancelled = false;
      });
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

  /// An app would load the track from its server, without `fetch`.
  Future<void> _loadThumbnails() async {
    final ThumbnailTrack track = await ThumbnailTrack.load(
      Uri.parse('assets/thumbs.vtt'),
      fetch: (Uri uri) => rootBundle.loadString('$uri'),
    );
    if (mounted) setState(() => _thumbnails = track);
  }

  /// The next video of this demo is the same one again.
  Future<void> _playNext() async {
    _qoe.markSeek();
    await _controller.seekTo(Duration.zero);
    await _controller.play();
  }

  PlayerMenuSection _demoSection(
    String title,
    List<String> labels,
    String selected,
    ValueChanged<String> onSelect,
  ) => PlayerMenuSection(
    id: title,
    title: title,
    selectedId: selected,
    options: <PlayerMenuOption>[
      for (final String label in labels)
        PlayerMenuOption(id: label, label: label),
    ],
    onSelect: (PlayerMenuOption o) => setState(() => onSelect(o.id)),
  );

  List<PlayerMenuSection> get _menu => <PlayerMenuSection>[
    PlayerMenuSection(
      id: 'speed',
      title: 'Speed',
      selectedId: '${_controller.value.playbackSpeed}',
      options: <PlayerMenuOption>[
        for (final double speed in <double>[0.5, 1.0, 1.25, 1.5, 2.0])
          PlayerMenuOption(id: '$speed', label: '${speed}x'),
      ],
      onSelect: (PlayerMenuOption o) async {
        await _controller.setPlaybackSpeed(double.parse(o.id));
        if (mounted) setState(() {});
      },
    ),
    _demoSection(
      'Audio (demo)',
      const <String>['English', 'Hindi', 'Arabic'],
      _audio,
      (String v) => _audio = v,
    ),
    _demoSection(
      'Subtitles (demo)',
      const <String>['Off', 'English', 'Hindi', 'Arabic', 'French', 'German'],
      _subtitles,
      (String v) => _subtitles = v,
    ),
    PlayerMenuSection(
      id: 'ads',
      title: 'Ads (demo)',
      options: const <PlayerMenuOption>[
        PlayerMenuOption(id: 'show', label: 'Show two ads'),
      ],
      onSelect: (_) => _showAds(),
    ),
  ];

  /// Pauses the video and shows the ads in the place of its controls.
  Future<void> _showAds() async {
    await _controller.pause();
    if (mounted) setState(() => _ads = true);
  }

  void _endAds() {
    setState(() => _ads = false);
    unawaited(_controller.play());
  }

  @override
  void dispose() {
    _controller.removeListener(_onPlayer);
    _qoe.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // In the place of the controls, in one frame, so that focus moves along.
    if (_ads) {
      return Scaffold(
        body: AdBreak(
          onDone: _endAds,
          onBack: () => Navigator.of(context).maybePop(),
          video: _error == null && _controller.value.isInitialized
              ? AspectRatio(
                  key: _pictureKey,
                  aspectRatio: _controller.value.aspectRatio,
                  child: VideoPlayer(_controller),
                )
              : null,
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: TvPlayerControls(
        handle: _handle,
        onBack: () => Navigator.of(context).maybePop(),
        onSeek: (_) => _qoe.markSeek(),
        thumbnails: _thumbnails,
        thumbnailImageProvider: (Uri uri) => AssetImage('$uri'),
        menu: _menu,
        overlays: <Widget>[
          TvSkipButton(
            handle: _handle,
            from: const Duration(seconds: 1),
            to: const Duration(seconds: 4),
            label: 'Skip intro',
          ),
          if (_ending && !_nextCancelled)
            TvNextUpCountdown(
              countdown: const Duration(seconds: 5),
              title: 'Next: the same video',
              onPlayNext: _playNext,
              // The widget would be a new one after the ads.
              onCancel: () => setState(() => _nextCancelled = true),
            ),
        ],
        child: Center(
          child: _error != null
              ? Text('Cannot play: $_error')
              : _controller.value.isInitialized
              ? AspectRatio(
                  key: _pictureKey,
                  aspectRatio: _controller.value.aspectRatio,
                  child: VideoPlayer(_controller),
                )
              : const Text('Loading'),
        ),
      ),
    );
  }
}
