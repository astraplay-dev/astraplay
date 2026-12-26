# Keys, pointer and Back

| Key | Action |
|---|---|
| Left, Rewind | Seek back by `seekStep` (10 s by default) |
| Right, Fast-forward | Seek forward by `seekStep` |
| OK, Enter | Toggle playback, or use the [overlay](overlays.md) that has focus |
| Play/Pause | Toggle playback |
| Play | Play |
| Pause, Stop | Pause |
| Up | Show the bar. With the bar shown and an overlay on the screen, move on: from the newest overlay through the older ones to play/pause, and round again |
| Down | Show the bar. With the bar shown and a [`menu`](settings-menu.md), open it: two presses from a hidden bar |
| Back | Hide the bar if it is shown, otherwise call `onBack` |

The [menu](settings-menu.md) and the [ad controls](ads.md) have keys of their
own.

## Focus

The bar's buttons are for the pointer only and never take focus: on the remote
the keys act directly. The menu and the overlays do take focus, and show it.
The play/pause button has a white ring while OK goes to it.

## Held keys

Holding a seek key repeats the seek. Holding OK toggles once, and holding Down
counts as one press. Holding Back while the bar is shown only hides it; with the
bar hidden it calls `onBack` once. An OK still held from the screen before does
nothing. Other keys are left for your app.

In LG's webOS TV 26 Simulator the browser sends a held key as more presses,
without a repeat flag. Flutter for the web then sends a synthesized release
before each of them. The controls take such a press for a repeat if it comes at
most 1 s after the last press of that key, or if that key was pressed before the
controls came. Every other press counts, however quick.

## Pointer

Moving the Magic Remote pointer shows the bar and enables hover on its
buttons. Pressing a key switches back to key mode. The bar hides `hideAfter`
(5 s by default) after the last input.

## Seeking

Seek presses add up, even while the player still reports the old position, and
the bar shows where the seek is headed. Only one `seekTo` runs at a time.
Presses made meanwhile, such as from a held key, are sent as one seek when it
ends; after 10 s it is treated as ended. After the last seek the bar goes back
to the player's position once that is within 1 s of the target, or after 2 s,
or at once if the seek failed.

`onSeek` is called with the target just before each `seekTo` that is sent.

## Back on webOS

On webOS, add this to `appinfo.json`, or the Back key never reaches the app:

```json
"disableBackHistoryAPI": true
```

Back then arrives as `LogicalKeyboardKey.escape` on the native embedder, or as
`LogicalKeyboardKey.goBack` in the web runtime. The controls handle both:

- With the menu open, Back closes it.
- With the bar shown, Back hides it.
- With the bar hidden and a countdown shown, Back cancels the countdown.
- With the bar hidden, Back calls `onBack`.
- With the bar hidden and no `onBack`, the controls leave Back unhandled, so a
  `PopScope` or the `Navigator` can act on it.

Your other screens must handle Back themselves.
