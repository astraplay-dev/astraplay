import 'dart:async';

import 'package:flutter/foundation.dart';

import 'playback_handle.dart';

/// Sends the viewer's seeks to the player and remembers where they are headed,
/// as a player may report the old position for a while after `seekTo`.
///
/// At most one `seekTo` is in flight. Presses made meanwhile only move the
/// [target]; when the call ends, one more goes to the latest target if that is
/// not where the call went. So held keys send few seeks, and seeks cannot
/// complete out of order. A call still running after [_limit] is treated as
/// finished.
///
/// The [target] stays while a call runs. After the last one it is dropped
/// - when the position is within [_near] of it,
/// - at once if that call failed, or
/// - after [_patience], for a player that landed further off (they seek to
///   keyframes).
class SeekTracker {
  /// Calls [onChanged] when [target] or [preview] change on their own, that
  /// is not during a call to this object.
  SeekTracker(this.onChanged, {this.onSend});

  static const Duration _near = Duration(seconds: 1);
  static const Duration _patience = Duration(seconds: 2);
  static const Duration _limit = Duration(seconds: 10);
  static const Duration _previewFor = Duration(milliseconds: 1500);

  /// Told about changes made by timers and finished seeks.
  final VoidCallback onChanged;

  /// Told where each `seekTo` goes, just before it is called.
  final ValueChanged<Duration>? onSend;

  /// Where the player is headed, or null when its position can be trusted.
  Duration? get target => _target;
  Duration? _target;

  /// The target to show a preview for: set for a short time after a seek.
  Duration? get preview => _preview;
  Duration? _preview;

  /// Told when the skip to the [target] is over.
  VoidCallback? _onEnd;

  /// Whether a skip made with [seekTo] is under way.
  bool get skipping => _onEnd != null;

  /// Numbers the calls, so that one that ends after it was given up on, or
  /// after [reset], is ignored.
  int _call = 0;
  bool _busy = false;
  Timer? _overdue;
  Timer? _settle;
  Timer? _previewEnd;

  /// Seeks [handle] by [delta] from the [target], or else from its position.
  void seek(TvPlaybackHandle handle, Duration delta) {
    _aim(handle, (_target ?? handle.position) + delta);
    _previewEnd?.cancel();
    _preview = _target;
    _previewEnd = Timer(_previewFor, () {
      _preview = null;
      onChanged();
    });
  }

  /// Seeks [handle] to [to], without a preview. Calls [onEnd] once, when the
  /// [target] is dropped, the call hit [_limit] or another seek came.
  void seekTo(TvPlaybackHandle handle, Duration to, VoidCallback onEnd) {
    hidePreview();
    _aim(handle, to);
    _onEnd = onEnd;
  }

  void _endSkip() {
    final VoidCallback? onEnd = _onEnd;
    _onEnd = null;
    onEnd?.call();
  }

  void _aim(TvPlaybackHandle handle, Duration to) {
    final Duration end = handle.duration;
    if (to < Duration.zero) to = Duration.zero;
    // A zero duration means unknown (not initialized yet, or live).
    if (end > Duration.zero && to > end) to = end;

    _target = to;
    _settle?.cancel();
    if (!_busy) _send(handle, to);
    _endSkip();
  }

  void _send(TvPlaybackHandle handle, Duration to) {
    final int call = ++_call;
    _busy = true;
    onSend?.call(to);
    void end({bool failed = false, bool late = false}) {
      if (call != _call) return;
      _call++;
      _busy = false;
      _overdue?.cancel();
      _ended(handle, to, failed);
      // One that waited for this call has only just been sent.
      if (late && !_busy) _endSkip();
    }

    _overdue = Timer(_limit, () => end(late: true));
    unawaited(
      Future<void>.sync(() => handle.seekTo(to)).then(
        (_) => end(),
        onError: (Object e) {
          debugPrint('TvPlayerControls: seek failed: $e');
          end(failed: true);
        },
      ),
    );
  }

  /// What follows a call to [to] that finished, failed or was given up on.
  void _ended(TvPlaybackHandle handle, Duration to, bool failed) {
    final Duration? target = _target;
    if (target == null) return;
    if (target != to) {
      _send(handle, target);
    } else if (failed) {
      _target = null;
      hidePreview();
      onChanged();
      _endSkip();
    } else {
      _settle = Timer(_patience, () {
        _target = null;
        onChanged();
        _endSkip();
      });
      if (arrive(handle.position)) onChanged();
    }
  }

  /// Drops the target if [position] shows the player got there. Returns
  /// whether it did. Nothing counts while a call is in flight: the position
  /// may be the old one, as after Right then Left.
  bool arrive(Duration position) {
    final Duration? target = _target;
    if (target == null || _busy) return false;
    if ((position - target).abs() > _near) return false;
    _settle?.cancel();
    _target = null;
    _endSkip();
    return true;
  }

  /// Stops showing the preview.
  void hidePreview() {
    _previewEnd?.cancel();
    _preview = null;
  }

  /// Forgets everything, as for another player or when closing.
  void reset() {
    _call++;
    _busy = false;
    _overdue?.cancel();
    _settle?.cancel();
    _target = null;
    // Later, as the widgets may be building now.
    if (skipping) scheduleMicrotask(_onEnd!);
    _onEnd = null;
    hidePreview();
  }
}
