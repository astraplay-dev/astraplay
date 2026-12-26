# Skip button and next-up

Put these in `overlays`. They sit in the bottom corner, above the bar:

```dart
TvPlayerControls(
  handle: handle,
  overlays: <Widget>[
    TvSkipButton(
      handle: handle,
      from: const Duration(seconds: 5),
      to: const Duration(seconds: 65),
      label: 'Skip intro',
    ),
    if (nearTheEnd && !nextCancelled)
      TvNextUpCountdown(
        key: ValueKey<String>(nextEpisode.id),
        countdown: const Duration(seconds: 10),
        title: nextEpisode.title,
        onPlayNext: playNextEpisode,
        onCancel: () => setState(() => nextCancelled = true),
      ),
  ],
  child: video,
);
```

- `TvSkipButton` is visible while the position is in `[from, to)`, but not
  while the player reports a duration of zero: before the video has loaded, or
  in some live streams. OK or a
  click seeks to `to`, or calls `onSkip` if you pass it. Give it the same
  `handle` object as the controls. While the seek runs the button is hidden and
  OK does nothing, so a second press does not pause the video. If the position
  is still in the range after that, or after 10 s, the button is back.
- `TvNextUpCountdown` starts to count when you add it. At zero, on OK or on a
  click it calls `onPlayNext`; on Back or a click on the cross it calls
  `onCancel`. One call in total, then it hides itself.
- The countdown holds while the menu is open, while the viewer has paused, and
  while another route or a dialog is on top. Then it goes on where it stopped.
  A video that has ended does not hold it. It also holds while the app is in
  the background (lifecycle state `hidden` or `paused`). Outside the controls,
  pass it a `handle` to hold on pause.
- Back hides the bar first. With the bar hidden it cancels the countdown, also
  when another overlay has focus.
- A visible overlay has focus, shown by a white ring, and uses OK. All other
  keys keep working in the controls. When it goes away, focus returns to the
  controls.
- With several overlays the newest has focus.
- To pause with OK while an overlay is shown, press Up to show the bar and Up
  again until the play/pause button has the ring. When the bar hides, OK is for
  the newest overlay again. The Play/Pause key always works.
- An overlay ignores OK for its first second, and for a second after the one
  before it went away, so a press meant for something else does not use it. A
  held OK never counts. Coming back from the menu or by Up does not start that
  second again. Clicks work at once.
- They also work inside `child`, but the bar can cover them there.
- They start anew after an ad, as the controls do. So keep in your app what the
  viewer did, as `nextCancelled` above. Otherwise a cancelled countdown comes
  back and plays the next video. A `TvSkipButton` with `onSkip` that was used
  also comes back if the position is still in its range.

## Options

`TvSkipButton`:

| Name | Type | Default | Meaning |
|---|---|---|---|
| `handle` | `TvPlaybackHandle` | required | The player to watch and to seek. The same object as for the controls |
| `from` | `Duration` | required | Where the part starts |
| `to` | `Duration` | required | Where the part ends, and where a skip goes |
| `label` | `String` | required | The text on the button |
| `onSkip` | `VoidCallback?` | `null` | Called instead of seeking to `to` |

`TvNextUpCountdown`:

| Name | Type | Default | Meaning |
|---|---|---|---|
| `countdown` | `Duration` | required | How long to wait. A change is used only for a new widget, so give each video its own `key` |
| `title` | `String` | required | The text shown, such as the name of the next episode |
| `onPlayNext` | `VoidCallback` | required | Called at zero, or when the viewer plays the next video now |
| `onCancel` | `VoidCallback` | required | Called when the viewer cancels |
| `handle` | `TvPlaybackHandle?` | `null` | The player whose pause holds the countdown. Needed only outside the controls |
