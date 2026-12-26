import 'qoe_source.dart';

/// Totals for one playback.
class QoeSummary {
  /// A summary with the given totals.
  const QoeSummary({
    this.startupTime,
    this.rebufferCount = 0,
    this.rebufferTime = Duration.zero,
    this.seekRebufferCount = 0,
    this.seekRebufferTime = Duration.zero,
    this.watchTime = Duration.zero,
  });

  /// Time from `start()` until the picture moved, or null if it has not yet.
  final Duration? startupTime;

  /// Number of rebuffers, without those caused by a seek.
  final int rebufferCount;

  /// Time spent in the rebuffers that [rebufferCount] counts.
  final Duration rebufferTime;

  /// Number of rebuffers caused by a seek.
  final int seekRebufferCount;

  /// Time spent in the rebuffers that [seekRebufferCount] counts.
  final Duration seekRebufferTime;

  /// Time spent playing, without pauses and buffering.
  final Duration watchTime;

  /// [rebufferTime] divided by [watchTime] plus [rebufferTime], from 0 to 1.
  double get rebufferRatio {
    final total = watchTime + rebufferTime;
    return total == Duration.zero
        ? 0
        : rebufferTime.inMicroseconds / total.inMicroseconds;
  }
}

/// Something that happened during playback.
///
/// A later version may add event types, so give a `switch` over it a default
/// case.
sealed class QoeEvent {
  /// An event at time [at] and video position [position].
  const QoeEvent({required this.at, required this.position});

  /// When it happened.
  final DateTime at;

  /// Where in the video it happened.
  final Duration position;
}

/// The picture started to move. Sent once.
final class QoeStarted extends QoeEvent {
  /// Startup took [startupTime].
  const QoeStarted({
    required super.at,
    required super.position,
    required this.startupTime,
  });

  /// Time since `start()`.
  final Duration startupTime;
}

/// Playback stopped to wait for data.
final class QoeRebufferStarted extends QoeEvent {
  /// A rebuffer began.
  const QoeRebufferStarted({
    required super.at,
    required super.position,
    this.causedBySeek = false,
  });

  /// Whether a seek just before caused it. A player may report the buffering
  /// before the new position, so [QoeRebufferEnded.causedBySeek] is final.
  final bool causedBySeek;
}

/// A rebuffer is over.
final class QoeRebufferEnded extends QoeEvent {
  /// A rebuffer that lasted [duration] ended.
  const QoeRebufferEnded({
    required super.at,
    required super.position,
    required this.duration,
    this.causedBySeek = false,
  });

  /// How long it lasted.
  final Duration duration;

  /// Whether a seek caused it. Such a rebuffer is in the seek totals of
  /// [QoeSummary] and not in the ratio.
  final bool causedBySeek;
}

/// The player switched quality.
final class QoeRenditionChanged extends QoeEvent {
  /// The quality went from [from] to [to].
  const QoeRenditionChanged({
    required super.at,
    required super.position,
    required this.from,
    required this.to,
  });

  /// The quality before.
  final QoeRendition from;

  /// The quality now.
  final QoeRendition to;
}

/// Playback failed. Sent once for each error.
final class QoeError extends QoeEvent {
  /// The player reported [description].
  const QoeError({
    required super.at,
    required super.position,
    required this.description,
  });

  /// What the player said.
  final String description;
}

/// Playback reached the end. Sent once per play-through, so a replay sends it
/// again.
final class QoeEnded extends QoeEvent {
  /// The video ended with these totals.
  const QoeEnded({
    required super.at,
    required super.position,
    required this.summary,
  });

  /// Totals up to the end.
  final QoeSummary summary;
}
