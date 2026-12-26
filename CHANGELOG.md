## 0.1.0

First release: player controls for Flutter TV apps, driven by a remote.

### Added

- `TvPlayerControls`: controls over your video for the five-way keys, the media
  keys, Back and the Magic Remote pointer, with a progress bar that hides itself.
- Seeking by key press or by holding the key. Presses add up and are sent to the
  player one seek at a time. `onSeek` tells your app about each one.
- Settings menu: your own sections, such as quality, audio, subtitles or speed.
  `TvPlayerMenu` is the menu alone.
- `TvSkipButton`: a button to skip an intro or a recap.
- `TvNextUpCountdown`: a countdown to the next episode, which the viewer can
  cancel.
- Seek previews: `ThumbnailTrack` reads WebVTT thumbnail tracks, and
  `SeekThumbnail` draws one picture in controls of your own.
- `TvAdControls`: ad number, time left, play/pause, "Learn more" and "Skip ad",
  for any ad player.
- `PlaybackQoe`: startup time, rebuffers, watch time, quality changes and errors
  as events for your own analytics.
- `VideoControllerHandle` for `video_player`, and `TvPlaybackHandle` to extend
  for another player.
- `TvPlayerLabels`: the built-in texts, to translate them.
- Right-to-left locales: the menu and the overlays follow the app's direction.
