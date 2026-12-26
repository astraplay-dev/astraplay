# Ads

`TvAdControls` takes the place of `TvPlayerControls` while an ad plays. It does
not play or load ads: pass it values from any ad player, and rebuild it when
they change.

```dart
ad == null
    ? TvPlayerControls(handle: handle, child: video)
    : TvAdControls(
        adNumber: ad.number, // from 1
        adCount: ad.count,
        position: ad.position,
        duration: ad.duration, // null if unknown
        skipIn: ad.skipIn, // null: never, zero: now
        paused: ad.paused,
        loading: ad.loading,
        onSkip: skipAd,
        onPlay: playAd,
        onPause: pauseAd,
        onLearnMore: showAdPage, // optional
        onBack: leave, // optional
        child: video,
      );
```

It shows "Ad 1 of 2", or only "Ad" for one ad, the time left, a progress bar and
"Skip in 5", which becomes a "Skip ad" button with focus. It does not hide.

| Key | Action |
|---|---|
| OK, Enter | Use the control with focus: "Skip ad" once it is allowed, and play/pause before |
| Left, Right | Move between play/pause, "Learn more" and "Skip ad" (swapped in right-to-left locales) |
| Play, Pause, Play/Pause, Stop | Pause the ad or play it, whatever has focus |
| Rewind, Fast-forward, Up, Down | Nothing. No key seeks in an ad |
| Back | Call `onBack`. Without it, Back is left to your app |

- As with the overlays, OK does nothing for a second after "Skip ad" got focus,
  so a press meant for something else does not skip. Moving to another control
  ends that second. A held OK counts once.
- For a second after a skip, OK does nothing, and neither does another click on
  "Skip ad", so a double press or click does not skip two ads.
- Update `paused` at once: OK, Play/Pause and a click choose by it. Play always
  calls `onPlay`, and Pause and Stop always call `onPause`.
- Change `adNumber` with each ad, so that "Skip ad" is new again.
- If the same ad is still shown after that second, `onSkip` can be called again.
  A repeated call for one ad must be harmless.
- The pointer focuses a control by hovering, and a click uses it at once.
- Do not give each ad a widget `key` of its own: a double click would then skip
  two ads.
- Swap the two widgets as above and focus moves along both ways, also in an
  `AnimatedSwitcher`. A dialog on top keeps it until it closes. Nothing may stand
  between the two, not even a spinner for one frame: use `loading` for that.
- During a transition the old controls are still there. So ignore `onPlayNext`
  once an ad has begun, or remove the countdown first.
- In a slide the keys go to the old controls until they leave, and the first
  second of the ad, as below, starts only then.
- In the first second of the ad, OK, Left, Right and Back do nothing, as they may
  be meant for the video, its menu or its countdown. Back is then not passed on
  to your app either. In the first second after the video comes back, OK does
  nothing. Play/Pause and clicks always work at once.
- `child` starts anew when the two are swapped, unless it has a `GlobalKey`.

[`astraplay_vast`](https://pub.dev/packages/astraplay_vast) reads VAST and VMAP
ads and schedules the ad breaks. It has no views, so the two can be used
together.

## Options

| Name | Type | Default | Meaning |
|---|---|---|---|
| `child` | `Widget` | required | What is under the controls, usually the ad's video |
| `adNumber` | `int` | `1` | Which ad of the break this is, from 1 |
| `adCount` | `int` | `1` | How many ads the break has |
| `position` | `Duration` | required | How far this ad is |
| `duration` | `Duration?` | `null` | How long this ad is. Null or zero if unknown: no time left and no progress |
| `skipIn` | `Duration?` | `null` | The time until the ad may be skipped. Zero or less: now. Null: never |
| `paused` | `bool` | `false` | Whether the ad is paused |
| `loading` | `bool` | `false` | Whether the ad waits for data. Shows a spinner |
| `onSkip` | `VoidCallback` | required | Called when the viewer skips the ad |
| `onPlay` | `VoidCallback` | required | Called to play the ad again. Must be harmless while it plays |
| `onPause` | `VoidCallback` | required | Called to pause the ad. Must be harmless while it is paused |
| `onLearnMore` | `VoidCallback?` | `null` | Called by "Learn more". Without it there is no such button |
| `onBack` | `VoidCallback?` | `null` | Called on Back. Without it, Back is left to your app |
| `labels` | `TvPlayerLabels` | English | The [texts](labels-and-direction.md) |
