import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../controls/player_focus.dart';
import '../controls/player_labels.dart';
import '../controls/run_logged.dart';
import '../look/player_icon.dart';
import '../look/player_text.dart';

const Color _white = Color(0xFFFFFFFF);

/// One choice in a [PlayerMenuSection], such as "1080p" or "English".
class PlayerMenuOption {
  /// An option named [label] on the screen.
  const PlayerMenuOption({required this.id, required this.label});

  /// Identifies the option. Unique within its section.
  final String id;

  /// The text shown.
  final String label;
}

/// A titled list of choices in a [TvPlayerMenu], such as quality, audio,
/// subtitles or speed.
class PlayerMenuSection {
  /// A section of [options] under [title].
  const PlayerMenuSection({
    required this.id,
    required this.title,
    required this.options,
    this.selectedId,
    required this.onSelect,
  });

  /// Identifies the section. Unique within the menu.
  final String id;

  /// The heading shown.
  final String title;

  /// The choices. A section without any is not shown.
  final List<PlayerMenuOption> options;

  /// The [PlayerMenuOption.id] of the choice in use, shown with a check mark.
  final String? selectedId;

  /// Called when the viewer picks an option. The menu stays open; rebuild it
  /// with a new [selectedId] to move the check mark. An error is logged and
  /// goes no further.
  final FutureOr<void> Function(PlayerMenuOption option) onSelect;
}

/// Whether an open menu keeps [key] from the player.
bool isMenuKey(LogicalKeyboardKey key) =>
    isOkKey(key) ||
    isBackKey(key) ||
    key == LogicalKeyboardKey.arrowUp ||
    key == LogicalKeyboardKey.arrowDown ||
    key == LogicalKeyboardKey.arrowLeft ||
    key == LogicalKeyboardKey.arrowRight ||
    key == LogicalKeyboardKey.mediaFastForward ||
    key == LogicalKeyboardKey.mediaRewind ||
    key == LogicalKeyboardKey.mediaStop ||
    // Would move focus out of the menu.
    key == LogicalKeyboardKey.tab;

/// A settings menu for a TV remote. It fills its parent and draws a panel on
/// the end side: the right, or the left in right-to-left locales.
///
/// `TvPlayerControls` opens one for you when you pass it a `menu`. Use this
/// widget to show one yourself, over your own controls.
///
/// - Up and Down move through the options, across sections.
/// - The arrow that points to the end side (Right, or Left in right-to-left
///   locales) jumps to the next section, the other one to the previous.
/// - OK or Enter picks the option. Holding it picks once.
/// - Back, or a click beside the panel, calls [onClose].
/// - The pointer moves the focus to the option under it, and a click picks it.
/// - Seek keys, Stop and Tab do nothing. Other keys, such as Play and Pause,
///   are left to the widgets around the menu.
///
/// Focus starts on the selected option of the first section, or on its first
/// option. [sections] may change while the menu is open: focus stays on its
/// option while that exists, and otherwise goes to the one that took its
/// place. The menu as a whole holds the keyboard focus, so it cannot lose it
/// with an option.
class TvPlayerMenu extends StatefulWidget {
  /// Shows [sections].
  const TvPlayerMenu({
    super.key,
    required this.sections,
    required this.onClose,
  });

  /// The lists to show, from top to bottom.
  final List<PlayerMenuSection> sections;

  /// Called when the viewer wants to leave the menu. Remove it then.
  final VoidCallback onClose;

  @override
  State<TvPlayerMenu> createState() => _TvPlayerMenuState();
}

typedef _Item = ({PlayerMenuSection section, PlayerMenuOption option});

class _TvPlayerMenuState extends State<TvPlayerMenu> {
  /// Marks the focused row, to scroll to it.
  final GlobalKey _focusedRow = GlobalKey();
  final ScrollController _scroll = ScrollController();

  /// Every option, from top to bottom.
  late List<_Item> _items = _flatten();

  /// The focused one.
  late int _index = _items.isEmpty ? 0 : _entry(_items.first.section);

  /// The arrow pressed last. Its repeats count only if the menu saw the press,
  /// so holding the key that opened the menu does not run through it.
  LogicalKeyboardKey? _held;

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(TvPlayerMenu old) {
    super.didUpdateWidget(old);
    final _Item? focused = _index < _items.length ? _items[_index] : null;
    final int oldIndex = _index;
    final int oldLength = _items.length;
    _items = _flatten();
    if (focused == null) {
      _index = _items.isEmpty ? 0 : _entry(_items.first.section);
    } else {
      bool same(_Item item) =>
          item.section.id == focused.section.id &&
          item.option.id == focused.option.id;
      // Looks at the old place first, in case ids are not unique.
      if (_index >= _items.length || !same(_items[_index])) {
        final int found = _items.indexWhere(same);
        _index = found >= 0
            ? found
            : math.max(0, math.min(_index, _items.length - 1));
      }
    }
    if (_index != oldIndex || _items.length != oldLength) _reveal();
  }

  List<_Item> _flatten() => <_Item>[
    for (final PlayerMenuSection section in widget.sections)
      for (final PlayerMenuOption option in section.options)
        (section: section, option: option),
  ];

  /// Where focus enters [section]: its selected option, or its first.
  int _entry(PlayerMenuSection section) {
    final int first = _items.indexWhere((_Item i) => i.section == section);
    final int selected = _items.indexWhere(
      (_Item i) => i.section == section && i.option.id == section.selectedId,
    );
    return selected >= 0 ? selected : first;
  }

  /// Scrolls to the focused option once it is laid out. Only this list scrolls,
  /// not one around the player.
  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final RenderObject? row = _focusedRow.currentContext?.findRenderObject();
      if (row == null) return;
      unawaited(_scroll.position.ensureVisible(row, alignment: 0.5));
    });
  }

  void _focus(int index) {
    if (index < 0 || index >= _items.length || index == _index) return;
    setState(() => _index = index);
  }

  /// Focuses the section [step] further on, if there is one.
  void _jump(int step) {
    if (_items.isEmpty) return;
    final List<PlayerMenuSection> shown = <PlayerMenuSection>[
      for (final PlayerMenuSection s in widget.sections)
        if (s.options.isNotEmpty) s,
    ];
    final int to = shown.indexOf(_items[_index].section) + step;
    if (to >= 0 && to < shown.length) _focus(_entry(shown[to]));
  }

  void _select(int index) {
    if (index >= _items.length) return;
    final _Item item = _items[index];
    runLogged(
      'menu option ${item.section.id}/${item.option.id}',
      () => item.section.onSelect(item.option),
    );
  }

  KeyEventResult _onKey(KeyEvent event) {
    final LogicalKeyboardKey key = event.logicalKey;
    if (!isMenuKey(key)) return KeyEventResult.ignored;
    if (event is KeyDownEvent) {
      _held = key;
      if (isBackKey(key)) {
        widget.onClose();
        return KeyEventResult.handled;
      }
      if (isOkKey(key)) _select(_index);
    } else if (key != _held) {
      return KeyEventResult.handled;
    }
    final bool ltr = Directionality.of(context) == TextDirection.ltr;
    if (key == LogicalKeyboardKey.arrowDown) {
      _focus(_index + 1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _focus(_index - 1);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _jump(ltr ? 1 : -1);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _jump(ltr ? -1 : 1);
    } else {
      return KeyEventResult.handled;
    }
    _reveal();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => TakesPlayerFocus(
    debugLabel: 'TvPlayerMenu',
    modal: true,
    onKey: _onKey,
    builder: (BuildContext context, bool focused) => LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ModalBarrier(
            color: const Color(0x66000000),
            onDismiss: widget.onClose,
            semanticsLabel: TvPlayerLabels.of(context).closeSettings,
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: ColoredBox(
              // Opaque, or a white overlay behind it would show.
              color: const Color(0xFF181818),
              child: SizedBox(
                width: math.min(
                  box.maxWidth,
                  (box.maxWidth * 0.36).clamp(260.0, 640.0),
                ),
                height: double.infinity,
                child: _list(context, focused, box.maxHeight * 0.04),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _list(BuildContext context, bool focused, double padding) {
    final TextStyle style = tvTextStyle(context, color: _white);
    return SingleChildScrollView(
      controller: _scroll,
      padding: EdgeInsets.all(padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (int i = 0; i < _items.length; i++) ...<Widget>[
            if (i == 0 || _items[i].section != _items[i - 1].section)
              Padding(
                padding: EdgeInsets.fromLTRB(8, i == 0 ? 0 : 20, 8, 8),
                child: Semantics(
                  header: true,
                  child: Text(
                    _items[i].section.title,
                    style: style.copyWith(
                      color: const Color(0xB3FFFFFF),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            _row(i, style, focused && i == _index),
          ],
        ],
      ),
    );
  }

  Widget _row(int index, TextStyle style, bool focused) {
    final _Item item = _items[index];
    final bool selected = item.option.id == item.section.selectedId;
    final Color ink = focused ? const Color(0xFF000000) : _white;
    final double icon = style.fontSize! * 1.25;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      focused: focused,
      child: MouseRegion(
        // Not onEnter: that also fires when the list scrolls under a pointer
        // that is not moving, and would take focus from the keys.
        onHover: (_) => _focus(index),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _focus(index);
            _select(index);
          },
          child: Container(
            key: index == _index ? _focusedRow : null,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            decoration: BoxDecoration(
              color: focused ? _white : null,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: <Widget>[
                // The arrow marks the focus by shape. It mirrors by itself in
                // right-to-left locales.
                SizedBox(
                  width: icon,
                  child: focused
                      ? PlayerIcon(
                          PlayerIconShape.chevron,
                          color: ink,
                          size: icon,
                        )
                      : null,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    item.option.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: style.copyWith(color: ink),
                  ),
                ),
                if (selected)
                  PlayerIcon(PlayerIconShape.check, color: ink, size: icon),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
