import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../menu/player_menu.dart';
import '../thumbnails/seek_thumbnail.dart';
import '../thumbnails/thumbnail_track.dart';
import 'controls_bar.dart';
import 'held_keys.dart';
import 'input_mode.dart';
import 'playback_handle.dart';
import 'player_focus.dart';
import 'player_labels.dart';
import 'run_logged.dart';
import 'seek_tracker.dart';

/// Player controls for a TV remote: five-way keys and the Magic Remote
/// pointer.
///
/// Keys: Left/Right and Rewind/Fast-forward seek by [seekStep]; OK, Enter and
/// Play/Pause toggle; Pause (matched by logical or physical key) and Stop
/// pause; Up/Down show the bar. Back (delivered as Escape when the
/// app sets `"disableBackHistoryAPI": true`) hides a visible bar, otherwise
/// calls [onBack]; without [onBack] it is left unhandled so the app (a
/// `PopScope`, the `Navigator`) can act on it. Moving the pointer shows the
/// bar and enables hover on its buttons; pressing a key switches back to key
/// mode.
///
/// Presses add up: a seek moves from where the last one was headed, even if
/// the player still reports the old position, and the bar shows that target
/// until the player gets there. Only one `seekTo` runs at a time: presses made
/// meanwhile are sent as one seek when it ends. With [thumbnails], a preview of
/// the target shows above the progress bar for a moment after each seek.
///
/// ## Focus
///
/// One focus node, the controls' own, gets every key, unless a menu or an
/// overlay is on the screen. The bar's buttons are for the pointer and never
/// take focus.
///
/// - Playing, bar hidden or shown: the controls have focus. With a [menu],
///   Down opens it while the bar is shown. So from a hidden bar two presses
///   open it, however quick: the first shows the bar. Holding Down is one press.
/// - Menu open: the menu has focus, before any overlay. See [TvPlayerMenu] for
///   its keys. Only Play, Pause and Play/Pause reach the player. The bar stays.
///   Back closes the menu and nothing else.
/// - Overlay shown, such as [TvSkipButton] or [TvNextUpCountdown]: the overlay
///   has focus and uses OK. Every other key goes on to the controls and does
///   what it always does, but with the bar hidden Back cancels a countdown,
///   whichever overlay has focus. With several, the newest has focus.
/// - Overlay and bar shown: Up moves on, from the newest overlay through the
///   older ones to the controls themselves, and round again. While the controls
///   have focus, OK toggles playback and the play/pause button shows a ring.
///   When the bar hides, the newest overlay has focus again.
/// - Overlay that has just come, or that has focus because the one before it
///   went away: OK does nothing for a second, as the press may be meant for
///   what was there before. Coming back from the menu or by Up does not start
///   that second again.
/// - Just back from an ad, in the place of a `TvAdControls`: OK does nothing for
///   a second, as the press may be meant for the ad.
/// - A skip under way: OK does nothing until the seek is over, so pressing it
///   twice does not pause.
///
/// Focus never ends up nowhere. When a menu or an overlay goes away for any
/// reason, focus returns to what had it before. Whenever that is the controls'
/// own node, or another overlay, they pass it on to the menu or overlay in
/// front. So an overlay that comes while the menu is open gets focus when the
/// menu closes. If focus is outside the controls, for example in a dialog, an
/// overlay does not take it; it gets it when the dialog closes. A focusable
/// widget of yours in [child] gets focus back after the menu.
///
/// A held key acts only where it was pressed: repeats never pick, skip or
/// cancel, the key that opened the menu does not run through it, and an OK
/// still held from the screen before does nothing. Holding Back while the bar is
/// shown only hides it; with the bar hidden it calls [onBack] once.
///
/// In LG's webOS TV 26 Simulator the browser sends a held key as more presses,
/// without the repeat flag. Flutter for the web sends a synthesized release
/// before each of these. A press right after such a release, and at most 1 s
/// after the last press of that key, is taken for a repeat. So is one whose
/// first press came before the controls. All others count, however quick.
///
/// ## Direction
///
/// The bar always lays out left to right, also in right-to-left locales, as
/// is usual for media controls: Rewind stays on the left, like the Left key,
/// and progress fills from the left. [child], [overlays] and the menu keep the
/// ambient direction.
class TvPlayerControls extends StatefulWidget {
  /// Creates the controls over [child], usually the video.
  const TvPlayerControls({
    super.key,
    required this.handle,
    required this.child,
    this.onBack,
    this.seekStep = const Duration(seconds: 10),
    this.hideAfter = const Duration(seconds: 5),
    this.thumbnails,
    this.menu = const <PlayerMenuSection>[],
    this.overlays = const <Widget>[],
    this.labels = const TvPlayerLabels(),
    this.onSeek,
    this.thumbnailImageProvider,
  });

  /// The player to control. Another one ends the seek under way, so keep one
  /// object per player; see [TvPlaybackHandle].
  final TvPlaybackHandle handle;

  /// Content under the controls.
  final Widget child;

  /// Called on Back when the bar is hidden, typically to leave the screen.
  /// When null, Back with the bar hidden is passed on to the app.
  final VoidCallback? onBack;

  /// How far one seek moves.
  final Duration seekStep;

  /// How long the bar stays after the last input.
  final Duration hideAfter;

  /// Preview pictures to show while seeking, usually from
  /// [ThumbnailTrack.load]. None are shown while the duration is unknown.
  final ThumbnailTrack? thumbnails;

  /// The settings menu. With at least one option, Down opens it while the bar
  /// is shown, and the bar gets a menu button for the pointer.
  ///
  /// It may change while the menu is open. The menu closes if no option is
  /// left.
  final List<PlayerMenuSection> menu;

  /// Small widgets such as [TvSkipButton] and [TvNextUpCountdown], stacked in
  /// the bottom corner on the end side: right, or left in right-to-left
  /// locales. They stay above the bar and the seek preview, and shrink to the
  /// room there.
  ///
  /// The same widgets also get focus inside [child], but there the bar can
  /// cover them.
  final List<Widget> overlays;

  /// The texts of the bar, the menu and the overlays, to translate them.
  final TvPlayerLabels labels;

  /// Called just before each `seekTo` that is sent to [handle], with its
  /// target. That covers the keys, the buttons and a [TvSkipButton] for the
  /// same [handle] without an `onSkip`. Presses sent together as one seek are
  /// one call. Made for `PlaybackQoe.markSeek`. An error is logged and does not
  /// stop the seek.
  final ValueChanged<Duration>? onSeek;

  /// Loads the pictures of [thumbnails], as [SeekThumbnail.imageProvider].
  final ImageProvider Function(Uri)? thumbnailImageProvider;

  @override
  State<TvPlayerControls> createState() => _TvPlayerControlsState();
}

class _TvPlayerControlsState extends State<TvPlayerControls>
    implements PlayerFocusOwner {
  final PlayerFocusNode _focus = PlayerFocusNode(
    debugLabel: 'TvPlayerControls',
    modal: false,
  );
  TvInputMode _mode = TvInputMode.dpad;
  bool _visible = false;
  Timer? _hide;
  late final SeekTracker _seek = SeekTracker(
    _refresh,
    onSend: (Duration to) => runLogged('onSeek', () => widget.onSeek?.call(to)),
  );

  /// Redraws the bar and the preview, and nothing else.
  final ValueNotifier<int> _ticks = ValueNotifier<int>(0);

  bool _menuOpen = false;

  // What is shown and wants focus, the newest last.
  final List<PlayerFocusNode> _menus = <PlayerFocusNode>[];
  final List<PlayerFocusNode> _overlays = <PlayerFocusNode>[];

  /// What the viewer moved to while the bar is shown: an overlay or the
  /// controls' own node. Null for the newest overlay.
  FocusNode? _chosen;

  /// What Back cancels while the bar is hidden, the newest last.
  final List<VoidCallback> _backs = <VoidCallback>[];

  /// The last key used by a menu or an overlay, or the Back that hid the bar.
  /// Its repeats do nothing.
  LogicalKeyboardKey? _taken;

  @override
  final HeldKeys heldKeys = HeldKeys();

  @override
  void initState() {
    super.initState();
    takeOverFocus(
      context,
      _focus,
      then: (PlayerFocusNode old) {
        if (old.forAd) _focus.startWait();
      },
    );
    _focus.addListener(_passOn);
    widget.handle.addListener(_onHandle);
  }

  @override
  void didUpdateWidget(TvPlayerControls old) {
    super.didUpdateWidget(old);
    if (old.handle != widget.handle) {
      old.handle.removeListener(_onHandle);
      widget.handle.addListener(_onHandle);
      _seek.reset();
    }
    if (_menuOpen && !_hasMenu) {
      _menuOpen = false;
      _restartHide();
    }
  }

  @override
  void deactivate() {
    _focus.leaving.value = true;
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _focus.leaving.value = false;
  }

  @override
  void dispose() {
    _hide?.cancel();
    heldKeys.dispose();
    _seek.reset();
    widget.handle.removeListener(_onHandle);
    _focus.dispose();
    _ticks.dispose();
    super.dispose();
  }

  /// The menu or overlay that gets the keys; null if the controls do.
  FocusNode? get _front {
    final FocusNode? front =
        _menus.lastOrNull ?? _chosen ?? _overlays.lastOrNull;
    return front == _focus ? null : front;
  }

  /// The controls' own node keeps focus only while nothing is in front.
  void _passOn() {
    if (_focus.hasPrimaryFocus) _front?.requestFocus();
  }

  @override
  void show(PlayerFocusNode node) {
    if (node.modal) {
      // Hover shows it again.
      if (!_menus.contains(node)) _menus.add(node);
    } else if (_overlays.contains(node)) {
      _chosen = node;
    } else {
      _overlays.add(node);
      _chosen = null;
    }
    if (_focus.hasFocus) {
      _front!.requestFocus();
    } else if (node.modal) {
      // By way of the controls, so focus can return to them.
      _focus.requestFocus();
    }
  }

  @override
  void gone(PlayerFocusNode node) {
    _menus.remove(node);
    final bool active = node == (_chosen ?? _overlays.lastOrNull);
    _overlays.remove(node);
    if (active) {
      _chosen = null;
      _overlays.lastOrNull?.startWait();
    } else if (_overlays.isEmpty) {
      _chosen = null;
    }
  }

  @override
  void focused(PlayerFocusNode node) {
    if (node != _front) (_front ?? _focus).requestFocus();
  }

  /// Moves focus from the newest overlay through the older ones to the
  /// controls, and round again.
  void _focusNext() {
    final List<FocusNode> order = <FocusNode>[..._overlays.reversed, _focus];
    // From a widget of the app (-1) to the newest.
    final int at = order.indexWhere((FocusNode n) => n.hasPrimaryFocus);
    _chosen = order[(at + 1) % order.length]..requestFocus();
  }

  @override
  void addBack(VoidCallback cancel) => _backs.add(cancel);

  @override
  void removeBack(VoidCallback cancel) => _backs.remove(cancel);

  @override
  void took(LogicalKeyboardKey key) {
    _taken = key;
    _setMode(TvInputMode.dpad);
  }

  @override
  bool seekTo(TvPlaybackHandle handle, Duration to, VoidCallback onEnd) {
    if (handle != widget.handle) return false;
    _seek.seekTo(handle, to, onEnd);
    _refresh();
    return true;
  }

  bool get _hasMenu =>
      widget.menu.any((PlayerMenuSection s) => s.options.isNotEmpty);

  void _setMenuOpen(bool open) {
    setState(() => _menuOpen = open);
    _show();
  }

  void _closeMenu() => _setMenuOpen(false);

  void _onHandle() {
    _seek.arrive(widget.handle.position);
    _refresh();
  }

  void _refresh() {
    if (mounted) _ticks.value++;
  }

  void _hideBar() {
    _hide?.cancel();
    _seek.hidePreview();
    setState(() => _visible = false);
    if (_chosen == null) return;
    // Focus in a dialog or on a widget of the app stays there.
    final bool ours = _chosen!.hasPrimaryFocus;
    _chosen = null;
    if (ours) _front?.requestFocus();
  }

  void _restartHide() {
    _hide?.cancel();
    // The bar stays for as long as the menu is open.
    if (!_menuOpen) {
      _hide = Timer(widget.hideAfter, () {
        if (mounted) _hideBar();
      });
    }
  }

  /// Shows the bar, or redraws it, for a new seek target.
  void _show() {
    _restartHide();
    _visible ? _refresh() : setState(() => _visible = true);
  }

  void _toggle() => widget.handle.isPlaying
      ? runLogged('pause', widget.handle.pause)
      : runLogged('play', widget.handle.play);

  void _seekBy(Duration delta) => _seek.seek(widget.handle, delta);

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    event = heldKeys.check(event);
    final LogicalKeyboardKey key = event.logicalKey;

    if (event is KeyDownEvent) _taken = null;
    if (key == _taken) return KeyEventResult.handled;

    // The menu gets focus a frame after it opened. Until then its keys come
    // here, and must not reach the player.
    if (_menuOpen && isMenuKey(key)) {
      if (event is KeyDownEvent && isBackKey(key)) _closeMenu();
      return KeyEventResult.handled;
    }

    if (isBackKey(key)) {
      if (!_visible && _backs.isNotEmpty) {
        if (event is KeyDownEvent) {
          took(key);
          _backs.last();
        }
        return KeyEventResult.handled;
      }
      if (!_visible && widget.onBack == null) return KeyEventResult.ignored;
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      _setMode(TvInputMode.dpad);
      if (_visible) {
        _taken = key;
        _hideBar();
      } else {
        widget.onBack!.call();
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.mediaFastForward) {
      _seekBy(widget.seekStep);
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.mediaRewind) {
      _seekBy(-widget.seekStep);
    } else if (isOkKey(key) || key == LogicalKeyboardKey.mediaPlayPause) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      if (isOkKey(key) && (_seek.skipping || _focus.isNew)) {
        return KeyEventResult.handled;
      }
      _toggle();
    } else if (key == LogicalKeyboardKey.mediaPlay) {
      runLogged('play', widget.handle.play);
    } else if (isPauseKey(event)) {
      runLogged('pause', widget.handle.pause);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      if (event is KeyDownEvent && _visible && _hasMenu) _setMenuOpen(true);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      if (event is KeyDownEvent && _visible && _overlays.isNotEmpty) {
        _focusNext();
      }
    } else {
      return KeyEventResult.ignored;
    }
    _setMode(TvInputMode.dpad);
    _show();
    return KeyEventResult.handled;
  }

  void _setMode(TvInputMode mode) {
    if (_mode != mode) setState(() => _mode = mode);
  }

  void _onPointer(PointerEvent _) {
    _setMode(TvInputMode.pointer);
    _show();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      autofocus: mayAutofocus(context),
      onKeyEvent: _onKey,
      child: MouseRegion(
        onHover: _onPointer,
        child: PlayerFocusScope(
          owner: this,
          handle: widget.handle,
          menuOpen: _menuOpen,
          labels: widget.labels,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              // The bar redraws with every position. The boundaries keep the
              // rest from being painted again with it.
              RepaintBoundary(child: widget.child),
              if (_visible || widget.overlays.isNotEmpty)
                RepaintBoundary(
                  child: Material(
                    type: MaterialType.transparency,
                    child: LayoutBuilder(builder: _layer),
                  ),
                ),
              if (_menuOpen)
                RepaintBoundary(
                  child: TvPlayerMenu(
                    sections: widget.menu,
                    onClose: _closeMenu,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The bar, and in the room above it the overlays and the seek preview. The
  /// overlays move up for the preview, so neither covers the other.
  Widget _layer(BuildContext context, BoxConstraints player) {
    final double margin = playerMargin(player.maxWidth);
    final ThumbnailTrack? thumbnails = widget.thumbnails;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints room) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      margin,
                      8,
                      margin,
                      _visible ? 0 : margin,
                    ),
                    child: Align(
                      alignment: AlignmentDirectional.bottomEnd,
                      child: RepaintBoundary(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: widget.overlays,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_visible && thumbnails != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: room.maxHeight),
                    child: ListenableBuilder(
                      listenable: _ticks,
                      builder: (_, _) => switch (_seek.preview) {
                        null => const SizedBox.shrink(),
                        final Duration at => SeekPreview(
                          thumbnails: thumbnails,
                          at: at,
                          duration: widget.handle.duration,
                          // On a small player this leaves an overlay the
                          // height to stay readable.
                          maxHeight: widget.overlays.isEmpty
                              ? player.maxHeight / 3
                              : math.min(
                                  player.maxHeight / 3,
                                  room.maxHeight * 0.4,
                                ),
                          imageProvider: widget.thumbnailImageProvider,
                        ),
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_visible)
          ListenableBuilder(
            key: const ValueKey<String>('tv-controls-bar'),
            listenable: _ticks,
            builder: (_, _) => ControlsBar(
              handle: widget.handle,
              position: _seek.target ?? widget.handle.position,
              focus: _focus,
              pointer: _mode == TvInputMode.pointer,
              seekStep: widget.seekStep,
              onToggle: () {
                _toggle();
                _show();
              },
              onSeek: (Duration d) {
                _seekBy(d);
                _show();
              },
              labels: widget.labels,
              onMenu: _hasMenu ? () => _setMenuOpen(true) : null,
            ),
          ),
      ],
    );
  }
}
