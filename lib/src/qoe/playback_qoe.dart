import 'dart:async';

import 'qoe_event.dart';
import 'qoe_source.dart';

/// Measures the quality of one playback: startup time, rebuffers and watch
/// time. It reads a [QoeSource] and sends [events]. Nothing leaves the device;
/// forward the events to your own analytics.
///
/// It only sees what the source notifies, so times are as fine as those
/// notifications.
class PlaybackQoe {
  /// Tracks [source]. [clock] gives the time. By default it is the present
  /// time at construction plus a [Stopwatch], so correcting the TV's clock
  /// does not change the results. Where a [clock] goes backwards, that step
  /// counts as no time.
  PlaybackQoe(this.source, {DateTime Function()? clock})
    : _clock = clock ?? _steadyClock();

  /// The player being measured.
  final QoeSource source;

  final DateTime Function() _clock;
  final StreamController<QoeEvent> _events =
      StreamController<QoeEvent>.broadcast();

  static DateTime Function() _steadyClock() {
    final origin = DateTime.now();
    final stopwatch = Stopwatch()..start();
    return () => origin.add(stopwatch.elapsed);
  }

  // Allowed lead of the position over the clock, and how close a seek and a
  // stall must be for one to have caused the other.
  static const Duration _slack = Duration(seconds: 1);

  // A player that reports "not playing" because it buffers does so at once.
  // Later than this, it is the viewer pausing.
  static const Duration _sameMoment = Duration(milliseconds: 200);

  // A marked seek that shows in no report, such as a very short one, is
  // forgotten when playback still goes on after this time.
  static const Duration _markLimit = Duration(seconds: 10);

  // Time passed on the clock, counting forward steps only. All durations come
  // from it.
  DateTime? _reading;
  Duration _elapsed = Duration.zero;

  Duration? _startedAt;
  bool _disposed = false;

  Duration? _startupTime;
  int _rebufferCount = 0;
  Duration _rebufferTime = Duration.zero;
  int _seekRebufferCount = 0;
  Duration _seekRebufferTime = Duration.zero;
  Duration _watchTime = Duration.zero;

  // What the source last said.
  Duration _position = Duration.zero;
  Duration _seenAt = Duration.zero;
  bool _wasPlaying = false;
  bool _wasAdvancing = false;
  QoeRendition? _rendition;
  String? _error;

  Duration _startupFrom = Duration.zero;
  bool _ended = false;
  Duration? _seekAt;

  // When a seek was marked, until playback goes on after it, and whether it has
  // shown yet, as a jump or as buffering.
  Duration? _markedAt;
  bool _markSeen = false;
  Duration? _watchSince;
  Duration? _stallSince;
  bool _stallBySeek = false;

  /// What happens during playback. A broadcast stream: listen before [start].
  Stream<QoeEvent> get events => _events.stream;

  /// The totals so far, including what is running now.
  ///
  /// A rebuffer without a known cause is included once it has lasted a second,
  /// or has ended. Before that a late position may still show that a seek caused
  /// it. So no count goes down.
  QoeSummary get summary {
    _tick();
    return _snapshot();
  }

  /// Call when loading begins. Startup time is measured from here. Later calls
  /// do nothing.
  void start() {
    if (_disposed || _startedAt != null) return;
    _tick();
    _startedAt = _seenAt = _elapsed;
    _position = _startupFrom = source.position;
    _rendition = source.rendition;
    source.addListener(_onChange);
    // It may have failed before now.
    _onChange();
  }

  /// Call just before you seek the player, for example from
  /// `TvPlayerControls.onSeek`. Buffering from now until playback goes on is
  /// then counted as caused by the seek, however late the player reports it or
  /// the new position. A rebuffer that has lasted a second or more ends here, and
  /// one caused by the seek begins.
  ///
  /// Without it, a seek is known only from the jump in position. Before
  /// [start] it does nothing.
  void markSeek() {
    if (_disposed || _startedAt == null) return;
    final at = _tick();
    _markedAt = _elapsed;
    _markSeen = false;
    final since = _stallSince;
    if (since == null || _stallBySeek) return;
    if (_elapsed - since < _slack) {
      _stallBySeek = true;
    } else {
      _endStall(at, _position);
      _beginStall(at, _position);
    }
  }

  /// Stops tracking and closes [events]. An open rebuffer is counted.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_startedAt != null) {
      source.removeListener(_onChange);
      final at = _tick();
      _endStall(at, _position);
      _watch(false);
    }
    unawaited(_events.close());
  }

  /// Reads the clock, moves [_elapsed] on and returns the reading.
  DateTime _tick() {
    final now = _clock();
    final last = _reading;
    if (last != null && now.isAfter(last)) _elapsed += now.difference(last);
    _reading = now;
    return now;
  }

  void _onChange() {
    final at = _tick();
    final now = _elapsed;
    final failed = source.hasError;
    // A failed player may reset its position, so keep the last good one.
    final position = failed ? _position : source.position;
    final playing = !failed && source.isPlaying;
    final buffering = !failed && source.isBuffering;
    final duration = source.duration;
    final completed = !failed && duration > Duration.zero && source.isCompleted;

    _checkRendition(at, position);

    // The position can only have moved on by the time spent playing.
    final played = _wasAdvancing ? now - _seenAt : Duration.zero;
    final moved = position - _position;
    final seeked = moved < Duration.zero || moved > played + _slack;
    if (seeked) {
      _seekAt = now;
      // Some players report the buffering before the new position.
      final since = _stallSince;
      if (since != null && now - since < _slack) {
        _stallBySeek = true;
      }
    }

    // Playing again before the end is a replay.
    if (_ended && !completed && playing && position + _slack < duration) {
      _ended = false;
    }

    if (_startupTime == null) {
      if (!playing || seeked) {
        _startupFrom = position;
      } else if (!buffering && position > _startupFrom) {
        final time = now - _startedAt!;
        _startupTime = time;
        _events.add(QoeStarted(at: at, position: position, startupTime: time));
      }
    }
    final started = _startupTime != null;

    final since = _stallSince;
    if (since != null) {
      final paused = _wasPlaying && !playing && now - since > _sameMoment;
      if (!buffering || completed || paused) _endStall(at, position);
    } else if (started &&
        !_ended &&
        !completed &&
        buffering &&
        // Some players report "not playing" as soon as they buffer.
        (playing || _wasPlaying)) {
      _beginStall(at, position);
    }

    final marked = _markedAt;
    if (marked != null) {
      if (seeked || _stallSince != null) {
        _markSeen = true;
      } else if (playing &&
          !buffering &&
          moved > Duration.zero &&
          (_markSeen || now - marked > _markLimit)) {
        _markedAt = null;
      }
    }

    final ending = completed && started && !_ended;
    if (ending) _ended = true;
    _watch(started && !_ended && playing && !buffering);
    if (ending) {
      _events.add(QoeEnded(at: at, position: position, summary: _snapshot()));
    }

    final error = failed ? source.errorDescription ?? 'Unknown error' : null;
    if (error != null && error != _error) {
      _events.add(QoeError(at: at, position: position, description: error));
    }
    _error = error;

    _position = position;
    _seenAt = now;
    _wasPlaying = playing;
    _wasAdvancing = playing && !buffering;
  }

  void _checkRendition(DateTime at, Duration position) {
    final from = _rendition;
    final to = source.rendition;
    if (to == null || to == from) return;
    _rendition = to;
    if (from != null) {
      _events.add(
        QoeRenditionChanged(at: at, position: position, from: from, to: to),
      );
    }
  }

  void _beginStall(DateTime at, Duration position) {
    final seek = _seekAt;
    _stallSince = _elapsed;
    _stallBySeek =
        _markedAt != null || (seek != null && _elapsed - seek <= _slack);
    _events.add(
      QoeRebufferStarted(
        at: at,
        position: position,
        causedBySeek: _stallBySeek,
      ),
    );
  }

  // A stall is counted here, when it is known whether a seek caused it.
  void _endStall(DateTime at, Duration position) {
    final since = _stallSince;
    if (since == null) return;
    final duration = _elapsed - since;
    _stallSince = null;
    if (_stallBySeek) {
      _seekRebufferCount++;
      _seekRebufferTime += duration;
    } else {
      _rebufferCount++;
      _rebufferTime += duration;
    }
    _events.add(
      QoeRebufferEnded(
        at: at,
        position: position,
        duration: duration,
        causedBySeek: _stallBySeek,
      ),
    );
  }

  void _watch(bool watching) {
    final since = _watchSince;
    if (watching) {
      _watchSince ??= _elapsed;
    } else if (since != null) {
      _watchTime += _elapsed - since;
      _watchSince = null;
    }
  }

  QoeSummary _snapshot() {
    final watch = _watchSince;
    final stall = _stallSince;
    final running = stall == null ? Duration.zero : _elapsed - stall;
    final bySeek = stall != null && _stallBySeek;
    // Not while _onChange or markSeek can still make it one caused by a seek.
    final byNetwork = stall != null && !_stallBySeek && running >= _slack;
    return QoeSummary(
      startupTime: _startupTime,
      rebufferCount: _rebufferCount + (byNetwork ? 1 : 0),
      rebufferTime: _rebufferTime + (byNetwork ? running : Duration.zero),
      seekRebufferCount: _seekRebufferCount + (bySeek ? 1 : 0),
      seekRebufferTime: _seekRebufferTime + (bySeek ? running : Duration.zero),
      watchTime:
          _watchTime + (watch == null ? Duration.zero : _elapsed - watch),
    );
  }
}
