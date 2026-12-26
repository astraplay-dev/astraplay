import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'held_keys.dart';
import 'playback_handle.dart';
import 'player_labels.dart';

// How the menu and the overlays share focus with TvPlayerControls. The rules
// are in the TvPlayerControls docs. Nothing here is part of the public API.

/// Whether [key] is OK on the remote.
bool isOkKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.select || key == LogicalKeyboardKey.enter;

/// Whether [key] is Back on the remote.
bool isBackKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack;

/// Whether [event] is Pause or Stop on the remote. Some send Pause without its
/// logical key.
bool isPauseKey(KeyEvent event) =>
    event.logicalKey == LogicalKeyboardKey.mediaPause ||
    event.logicalKey == LogicalKeyboardKey.pause ||
    event.physicalKey == PhysicalKeyboardKey.pause ||
    event.logicalKey == LogicalKeyboardKey.mediaStop;

/// The focus node of the controls, a menu or an overlay.
class PlayerFocusNode extends FocusNode {
  /// Names the node [debugLabel].
  PlayerFocusNode({super.debugLabel, required this.modal, this.forAd = false});

  /// Whether it stays in front of every node that is not modal, as a menu.
  final bool modal;

  /// Whether these are the controls of an ad.
  final bool forAd;

  /// Whether its widget has just left the tree. The state of the
  /// controls sets this in `deactivate`, and clears it in `activate`.
  final ValueNotifier<bool> leaving = ValueNotifier<bool>(false);

  Timer? _wait;

  /// Whether it is too new to use OK: the press may be meant for what had
  /// focus before.
  bool get isNew => _wait?.isActive ?? false;

  /// Makes it new for the next second, unless it is [modal].
  void startWait() {
    if (modal) return;
    _wait?.cancel();
    _wait = Timer(const Duration(seconds: 1), () {});
  }

  /// Has it use OK again, as the viewer has moved to what it is for.
  void endWait() => _wait?.cancel();

  @override
  void dispose() {
    _wait?.cancel();
    leaving.dispose();
    super.dispose();
  }
}

/// Gives [node] the focus of controls that it takes the place of, such as
/// `TvAdControls` for `TvPlayerControls`. Call it in `initState`. Calls [then]
/// with the node of the old controls once that is done.
///
/// `autofocus` alone is not enough: the framework would give focus back to
/// whatever had it before the old controls. Under a dialog, [node] gets focus
/// when the dialog closes.
///
/// The old controls may leave in this frame, or later, as in an
/// `AnimatedSwitcher`. Later counts only if the new controls have lain over them
/// at some time, as two players may also be side by side. If an ad comes or goes
/// and the new controls lie over the old ones at once, they do not wait.
void takeOverFocus(
  BuildContext context,
  PlayerFocusNode node, {
  void Function(PlayerFocusNode old)? then,
}) {
  final FocusManager manager = FocusManager.instance;
  final FocusScopeNode scope = FocusScope.of(context, createDependency: false);

  /// What has focus on this screen, or gets it when a dialog closes.
  FocusNode? focused() {
    FocusNode? at = scope.focusedChild;
    while (at is FocusScopeNode) {
      at = at.focusedChild;
    }
    return at;
  }

  final PlayerFocusNode? old = _controlsOf(focused());
  if (old == null) return;
  final bool adSwap = old.forAd != node.forAd;
  bool done = false;
  bool sameFrame = true;
  bool lainOver = false;

  bool isOver() {
    final RenderObject? a = old.context?.findRenderObject();
    final RenderObject? b = node.context?.findRenderObject();
    // Under a page that hides them they may have no size.
    if (a is! RenderBox || b is! RenderBox || !a.hasSize || !b.hasSize) {
      return false;
    }
    // Rounding may let neighbours touch.
    return old.rect.deflate(1).overlaps(node.rect);
  }

  /// Moves focus after the frame, while [old] still has it or has just left.
  void take({required bool Function() unless}) {
    final FocusNode? at = focused();
    if (done || _controlsOf(at) != old) return;
    // Without an ad, a widget of the app in a kept child keeps its focus.
    if (!adSwap && at is! PlayerFocusNode) return;
    final bool covered = _controlsOf(manager.primaryFocus) != old;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (done || !context.mounted || unless()) return;
      done = true;
      final FocusNode? dialog = covered ? manager.primaryFocus : null;
      node.requestFocus();
      // Focus did not move yet, so the dialog never loses it.
      dialog?.requestFocus();
      then?.call(old);
    });
  }

  void leave() {
    if (old.leaving.value && (sameFrame || lainOver)) {
      take(unless: () => !old.leaving.value);
    }
  }

  /// Runs after each frame that there is, until they lie over the old ones.
  void watch(Duration _) {
    sameFrame = false;
    if (done || !context.mounted || old.leaving.value) return;
    lainOver = isOver();
    if (!lainOver) WidgetsBinding.instance.addPostFrameCallback(watch);
  }

  leave();
  old.leaving.addListener(leave);
  if (adSwap) {
    take(unless: () => !old.leaving.value && !isOver());
  }
  WidgetsBinding.instance.addPostFrameCallback(watch);
}

/// The controls that [node] belongs to: the outermost, not a menu or an overlay
/// in them.
PlayerFocusNode? _controlsOf(FocusNode? node) => node == null
    ? null
    : <FocusNode>[
        node,
        ...node.ancestors,
      ].whereType<PlayerFocusNode>().lastOrNull;

/// Whether controls around [context] may take focus as they appear: not under a
/// dialog or another route. They then get it when that closes.
bool mayAutofocus(BuildContext context) =>
    ModalRoute.isCurrentOf(context) ?? true;

/// The controls, as seen by the widgets that take focus from them.
abstract interface class PlayerFocusOwner {
  /// [node] is on the screen, or the pointer is over it: it goes in front.
  void show(PlayerFocusNode node);

  /// [node] left the screen.
  void gone(PlayerFocusNode node);

  /// [node] got focus. If it is not the one in front, focus moves on: the
  /// framework gives focus back to what had it last, which may be older.
  void focused(PlayerFocusNode node);

  /// Has Back call [cancel] while the bar and the menu are hidden, whatever
  /// has focus.
  void addBack(VoidCallback cancel);

  /// Undoes [addBack].
  void removeBack(VoidCallback cancel);

  /// [key] was pressed and used by a widget in front, so the controls must
  /// not act on its repeats if that widget goes away.
  void took(LogicalKeyboardKey key);

  /// Knows which presses are only a held key.
  HeldKeys get heldKeys;

  /// Seeks as the keys do, if [handle] is the player being controlled.
  /// Otherwise returns false and does nothing. Calls [onEnd] once, when the
  /// seek is over: done, failed, replaced or given up on. Until then the
  /// controls ignore OK.
  bool seekTo(TvPlaybackHandle handle, Duration to, VoidCallback onEnd);
}

/// Tells the widgets inside the controls about them.
class PlayerFocusScope extends InheritedWidget {
  /// Provides [owner] to [child].
  const PlayerFocusScope({
    super.key,
    required this.owner,
    required this.handle,
    required this.menuOpen,
    required this.labels,
    required super.child,
  });

  /// The controls around [child].
  final PlayerFocusOwner owner;

  /// The player being controlled.
  final TvPlaybackHandle handle;

  /// Whether the controls show their menu.
  final bool menuOpen;

  /// The built-in texts.
  final TvPlayerLabels labels;

  /// The scope around [context], or null outside the controls.
  static PlayerFocusScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PlayerFocusScope>();

  @override
  bool updateShouldNotify(PlayerFocusScope old) =>
      owner != old.owner ||
      handle != old.handle ||
      menuOpen != old.menuOpen ||
      labels != old.labels;
}

/// Holds focus for as long as it is in the tree.
///
/// Inside the controls they decide when it gets focus. Elsewhere it takes
/// focus when it appears. Either way the framework gives focus back to what
/// had it before when this widget leaves the tree.
///
/// Unless it is [modal], OK does nothing in its first second, nor in the first
/// second after another overlay left it the focus.
class TakesPlayerFocus extends StatefulWidget {
  /// Shows [builder], and sends keys to [onKey].
  const TakesPlayerFocus({
    super.key,
    required this.debugLabel,
    required this.onKey,
    required this.builder,
    this.modal = false,
  });

  /// Names the focus node.
  final String debugLabel;

  /// Gets every key press and repeat. Keys it ignores go on to the controls.
  final KeyEventResult Function(KeyEvent event) onKey;

  /// Builds the content; `focused` says whether keys go to it.
  final Widget Function(BuildContext context, bool focused) builder;

  /// Whether nothing else may have focus meanwhile, as for a menu.
  final bool modal;

  @override
  State<TakesPlayerFocus> createState() => _TakesPlayerFocusState();
}

class _TakesPlayerFocusState extends State<TakesPlayerFocus> {
  late final PlayerFocusNode _node = PlayerFocusNode(
    debugLabel: widget.debugLabel,
    modal: widget.modal,
  );
  PlayerFocusOwner? _owner;
  bool _shown = false;

  /// Used outside the controls.
  HeldKeys? _heldKeys;

  @override
  void initState() {
    super.initState();
    _node.addListener(() {
      if (_node.hasPrimaryFocus) _owner?.focused(_node);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final PlayerFocusOwner? owner = PlayerFocusScope.maybeOf(context)?.owner;
    if (_shown && owner == _owner) return;
    _owner?.gone(_node);
    _owner = owner;
    if (owner == null) _heldKeys ??= HeldKeys();
    _shown = true;
    _node.startWait();
    _take();
  }

  @override
  void dispose() {
    _owner?.gone(_node);
    _heldKeys?.dispose();
    _node.dispose();
    super.dispose();
  }

  void _take() {
    final PlayerFocusOwner? owner = _owner;
    if (owner == null) {
      _node.requestFocus();
    } else {
      owner.show(_node);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    event = (_owner?.heldKeys ?? _heldKeys!).check(event);
    final KeyEventResult result = _node.isNew && isOkKey(event.logicalKey)
        ? KeyEventResult.handled
        : widget.onKey(event);
    if (event is KeyDownEvent && result == KeyEventResult.handled) {
      _owner?.took(event.logicalKey);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _node,
    includeSemantics: false,
    onKeyEvent: _onKey,
    child: MouseRegion(
      onHover: (_) {
        if (!_node.hasFocus) _take();
      },
      child: ListenableBuilder(
        listenable: _node,
        builder: (BuildContext context, _) =>
            widget.builder(context, _node.hasFocus),
      ),
    ),
  );
}

/// Text for the menu and the overlays, sized to be read from the sofa: 3% of
/// the screen height, but at least 16 and at most 32.
TextStyle tvTextStyle(BuildContext context, {required Color color}) =>
    (Theme.of(context).textTheme.titleMedium ?? const TextStyle()).copyWith(
      color: color,
      fontSize: (MediaQuery.sizeOf(context).height * 0.03).clamp(16.0, 32.0),
      height: 1.25,
      decoration: TextDecoration.none,
    );
