import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../controls/controls_bar.dart';
import '../controls/held_keys.dart';
import '../controls/player_focus.dart';
import '../controls/player_labels.dart';
import '../look/player_icon.dart';
import '../look/player_text.dart';
import '../look/round_button.dart';
import '../look/spinner.dart';
import '../overlays/overlay_pill.dart';

/// Controls for a TV remote while an ad plays, to show in place of
/// `TvPlayerControls`. It knows nothing about where the ad comes from: pass it
/// plain values, and rebuild it when they change.
///
/// It shows which ad plays, the time left, a progress bar that cannot be moved,
/// and a button to skip the ad once that is allowed.
///
/// Keys:
///
/// - OK and Enter use the control that has focus. That is the skip button once
///   it is allowed, and play/pause before.
/// - Left and Right move between play/pause, "Learn more" and the skip button.
///   So "Learn more" is one press from play/pause.
/// - Play, Pause, Play/Pause and Stop work whatever has focus.
/// - Nothing seeks: Rewind, Fast-forward, Up and Down do nothing.
/// - Back calls [onBack]. Without it Back is left to the app, such as a
///   `PopScope` or the `Navigator`.
///
/// A held key is one press. When the skip button gets focus because it came, or
/// play/pause because another control went away, OK does nothing for a second,
/// as the press may be meant for what was there before. Moving to another
/// control ends that second. Clicks work at once: hovering over a control with
/// the pointer focuses it, and a click uses it.
///
/// For a second after a skip, OK does nothing, and neither does another click on
/// the skip button, also if the next ad has begun.
///
/// To go from the video to an ad and back, build this in the place of the
/// `TvPlayerControls`, with nothing between the two, not even a spinner for one
/// frame. Focus then moves along, also with an `AnimatedSwitcher`. In a slide the
/// old controls get the keys until they leave, and the seconds below start only
/// then. While they are there, a `TvNextUpCountdown` in them still counts: remove
/// it first, or ignore its `onPlayNext` once the ad has begun.
///
/// Focus does not move along in a transition where the two never lie over each
/// other: a push, or a slide during which the device stalls. An arrow press
/// towards the controls then brings the remote back to them. A direct swap or a
/// fade does not have this.
///
/// A dialog on top keeps its focus. Presses may still be meant for what was
/// there before, so
///
/// - in the first second of the ad, OK, Left, Right and Back do nothing. Back is
///   then used up even without [onBack], as it may be meant to close the menu.
/// - in the first second of the video, OK does nothing.
///
/// Play, Pause, Play/Pause, Stop and clicks always work at once.
///
/// The texts follow the ambient direction. The progress bar always fills from
/// the left, like that of `TvPlayerControls`.
class TvAdControls extends StatefulWidget {
  /// Creates the ad controls over [child], usually the video.
  const TvAdControls({
    super.key,
    required this.child,
    this.adNumber = 1,
    this.adCount = 1,
    required this.position,
    this.duration,
    this.skipIn,
    this.paused = false,
    this.loading = false,
    required this.onSkip,
    required this.onPlay,
    required this.onPause,
    this.onLearnMore,
    this.onBack,
    this.labels = const TvPlayerLabels(),
  });

  /// Content under the controls.
  final Widget child;

  /// Which ad of the break this is, from 1. Change it with each ad: the skip
  /// button then ignores OK for a second again. Do not give each ad a [key] of
  /// its own: a double click would then skip two.
  final int adNumber;

  /// How many ads the break has. With more than one, "Ad 1 of 2" is shown.
  final int adCount;

  /// How far this ad is.
  final Duration position;

  /// How long this ad is. Null or zero if unknown: the time left and the
  /// progress are then not shown.
  final Duration? duration;

  /// The time until the ad may be skipped. Zero or less: now. Null: never.
  final Duration? skipIn;

  /// Whether the ad is paused. Update it at once: OK, Play/Pause and a click on
  /// the button call [onPlay] or [onPause] by it.
  final bool paused;

  /// Whether the ad is waiting for data. It shows a spinner.
  final bool loading;

  /// Called when the viewer skips the ad. Only while [skipIn] allows it.
  ///
  /// If the same ad is still shown a second later, another press calls it again.
  /// So a repeated call for one ad must be harmless.
  final VoidCallback onSkip;

  /// Called to play the ad again. The Play key calls it whether the ad is
  /// [paused] or not, so a call for an ad that plays must be harmless.
  final VoidCallback onPlay;

  /// Called to pause the ad. The Pause and Stop keys call it whether the ad is
  /// [paused] or not, so a call for a paused ad must be harmless.
  final VoidCallback onPause;

  /// Called when the viewer wants to know more about what the ad shows. Without
  /// it there is no such button.
  final VoidCallback? onLearnMore;

  /// Called on Back. When null, Back is passed on to the app. Neither happens in
  /// the first second after the video.
  final VoidCallback? onBack;

  /// The texts, to translate them.
  final TvPlayerLabels labels;

  @override
  State<TvAdControls> createState() => _TvAdControlsState();
}

/// What OK can go to, from start to end.
enum _Control { playPause, learnMore, skip }

class _TvAdControlsState extends State<TvAdControls> {
  /// Gets every key. Which control they are for is [_active], so focus cannot
  /// go away with a button.
  final PlayerFocusNode _focus = PlayerFocusNode(
    debugLabel: 'TvAdControls',
    modal: false,
    forAd: true,
  );
  final HeldKeys _heldKeys = HeldKeys();

  /// What the viewer moved to, or null for the default.
  _Control? _chosen;

  /// Runs for a second after a skip. A press or a click then may still be meant
  /// for the ad that was skipped.
  Timer? _afterSkip;
  bool get _justSkipped => _afterSkip?.isActive ?? false;

  /// Runs for the first second in the place of `TvPlayerControls`. Keys then may
  /// still be meant for the video.
  Timer? _afterVideo;

  /// The key ignored for that. Its repeats do nothing after that second either.
  LogicalKeyboardKey? _ignored;

  static bool _canSkip(TvAdControls ad) =>
      ad.skipIn != null && ad.skipIn! <= Duration.zero;

  static List<_Control> _controlsOf(TvAdControls ad) => <_Control>[
    _Control.playPause,
    if (ad.onLearnMore != null) _Control.learnMore,
    if (_canSkip(ad)) _Control.skip,
  ];

  /// Not "Learn more": it may lead away from the video.
  static _Control _defaultOf(TvAdControls ad) =>
      _canSkip(ad) ? _Control.skip : _Control.playPause;

  _Control get _active => _chosen ?? _defaultOf(widget);

  @override
  void initState() {
    super.initState();
    takeOverFocus(
      context,
      _focus,
      then: (PlayerFocusNode old) {
        if (!old.forAd) _afterVideo = Timer(const Duration(seconds: 1), () {});
      },
    );
    if (_active != _Control.playPause) _focus.startWait();
  }

  @override
  void didUpdateWidget(TvAdControls old) {
    super.didUpdateWidget(old);
    final _Control before = _chosen ?? _defaultOf(old);
    final bool next = old.adNumber != widget.adNumber;
    final bool skipCame = !_canSkip(old) && _canSkip(widget);
    if (next || skipCame || !_controlsOf(widget).contains(_chosen)) {
      _chosen = null;
    }
    if (_active != before || (next && _active != _Control.playPause)) {
      _focus.startWait();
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
    _afterSkip?.cancel();
    _afterVideo?.cancel();
    _heldKeys.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _toggle() => widget.paused ? widget.onPlay() : widget.onPause();

  void _use(_Control control) {
    switch (control) {
      case _Control.playPause:
        _toggle();
      case _Control.learnMore:
        widget.onLearnMore?.call();
      case _Control.skip:
        if (_justSkipped) return;
        _afterSkip = Timer(const Duration(seconds: 1), () {});
        widget.onSkip();
    }
  }

  void _choose(_Control control) {
    if (!_focus.hasPrimaryFocus) _focus.requestFocus();
    if (control != _active) setState(() => _chosen = control);
  }

  void _move(int step) {
    final List<_Control> controls = _controlsOf(widget);
    final int to = controls.indexOf(_active) + step;
    if (to < 0 || to >= controls.length) return;
    // The viewer sees where OK goes now.
    _focus.endWait();
    _choose(controls[to]);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    event = _heldKeys.check(event);
    final LogicalKeyboardKey key = event.logicalKey;
    final bool pressed = event is KeyDownEvent;

    if (pressed) _ignored = null;
    if (key == _ignored) return KeyEventResult.handled;
    if ((_afterVideo?.isActive ?? false) &&
        (isOkKey(key) ||
            isBackKey(key) ||
            key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.arrowRight)) {
      _ignored = key;
      return KeyEventResult.handled;
    }

    if (isBackKey(key)) {
      final VoidCallback? onBack = widget.onBack;
      if (onBack == null) return KeyEventResult.ignored;
      if (pressed) onBack();
    } else if (isOkKey(key)) {
      if (!pressed) return KeyEventResult.handled;
      if (!_focus.hasPrimaryFocus) {
        // From a widget in the child. No ring shows yet what OK would do.
        _focus.requestFocus();
      } else if (!_focus.isNew && !_justSkipped) {
        _use(_active);
      }
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      final bool toEnd =
          (key == LogicalKeyboardKey.arrowRight) ==
          (Directionality.of(context) == TextDirection.ltr);
      if (pressed) _move(toEnd ? 1 : -1);
    } else if (key == LogicalKeyboardKey.mediaPlayPause) {
      if (pressed) _toggle();
    } else if (key == LogicalKeyboardKey.mediaPlay) {
      if (pressed) widget.onPlay();
    } else if (isPauseKey(event)) {
      if (pressed) widget.onPause();
    } else if (key != LogicalKeyboardKey.arrowUp &&
        key != LogicalKeyboardKey.arrowDown &&
        key != LogicalKeyboardKey.mediaRewind &&
        key != LogicalKeyboardKey.mediaFastForward) {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focus,
    autofocus: mayAutofocus(context),
    includeSemantics: false,
    onKeyEvent: _onKey,
    child: Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // The bar redraws with every position. The boundaries keep the rest
        // from being painted again with it.
        RepaintBoundary(child: widget.child),
        Align(
          alignment: Alignment.bottomCenter,
          child: RepaintBoundary(
            child: PlainText(
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints box) =>
                    ListenableBuilder(
                      listenable: _focus,
                      builder: (BuildContext context, _) =>
                          _bar(context, playerMargin(box.maxWidth)),
                    ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _bar(BuildContext context, double side) {
    final Duration duration = widget.duration ?? Duration.zero;
    return CustomPaint(
      painter: const BarScrim(),
      child: Padding(
        padding: EdgeInsets.fromLTRB(side, BarScrim.top, side, 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              spacing: 8,
              children: <Widget>[
                _playPause(side),
                // Texts and buttons shrink when they do not fit.
                Expanded(
                  flex: 2,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _info(context, duration),
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FittedBox(fit: BoxFit.scaleDown, child: _buttons()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: PlayerProgress.height,
              child: duration > Duration.zero
                  ? PlayerProgress(
                      position: widget.position,
                      duration: duration,
                      label: widget.labels.progress,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  bool _hasOk(_Control control) => _focus.hasPrimaryFocus && _active == control;

  /// Lets the pointer focus [control].
  Widget _hover(_Control control, Widget child) => MouseRegion(
    // Not onEnter: that also fires when a button comes under a pointer that is
    // not moving, and would take focus from the keys.
    onHover: (_) => _choose(control),
    child: child,
  );

  Widget _playPause(double side) {
    final bool focused = _hasOk(_Control.playPause);
    void onTap() => _use(_Control.playPause);
    return _hover(
      _Control.playPause,
      Semantics(
        container: true,
        button: true,
        focused: focused,
        label: widget.paused ? widget.labels.play : widget.labels.pause,
        onTap: onTap,
        excludeSemantics: true,
        child: OkRing(
          key: const ValueKey<String>('tv-ad-playpause'),
          shown: focused,
          child: ExcludeFocus(
            child: RoundButton(
              size: math.max(24, side),
              icon: PlayerIcon(
                widget.paused ? PlayerIconShape.play : PlayerIconShape.pause,
              ),
              onTap: onTap,
            ),
          ),
        ),
      ),
    );
  }

  /// Which ad this is, and the time left.
  Widget _info(BuildContext context, Duration duration) {
    final TvPlayerLabels labels = widget.labels;
    final TextStyle style = tvTextStyle(
      context,
      color: const Color(0xFFFFFFFF),
    );
    final Duration left = duration - widget.position;
    final String time = formatTime(Duration(seconds: _seconds(left)));
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 16,
      children: <Widget>[
        Text(
          widget.adCount > 1
              ? labels.adOf
                    .replaceAll('{number}', '${widget.adNumber}')
                    .replaceAll('{count}', '${widget.adCount}')
              : labels.ad,
          style: style.copyWith(fontWeight: FontWeight.w700),
        ),
        if (duration > Duration.zero)
          Text(
            time,
            style: style,
            semanticsLabel: labels.adTimeLeft.replaceAll('{time}', time),
          ),
        if (widget.loading)
          SizedBox.square(
            dimension: style.fontSize,
            child: Spinner(label: labels.loading),
          ),
      ],
    );
  }

  Widget _buttons() {
    final TvPlayerLabels labels = widget.labels;
    final Duration? skipIn = widget.skipIn;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (widget.onLearnMore != null)
          _button(_Control.learnMore, labels.learnMore, PlayerIconShape.info),
        if (_canSkip(widget))
          _button(_Control.skip, labels.skipAd, PlayerIconShape.next)
        else if (skipIn != null)
          OverlayPill(
            focused: false,
            children: <Widget>[
              Text(
                labels.skipAdIn.replaceAll('{seconds}', '${_seconds(skipIn)}'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _button(_Control control, String label, PlayerIconShape icon) =>
      _hover(
        control,
        OverlayPill(
          key: ValueKey<String>(
            control == _Control.skip ? 'tv-ad-skip' : 'tv-ad-learn-more',
          ),
          focused: _hasOk(control),
          onTap: () => _use(control),
          children: <Widget>[
            Flexible(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            PlayerIcon(icon),
          ],
        ),
      );

  /// [time] in seconds, rounded up, so that a countdown ends as it reaches 0.
  static int _seconds(Duration time) =>
      math.max(0, (time.inMicroseconds / 1000000).ceil());
}
