import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

/// One quality of the stream, such as 1280 by 720.
@immutable
class QoeRendition {
  /// A rendition of [width] by [height], with its [bitrate] if known.
  const QoeRendition(this.width, this.height, [this.bitrate]);

  /// Width in pixels.
  final int width;

  /// Height in pixels.
  final int height;

  /// Bits per second, or null if unknown.
  final int? bitrate;

  @override
  bool operator ==(Object other) =>
      other is QoeRendition &&
      other.width == width &&
      other.height == height &&
      other.bitrate == bitrate;

  @override
  int get hashCode => Object.hash(width, height, bitrate);

  @override
  String toString() => 'QoeRendition($width, $height, $bitrate)';
}

/// What `PlaybackQoe` reads from a player. It notifies its listeners when a
/// value changes.
///
/// Extend it for your own player, usually `with ChangeNotifier`, and mark your
/// class `base` or `final`. New members will come with a default, so your class
/// keeps compiling.
abstract base class QoeSource implements Listenable {
  /// Whether the player is playing.
  bool get isPlaying;

  /// Whether the player is waiting for data.
  bool get isBuffering;

  /// Current position.
  Duration get position;

  /// Total duration, or zero if unknown.
  Duration get duration;

  /// Whether playback has failed.
  bool get hasError;

  /// What failed, or null.
  String? get errorDescription;

  /// Whether the video has loaded.
  bool get isInitialized;

  /// Whether playback reached the end.
  bool get isCompleted;

  /// The quality now playing, or null if the player does not say.
  QoeRendition? get rendition => null;
}

/// Adapts a [VideoPlayerController] to [QoeSource].
final class VideoControllerQoeSource extends QoeSource {
  /// Wraps [controller]. A backend that knows the current quality can pass
  /// [rendition]; it is read when the controller notifies.
  VideoControllerQoeSource(this.controller, {this._rendition});

  /// The wrapped controller.
  final VideoPlayerController controller;

  final QoeRendition? Function()? _rendition;

  @override
  bool get isPlaying => controller.value.isPlaying;

  @override
  bool get isBuffering => controller.value.isBuffering;

  @override
  Duration get position => controller.value.position;

  @override
  Duration get duration => controller.value.duration;

  @override
  bool get hasError => controller.value.hasError;

  @override
  String? get errorDescription => controller.value.errorDescription;

  @override
  bool get isInitialized => controller.value.isInitialized;

  @override
  bool get isCompleted => controller.value.isCompleted;

  @override
  QoeRendition? get rendition => _rendition?.call();

  @override
  void addListener(VoidCallback listener) => controller.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      controller.removeListener(listener);
}
