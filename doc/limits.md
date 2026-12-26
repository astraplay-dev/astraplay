# Known limits

- In the Flutter web runtime of the webOS simulator, the remote's Play, Stop,
  Forward and Backward keys arrive as `unidentified`, so they do nothing
  there.
- If the release of a key is lost, for example because the app lost focus, and
  the key is pressed again within 1 s, that press may be taken for a held key.
  So may the first press on a new screen, at any time, if the release was lost
  before the screen came. The next one counts.
- With the bar hidden, a held Back calls `onBack` once. If that leaves the
  screen, the rest of the hold can reach the screen below as more presses.
- A system that sends a held key as presses with real releases in between cannot
  be told from quick presses.
- `TvPlayerMenu` and `TvNextUpCountdown` used outside `TvPlayerControls` have
  English labels.
- A dialog holds the countdown only if it is on the same navigator as the
  controls. With nested navigators, `showDialog` uses the root one unless you
  pass `useRootNavigator: false`.
- A player that stops more than 1 s short of the duration it reports looks
  paused, so the countdown holds.
- A Left or Right pressed or held right after an ad seeks the video that came
  back.
- Focus does not move along in a transition where the two widgets never lie over
  each other: a push, or a slide during which the device stalls. One arrow press
  then brings the remote back to the controls. If another widget of the screen
  had focus earlier, focus goes to that widget, and it takes an arrow towards
  the controls. A direct swap or a fade does not have this.
- Seek presses still waiting for a running `seekTo` are lost when an ad takes the
  place of the controls.
- With ads on a page of their own, popping it does not make new controls, so
  there is no second in which OK does nothing.
- Controls that appear under a dialog on the root navigator, while they are on a
  nested one, can take its focus.
