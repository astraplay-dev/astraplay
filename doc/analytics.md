# Playback analytics

`PlaybackQoe` measures what the viewer got: startup time, rebuffers, watch
time, quality changes and errors. It sends nothing over the network and has no
vendor SDK. Forward its events to your own analytics:

```dart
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
```

Tell it about seeks, so that waiting after a seek is not taken for a bad
network:

```dart
TvPlayerControls(handle: handle, onSeek: (_) => qoe.markSeek(), child: video);
```

`onSeek` covers the keys, the buttons and the skip button. Call
`qoe.markSeek()` yourself before a seek that your app makes, such as in the
`onSkip` of a skip button.

Use one `PlaybackQoe` per controller. Call `qoe.dispose()` when the player
closes, before or after you dispose the controller. `qoe.summary` gives the
totals at any time, so read it there if the viewer leaves before the end.

How things are counted:

- Startup lasts from `start()` until the player is playing, not buffering and
  the position has moved. Buffering before that is not a rebuffer. If your app
  does not autoplay, this includes the wait for the viewer to press play: call
  `start()` when the load begins, or when play is pressed, whichever you want
  to measure.
- Watch time leaves out pauses and buffering.
- `qoe.summary` includes a rebuffer that is still running once it has lasted
  1 s. Before that a late position may show that a seek caused it.
- A jump in position, backwards or more than 1 s ahead of the time played, is
  a seek. A rebuffer within 1 s of a seek is counted in `seekRebufferCount`
  and `seekRebufferTime`, not in `rebufferCount`, `rebufferTime` or
  `rebufferRatio`.
- After `markSeek`, all buffering until playback goes on is counted as caused by
  the seek, also when the player reports it or the new position late. A
  rebuffer of 1 s or more that is already running is ended, and the rest is
  counted as a seek rebuffer. A marked seek that shows in no report is forgotten
  when playback still goes on after 10 s.
- Buffering while paused is not a rebuffer, and pausing during a rebuffer ends
  it. Some players, such as `video_player` on Android, report "not playing" as
  soon as they buffer. For them a pause during a rebuffer cannot be seen, and
  the time counts until the buffering ends. A "not playing" within 200 ms of
  the start of a rebuffer is taken to be such a report.
- `QoeEnded` is sent once per play-through, so a replay sends it again. The
  totals add up across replays.
- Times come from a stopwatch, so a change of the TV's clock does not affect
  them.
- `VideoPlayerController` reports its position every 100 to 500 ms, so times
  are no finer than that.
- `video_player` does not say which quality is playing. If your backend does,
  pass `rendition:` to `VideoControllerQoeSource`.

For another player, extend `QoeSource`, in the same way as `TvPlaybackHandle`.
