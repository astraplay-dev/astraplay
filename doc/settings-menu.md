# Settings menu

Pass `menu` a list of sections, such as quality, audio, subtitles or speed. The
package does not know what they mean: you fill them and act on the choice.

```dart
TvPlayerControls(
  handle: handle,
  menu: <PlayerMenuSection>[
    PlayerMenuSection(
      id: 'speed',
      title: 'Speed',
      selectedId: speed, // a String, such as '1.0'
      options: const <PlayerMenuOption>[
        PlayerMenuOption(id: '1.0', label: 'Normal'),
        PlayerMenuOption(id: '1.5', label: '1.5x'),
      ],
      onSelect: (PlayerMenuOption option) async {
        await controller.setPlaybackSpeed(double.parse(option.id));
        setState(() => speed = option.id);
      },
    ),
  ],
  child: video,
);
```

Down opens it while the bar is shown, and so does the settings button on the
bar for the pointer. While it is open:

| Key | Action |
|---|---|
| Up, Down | Move through the options, across sections |
| Right, Left | Next and previous section (swapped in right-to-left locales) |
| OK, Enter | Pick the option. The check mark follows your `selectedId` |
| Back | Close the menu, and nothing else |
| Play, Pause, Play/Pause | Control the player |
| Seek keys, Stop | Nothing |

- A click picks an option, and a click beside the panel closes the menu.
- Holding the Down that opened the menu does not move through it. Holding Down or
  Up later does.
- The menu stays open after a choice, and the bar stays while it is open.
- Sections and options may change while it is open. Focus stays on its option
  if that still exists. Sections without options are left out, and without any
  option there is no menu.
- An error from `onSelect` is logged, not thrown.
- `TvPlayerMenu` is the menu alone, if you build your own controls.

## Options

`PlayerMenuSection`:

| Name | Type | Default | Meaning |
|---|---|---|---|
| `id` | `String` | required | Identifies the section. Unique within the menu |
| `title` | `String` | required | The heading |
| `options` | `List<PlayerMenuOption>` | required | The choices. A section without any is not shown |
| `selectedId` | `String?` | `null` | The `id` of the option with the check mark |
| `onSelect` | `FutureOr<void> Function(PlayerMenuOption)` | required | Called when the viewer picks an option |

`PlayerMenuOption`:

| Name | Type | Default | Meaning |
|---|---|---|---|
| `id` | `String` | required | Identifies the option. Unique within its section |
| `label` | `String` | required | The text shown |

`TvPlayerMenu`, the menu alone:

| Name | Type | Default | Meaning |
|---|---|---|---|
| `sections` | `List<PlayerMenuSection>` | required | The lists to show, from top to bottom |
| `onClose` | `VoidCallback` | required | Called when the viewer leaves the menu. Remove it then |
