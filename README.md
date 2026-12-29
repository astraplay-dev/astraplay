<img src="https://raw.githubusercontent.com/astraplay-dev/astraplay/assets/0.1.0/logo.png" width="240" alt="AstraPlay">

# astraplay

Player controls for Flutter TV apps, driven by a TV remote: a widget that you
put over your video, not a video player.

[![pub version](https://img.shields.io/pub/v/astraplay)](https://pub.dev/packages/astraplay)
[![pub points](https://img.shields.io/pub/points/astraplay)](https://pub.dev/packages/astraplay/score)
[![CI](https://github.com/astraplay-dev/astraplay/actions/workflows/ci.yml/badge.svg)](https://github.com/astraplay-dev/astraplay/actions/workflows/ci.yml)
[![license](https://img.shields.io/github/license/astraplay-dev/astraplay)](https://github.com/astraplay-dev/astraplay/blob/main/LICENSE)

<img src="https://raw.githubusercontent.com/astraplay-dev/astraplay/assets/0.1.0/hero.avif" width="720" alt="A film with player controls at the bottom. Remote keys light up as they are pressed: playback pauses, a seek shows a preview picture, and a settings menu opens and closes.">

Footage: [Sintel](https://durian.blender.org), © Blender Foundation, CC BY 3.0, cropped, cut and slowed down. The remote on the right is part of the demo, not of the package.

Playback comes from [`video_player`](https://pub.dev/packages/video_player) and
the implementation your platform uses, or from
[another player](https://github.com/astraplay-dev/astraplay/blob/main/doc/getting-started.md#another-player)
through a small adapter. The package has no platform code of its own.

## Install

```sh
flutter pub add astraplay video_player
```

This adds both to your `pubspec.yaml`:

```yaml
dependencies:
  astraplay: ^0.1.0
  video_player: ^2.14.0
```

It needs Flutter 3.44 or later (Dart 3.12).

## Quick start

Wrap the video in `TvPlayerControls` and give it a handle to the player:

```dart
import 'package:astraplay/astraplay.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key, required this.controller});

  final VideoPlayerController controller; // initialized by your app

  @override
  Widget build(BuildContext context) => TvPlayerControls(
    handle: VideoControllerHandle(controller),
    onBack: () => Navigator.of(context).maybePop(),
    child: VideoPlayer(controller),
  );
}
```

The video fills the screen here. To keep its shape, put it in a `Center` with an
`AspectRatio`, as the
[complete app](https://github.com/astraplay-dev/astraplay/blob/main/doc/getting-started.md)
does. That page also covers loading and errors.

**On webOS**, add `"disableBackHistoryAPI": true` to `appinfo.json`, or the Back
key never reaches the app.
[More about Back](https://github.com/astraplay-dev/astraplay/blob/main/doc/keys.md#back-on-webos)

## Features

<table>
  <tr>
    <td width="50%" align="center" valign="top"><img src="https://raw.githubusercontent.com/astraplay-dev/astraplay/assets/0.1.0/dpad.avif" width="360" alt="Remote keys show the control bar, pause and resume the film, and seek through it."><br><b><a href="#remote-keys">Remote navigation</a></b><br>Keys act at once. Seek presses add up.</td>
    <td width="50%" align="center" valign="top"><img src="https://raw.githubusercontent.com/astraplay-dev/astraplay/assets/0.1.0/pointer.avif" width="360" alt="A pointer moves over the film, clicks play/pause, opens the settings menu and picks 1080p."><br><b><a href="#remote-keys">Pointer</a></b><br>Moving the Magic Remote pointer shows the bar, and its buttons can be clicked.</td>
  </tr>
  <tr>
    <td width="50%" align="center" valign="top"><img src="https://raw.githubusercontent.com/astraplay-dev/astraplay/assets/0.1.0/menu.avif" width="360" alt="A panel on the right lists quality, audio and subtitles. The remote moves through it and the check mark goes to 1080p."><br><b><a href="#add-a-settings-menu">Settings menu</a></b><br>Your own sections, such as quality, audio or speed.</td>
    <td width="50%" align="center" valign="top"><img src="https://raw.githubusercontent.com/astraplay-dev/astraplay/assets/0.1.0/thumbs.avif" width="360" alt="While the viewer seeks, a small picture of the target moves along above the progress bar."><br><b><a href="#show-seek-previews">Seek previews</a></b><br>Pictures from a WebVTT thumbnail track.</td>
  </tr>
  <tr>
    <td width="50%" align="center" valign="top"><img src="https://raw.githubusercontent.com/astraplay-dev/astraplay/assets/0.1.0/skip.avif" width="360" alt="A Skip intro button appears in the bottom right corner. After it is used the film goes on at a later scene."><br><b><a href="#skip-an-intro-and-offer-the-next-episode">Skip intro</a></b><br>A button for the part of the video that you choose.</td>
    <td width="50%" align="center" valign="top"><img src="https://raw.githubusercontent.com/astraplay-dev/astraplay/assets/0.1.0/next.avif" width="360" alt="A Next: Episode 2 button with a cross counts down in the bottom right corner."><br><b><a href="#skip-an-intro-and-offer-the-next-episode">Next up</a></b><br>A countdown to the next episode, which the viewer can cancel.</td>
  </tr>
  <tr>
    <td width="50%" align="center" valign="top"><img src="https://raw.githubusercontent.com/astraplay-dev/astraplay/assets/0.1.0/ad.avif" width="360" alt="An ad bar shows Ad 1 of 2, the time left, Learn more and Skip in 3. The last becomes a Skip ad button, and then ad 2 begins."><br><b><a href="#show-ad-controls">Ad controls</a></b><br>Ad number, time left, "Learn more" and "Skip ad", for any ad player.</td>
    <td width="50%" align="center" valign="top"><img src="https://raw.githubusercontent.com/astraplay-dev/astraplay/assets/0.1.0/stats.avif" width="360" alt="A panel over the film lists startup time, watch time, rebuffers and the latest playback events while the viewer seeks."><br><b><a href="#measure-playback">Playback analytics</a></b><br>Startup time, rebuffers and watch time. The demo draws this panel from <code>PlaybackQoe</code> data; the package has no such panel.</td>
  </tr>
  <tr>
    <td width="50%" align="center" valign="top"><img src="https://raw.githubusercontent.com/astraplay-dev/astraplay/assets/0.1.0/rtl.avif" width="360" alt="With Arabic texts, the skip button and the settings menu are on the left, while the control bar keeps its order."><br><b><a href="https://github.com/astraplay-dev/astraplay/blob/main/doc/labels-and-direction.md#right-to-left-locales">Right-to-left</a></b><br>The menu and the overlays change sides. The bar does not.</td>
    <td width="50%" align="center" valign="top"></td>
  </tr>
</table>

## Remote keys

| Key | Action | Pointer |
|---|---|---|
| <kbd>Left</kbd>, <kbd>Rewind</kbd> | Seek back by `seekStep` | Click the rewind button |
| <kbd>Right</kbd>, <kbd>Fast-forward</kbd> | Seek forward by `seekStep` | Click the forward button |
| <kbd>OK</kbd>, <kbd>Enter</kbd> | Toggle playback, or use the overlay that has focus | Click play/pause or the overlay |
| <kbd>Play/Pause</kbd> | Toggle playback | Click play/pause |
| <kbd>Play</kbd> | Play | Click play/pause |
| <kbd>Pause</kbd>, <kbd>Stop</kbd> | Pause | Click play/pause |
| <kbd>Up</kbd> | Show the bar. With the bar and an overlay shown, move focus between the overlays and play/pause | Move the pointer to show the bar |
| <kbd>Down</kbd> | Show the bar. With the bar shown, open the menu | Click the settings button |
| <kbd>Back</kbd> | Close the menu, else hide the bar, else cancel a countdown, else call `onBack` | Click beside the menu, or the cross on a countdown |

Other keys are left for your app. Held keys, quick presses, focus and seeking are
described in
[Keys, pointer and Back](https://github.com/astraplay-dev/astraplay/blob/main/doc/keys.md).

## Options

`TvPlayerControls` takes:

| Name | Type | Default | Meaning |
|---|---|---|---|
| `handle` | `TvPlaybackHandle` | required | The player to control. `VideoControllerHandle` wraps a `VideoPlayerController` |
| `child` | `Widget` | required | What is under the controls, usually the video |
| `onBack` | `VoidCallback?` | `null` | Called on Back when the bar is hidden. Without it, that Back is left to your app |
| `seekStep` | `Duration` | 10 s | How far one press seeks |
| `hideAfter` | `Duration` | 5 s | How long the bar stays after the last input |
| `menu` | `List<PlayerMenuSection>` | empty | The sections of the settings menu |
| `overlays` | `List<Widget>` | empty | Small widgets in the bottom corner, such as `TvSkipButton` and `TvNextUpCountdown` |
| `thumbnails` | `ThumbnailTrack?` | `null` | Preview pictures to show while seeking |
| `thumbnailImageProvider` | `ImageProvider Function(Uri)?` | `null` | Loads those pictures. Without it, `NetworkImage` does |
| `onSeek` | `ValueChanged<Duration>?` | `null` | Called with the target just before each seek that is sent to the player |
| `labels` | `TvPlayerLabels` | English | The built-in texts, to translate them |

## Recipes

In these, `handle` is your `TvPlaybackHandle` and `video` is your video widget.

### Add a settings menu

You fill the sections and act on the choice; the package does not know what they
mean.

```dart
final speedSection = PlayerMenuSection(
  id: 'speed',
  title: 'Speed',
  selectedId: speed, // a String, such as '1.0'
  options: const [
    PlayerMenuOption(id: '1.0', label: 'Normal'),
    PlayerMenuOption(id: '1.5', label: '1.5x'),
  ],
  onSelect: (option) async {
    await controller.setPlaybackSpeed(double.parse(option.id));
    setState(() => speed = option.id);
  },
);
```

Pass it as `menu: [speedSection]`.
[Settings menu](https://github.com/astraplay-dev/astraplay/blob/main/doc/settings-menu.md)

### Skip an intro and offer the next episode

```dart
final skipIntro = TvSkipButton(
  handle: handle, // the same one as for the controls
  from: const Duration(seconds: 5),
  to: const Duration(seconds: 65),
  label: 'Skip intro',
);
final nextUp = TvNextUpCountdown(
  countdown: const Duration(seconds: 10), // starts when it is added
  title: 'Next: Episode 2',
  onPlayNext: playNextEpisode,
  onCancel: () => setState(() => nextCancelled = true),
);
```

Pass them as
`overlays: [skipIntro, if (nearTheEnd && !nextCancelled) nextUp]`.
[Skip button and next-up](https://github.com/astraplay-dev/astraplay/blob/main/doc/overlays.md)

### Show seek previews

```dart
final thumbnails = await ThumbnailTrack.load(
  Uri.parse('https://example.com/video/thumbs.vtt'),
);
```

Pass it as `thumbnails: thumbnails`. The file format, headers and memory use are
in [Seek previews](https://github.com/astraplay-dev/astraplay/blob/main/doc/seek-previews.md).

### Show ad controls

`TvAdControls` takes the place of `TvPlayerControls` while an ad plays. It does
not load or play ads: `ad` stands for the values of your ad player.

```dart
final player = ad == null
    ? TvPlayerControls(handle: handle, child: video)
    : TvAdControls(
        adNumber: ad.number, // from 1
        adCount: ad.count,
        position: ad.position,
        duration: ad.duration,
        skipIn: ad.skipIn, // null: never, zero: now
        paused: ad.paused,
        onSkip: skipAd,
        onPlay: playAd,
        onPause: pauseAd,
        child: video,
      );
```

Swap the two directly, with nothing between them, so that focus moves along.
[Ads](https://github.com/astraplay-dev/astraplay/blob/main/doc/ads.md)

### Measure playback

`PlaybackQoe` sends nothing over the network. Forward its events to your own
analytics:

```dart
final qoe = PlaybackQoe(VideoControllerQoeSource(controller));
qoe.events.listen((event) {
  if (event is QoeStarted) debugPrint('Started in ${event.startupTime}');
  if (event is QoeEnded) debugPrint('Watched ${event.summary.watchTime}');
});
qoe.start(); // before controller.initialize(), to include loading
```

Pass `onSeek: (_) => qoe.markSeek()` to the controls, and call `qoe.dispose()`
when the player closes.
[Playback analytics](https://github.com/astraplay-dev/astraplay/blob/main/doc/analytics.md)

## More documentation

- [A complete app, and other players](https://github.com/astraplay-dev/astraplay/blob/main/doc/getting-started.md)
- [Keys, pointer and Back](https://github.com/astraplay-dev/astraplay/blob/main/doc/keys.md)
- [Labels, font and right-to-left locales](https://github.com/astraplay-dev/astraplay/blob/main/doc/labels-and-direction.md)
- [Known limits](https://github.com/astraplay-dev/astraplay/blob/main/doc/limits.md)
- [Example app](https://github.com/astraplay-dev/astraplay/tree/main/example)

## Related packages

| Package | What it is |
|---|---|
| [`astraplay`](https://pub.dev/packages/astraplay) | TV player controls (this package) |
| [`astraplay_webos`](https://github.com/astraplay-dev/astraplay_webos) | `video_player` backend for LG webOS TVs |
| [`astraplay_vast`](https://pub.dev/packages/astraplay_vast) | VAST and VMAP ads in pure Dart |

## Contributing

Bug reports and pull requests are welcome in the
[issue tracker](https://github.com/astraplay-dev/astraplay/issues).
[CONTRIBUTING.md](https://github.com/astraplay-dev/astraplay/blob/main/CONTRIBUTING.md)
lists the checks to run first.

## License

BSD 3-Clause. See
[LICENSE](https://github.com/astraplay-dev/astraplay/blob/main/LICENSE).
