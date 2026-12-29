import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../controls/playback_handle.dart';
import '../controls/player_focus.dart';
import '../controls/seek_tracker.dart';
import '../look/player_icon.dart';
import 'overlay_pill.dart';

/// A button that skips a part of the video, such as the intro. It is visible
/// while the position is in `[from, to)`, but not while the player reports a
/// duration of zero: before the video has loaded, or in some live streams.
///
/// Put it in `TvPlayerControls.overlays`. While it is visible, OK goes to it
/// and the other keys keep working in the controls. OK, Enter or a click
/// skips.
///
/// The button then goes away, so a slow seek cannot be started twice, and the
/// controls ignore OK until the seek is over. It is offered again if the
/// position is in the range after that: the seek failed, another seek replaced
/// it, it took more than 10 s, or the viewer went back. With [onSkip], it is
/// offered again only once the position has left the range.
class TvSkipButton extends StatefulWidget {
  /// Offers to skip from [from] to [to].
  const TvSkipButton({
    super.key,
    required this.handle,
    required this.from,
    required this.to,
    required this.label,
    this.onSkip,
  });

  /// The player to watch and to seek. Pass the same object as to the
  /// controls: the seek then replaces one that the keys started.
  final TvPlaybackHandle handle;

  /// Where the part starts.
  final Duration from;

  /// Where the part ends, and where a skip goes.
  final Duration to;

  /// The text on the button, such as "Skip intro".
  final String label;

  /// Called instead of seeking to [to].
  final VoidCallback? onSkip;

  @override
  State<TvSkipButton> createState() => _TvSkipButtonState();
}

class _TvSkipButtonState extends State<TvSkipButton> {
  /// The seek of this button is under way. Only its end clears this, as a
  /// player may report other positions meanwhile.
  bool _seeking = false;

  /// [TvSkipButton.onSkip] was called, and the position has not left the range
  /// since.
  bool _called = false;

  /// Numbers the skips, so that the end of an older one is ignored.
  int _skipNumber = 0;

  /// A skip was made. Players may land a little before [TvSkipButton.to], and
  /// that is not a reason to offer it again.
  bool _skipped = false;
  static const Duration _near = Duration(seconds: 1);

  late bool _visible = _wanted();

  /// For a player that the controls around the button do not have.
  SeekTracker? _own;

  /// Works out whether to offer the skip at the current position.
  bool _wanted() {
    final Duration at = widget.handle.position;
    if (at < widget.from || at >= widget.to) {
      _called = _skipped = false;
      return false;
    }
    if (widget.handle.duration <= Duration.zero || _seeking || _called) {
      return false;
    }
    if (at < widget.to - _near) _skipped = false;
    return !_skipped;
  }

  @override
  void initState() {
    super.initState();
    widget.handle.addListener(_update);
  }

  @override
  void didUpdateWidget(TvSkipButton old) {
    super.didUpdateWidget(old);
    if (old.handle != widget.handle) {
      old.handle.removeListener(_update);
      widget.handle.addListener(_update);
    }
    if (old.handle != widget.handle ||
        old.from != widget.from ||
        old.to != widget.to) {
      _own?.reset();
      _skipNumber++;
      _seeking = _called = _skipped = false;
    }
    _visible = _wanted();
  }

  @override
  void dispose() {
    widget.handle.removeListener(_update);
    _own?.reset();
    super.dispose();
  }

  void _update() {
    if (!mounted) return;
    _own?.arrive(widget.handle.position);
    final bool visible = _wanted();
    if (visible != _visible) setState(() => _visible = visible);
  }

  void _skip() {
    if (!_visible) return;
    final int number = ++_skipNumber;
    final VoidCallback? onSkip = widget.onSkip;
    _seeking = onSkip == null;
    _called = onSkip != null;
    _skipped = true;
    _update();
    if (onSkip != null) {
      onSkip();
      return;
    }
    final TvPlaybackHandle handle = widget.handle;
    final Duration to = widget.to;
    void ended() {
      if (number != _skipNumber) return;
      _seeking = false;
      _update();
    }

    final PlayerFocusOwner? controls = PlayerFocusScope.maybeOf(context)?.owner;
    if (controls == null || !controls.seekTo(handle, to, ended)) {
      (_own ??= SeekTracker(() {})).seekTo(handle, to, ended);
    }
  }

  KeyEventResult _onKey(KeyEvent event) {
    if (!isOkKey(event.logicalKey)) return KeyEventResult.ignored;
    if (event is KeyDownEvent) _skip();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => _visible
      ? TakesPlayerFocus(
          debugLabel: 'TvSkipButton',
          onKey: _onKey,
          builder: (BuildContext context, bool focused) => OverlayPill(
            focused: focused,
            onTap: _skip,
            children: <Widget>[
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const PlayerIcon(PlayerIconShape.next),
            ],
          ),
        )
      : const SizedBox.shrink();
}
