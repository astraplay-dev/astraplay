import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../controls/playback_handle.dart';
import '../controls/player_focus.dart';
import '../controls/player_labels.dart';
import '../look/player_icon.dart';
import 'overlay_pill.dart';

/// Counts down to the next video.
///
/// Add it to `TvPlayerControls.overlays` when the countdown should start. OK,
/// Enter or a click plays now. A click on the cross cancels, and so does Back:
/// inside the controls once the bar is hidden, and also if another overlay has
/// focus. At zero it plays by itself. Only one of [onPlayNext] and [onCancel] is
/// called, and only once; the countdown then hides itself, and you can remove
/// it.
///
/// It holds, and later goes on where it stopped, while
///
/// - the controls show their menu,
/// - the viewer has paused the video, but not when it stands at its end,
/// - the app is in the background (`hidden` or `paused`), or
/// - another route, such as a dialog, is on top.
///
/// A changed [countdown] is used only for a new widget, so give each video its
/// own key.
class TvNextUpCountdown extends StatefulWidget {
  /// Plays [title] after [countdown].
  const TvNextUpCountdown({
    super.key,
    required this.countdown,
    required this.title,
    required this.onPlayNext,
    required this.onCancel,
    this.handle,
  });

  /// How long to wait.
  final Duration countdown;

  /// The text shown, such as the name of the next episode.
  final String title;

  /// Called at zero, or when the viewer plays the next video now.
  final VoidCallback onPlayNext;

  /// Called when the viewer cancels.
  final VoidCallback onCancel;

  /// The player whose pause holds the countdown. Needed only outside
  /// `TvPlayerControls`; inside, it is their player by default.
  final TvPlaybackHandle? handle;

  @override
  State<TvNextUpCountdown> createState() => _TvNextUpCountdownState();
}

class _TvNextUpCountdownState extends State<TvNextUpCountdown> {
  /// Short, as holding loses the step that was running.
  static const Duration _step = Duration(milliseconds: 100);

  /// Players may stop a little before the duration they report.
  static const Duration _nearEnd = Duration(seconds: 1);

  late Duration _left = widget.countdown > Duration.zero
      ? widget.countdown
      : Duration.zero;
  Timer? _timer;
  bool _done = false;
  TvPlaybackHandle? _handle;
  PlayerFocusOwner? _owner;

  /// Whether a menu or another route is in the way.
  bool _covered = false;

  late final AppLifecycleListener _app;

  bool get _background => switch (WidgetsBinding.instance.lifecycleState) {
    AppLifecycleState.hidden || AppLifecycleState.paused => true,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    _app = AppLifecycleListener(onStateChange: (_) => _run());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final PlayerFocusScope? scope = PlayerFocusScope.maybeOf(context);
    _covered =
        (scope?.menuOpen ?? false) ||
        !(ModalRoute.isCurrentOf(context) ?? true);
    if (scope?.owner != _owner) {
      _owner?.removeBack(_cancel);
      _owner = scope?.owner;
      if (!_done) _owner?.addBack(_cancel);
    }
    _watch(widget.handle ?? scope?.handle);
  }

  @override
  void didUpdateWidget(TvNextUpCountdown old) {
    super.didUpdateWidget(old);
    _watch(widget.handle ?? PlayerFocusScope.maybeOf(context)?.handle);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _app.dispose();
    _owner?.removeBack(_cancel);
    _handle?.removeListener(_run);
    super.dispose();
  }

  void _watch(TvPlaybackHandle? handle) {
    if (handle != _handle) {
      _handle?.removeListener(_run);
      _handle = handle;
      handle?.addListener(_run);
    }
    _run();
  }

  bool get _paused {
    final TvPlaybackHandle? handle = _handle;
    if (handle == null || handle.isPlaying) return false;
    final Duration end = handle.duration;
    return end <= Duration.zero || handle.position < end - _nearEnd;
  }

  int get _seconds => (_left.inMicroseconds / 1000000).ceil();

  /// Counts, or holds, as things are now.
  void _run() {
    if (_done || _covered || _background || _paused) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= _next();
    }
  }

  Timer _next() {
    final Duration step = _left < _step ? _left : _step;
    return Timer(step, () {
      final int shown = _seconds;
      _left -= step;
      if (_left == Duration.zero) {
        _finish(widget.onPlayNext);
      } else {
        if (_seconds != shown) setState(() {});
        _timer = _next();
      }
    });
  }

  void _finish(VoidCallback then) {
    if (_done) return;
    _timer?.cancel();
    _owner?.removeBack(_cancel);
    setState(() => _done = true);
    then();
  }

  void _cancel() => _finish(widget.onCancel);

  KeyEventResult _onKey(KeyEvent event) {
    final bool ok = isOkKey(event.logicalKey);
    // Inside the controls Back hides the bar first, so they handle it.
    if (!ok && (_owner != null || !isBackKey(event.logicalKey))) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) {
      ok ? _finish(widget.onPlayNext) : _cancel();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return const SizedBox.shrink();
    final TvPlayerLabels labels = TvPlayerLabels.of(context);
    return TakesPlayerFocus(
      debugLabel: 'TvNextUpCountdown',
      onKey: _onKey,
      builder: (BuildContext context, bool focused) => OverlayPill(
        focused: focused,
        onTap: () => _finish(widget.onPlayNext),
        children: <Widget>[
          PlayerIcon(PlayerIconShape.play, semanticLabel: labels.playNow),
          Flexible(
            child: Text(
              widget.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text('$_seconds'),
          // For the pointer only: on the remote this is Back.
          GestureDetector(
            key: const ValueKey<String>('tv-next-up-cancel'),
            behavior: HitTestBehavior.opaque,
            onTap: _cancel,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: PlayerIcon(
                PlayerIconShape.close,
                semanticLabel: labels.cancel,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
