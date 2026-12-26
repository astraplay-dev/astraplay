import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

/// What `TvPlayerControls` needs from a player.
///
/// Extend it for your own player, usually `with ChangeNotifier`, and mark your
/// class `base` or `final`. New members will come with a default, so your class
/// keeps compiling.
///
/// Create one object per player and keep it, for example in a `State`: another
/// handle means another player, and ends the seek under way. An object that you
/// create in `build` needs `==` and `hashCode`, as [VideoControllerHandle] has.
abstract base class TvPlaybackHandle implements Listenable {
  /// Whether playback is running.
  bool get isPlaying;

  /// Current position.
  Duration get position;

  /// Total duration, or zero if unknown.
  Duration get duration;

  /// Starts playback.
  Future<void> play();

  /// Pauses playback.
  Future<void> pause();

  /// Seeks to [position].
  Future<void> seekTo(Duration position);
}

/// Adapts a [VideoPlayerController] to [TvPlaybackHandle].
///
/// Two handles for the same controller are equal, so you may create one in
/// `build`.
final class VideoControllerHandle extends TvPlaybackHandle {
  /// Wraps [controller].
  VideoControllerHandle(this.controller);

  /// The wrapped controller.
  final VideoPlayerController controller;

  @override
  bool get isPlaying => controller.value.isPlaying;

  @override
  Duration get position => controller.value.position;

  @override
  Duration get duration => controller.value.duration;

  @override
  Future<void> play() => controller.play();

  @override
  Future<void> pause() => controller.pause();

  @override
  Future<void> seekTo(Duration position) => controller.seekTo(position);

  @override
  void addListener(VoidCallback listener) => controller.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      controller.removeListener(listener);

  @override
  bool operator ==(Object other) =>
      other is VideoControllerHandle && other.controller == controller;

  @override
  int get hashCode => controller.hashCode;
}
