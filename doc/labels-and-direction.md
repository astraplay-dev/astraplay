# Labels, font and right-to-left locales

## Labels

The buttons have texts for tooltips and screen readers, and the ad controls show
some. They are in English unless you pass your own:

```dart
TvPlayerControls(
  handle: handle,
  labels: const TvPlayerLabels(
    play: 'Lecture',
    pause: 'Pause',
    settings: 'Réglages',
    cancel: 'Annuler',
    progress: 'Avancement',
  ),
  child: video,
);
```

`TvAdControls` has its own `labels`. Some of its texts have places to fill in:
`adOf: 'Pub {number} sur {count}'`, `adTimeLeft: '{time} restantes'` and
`skipAdIn: 'Passer dans {seconds}'`.

The labels of the controls also reach the menu and the overlays.
`TvPlayerLabels.of(context)` gives them to your own widgets inside the controls.

Every text is a `String`:

| Name | Default | Where |
|---|---|---|
| `rewind` | `Rewind` | The rewind button |
| `forward` | `Forward` | The forward button |
| `play` | `Play` | The play button, while paused |
| `pause` | `Pause` | The pause button, while playing |
| `settings` | `Settings` | The button that opens the menu |
| `closeSettings` | `Close settings` | The area beside the menu, which closes it |
| `playNow` | `Play now` | The next-up countdown |
| `cancel` | `Cancel` | The cross on the countdown |
| `progress` | `Progress` | The progress bar |
| `ad` | `Ad` | An ad on its own |
| `adOf` | `Ad {number} of {count}` | One ad of several |
| `adTimeLeft` | `Time left {time}` | The time left of an ad, for screen readers |
| `skipAdIn` | `Skip in {seconds}` | The time until an ad can be skipped |
| `skipAd` | `Skip ad` | The button that skips an ad |
| `learnMore` | `Learn more` | The button to know more about what an ad shows |
| `loading` | `Loading` | The spinner while an ad loads, for screen readers |

## Font

The texts have the font of the text around the player. Inside a `Scaffold` that is
the font of your theme. Without one, put your font around the controls:

```dart
DefaultTextStyle(
  style: const TextStyle(fontFamily: 'MyFont'),
  child: TvPlayerControls(handle: handle, child: video),
);
```

## Right-to-left locales

The bar (buttons, time labels and progress) always lays out left to right, as
is usual for media controls, so Rewind and the Left key agree. Keys do not
change. The menu and the overlays follow the app's direction: they are on the
right, or on the left in right-to-left locales. Your own widgets, including
`child`, keep the app's direction.
