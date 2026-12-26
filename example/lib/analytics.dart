import 'package:astraplay/astraplay.dart';
import 'package:video_player/video_player.dart';

/// Your app's analytics.
typedef LogEvent = void Function(String name, Map<String, Object> data);

/// Call before `controller.initialize()` if the video plays as soon as it has
/// loaded, so startup time includes loading.
PlaybackQoe trackPlayback(VideoPlayerController controller, LogEvent log) {
  final qoe = PlaybackQoe(VideoControllerQoeSource(controller));
  qoe.events.listen((QoeEvent event) {
    final at = <String, Object>{'position_ms': event.position.inMilliseconds};
    switch (event) {
      case QoeStarted(:final startupTime):
        log('video_start', {...at, 'startup_ms': startupTime.inMilliseconds});
      case QoeRebufferStarted():
        log('rebuffer_start', at);
      case QoeRebufferEnded(:final duration, :final causedBySeek):
        log('rebuffer_end', {
          ...at,
          'duration_ms': duration.inMilliseconds,
          'after_seek': causedBySeek,
        });
      case QoeRenditionChanged(:final to):
        log('quality_change', {...at, 'height': to.height});
      case QoeError(:final description):
        log('video_error', {...at, 'message': description});
      case QoeEnded(:final summary):
        log('video_end', {
          ...at,
          'watch_ms': summary.watchTime.inMilliseconds,
          'rebuffers': summary.rebufferCount,
          'seek_rebuffers': summary.seekRebufferCount,
          'rebuffer_ratio': summary.rebufferRatio,
        });
      // A later version may add event types.
      // ignore: unreachable_switch_default
      default:
        break;
    }
  });
  qoe.start();
  return qoe;
}
