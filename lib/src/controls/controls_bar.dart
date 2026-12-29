import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../look/player_icon.dart';
import '../look/player_text.dart';
import '../look/round_button.dart';
import '../thumbnails/seek_thumbnail.dart';
import '../thumbnails/thumbnail_track.dart';
import 'playback_handle.dart';
import 'player_labels.dart';

/// The room left at both sides of a player [width] wide: 48, or less if it is
/// narrower than 960.
double playerMargin(double width) => (width / 20).clamp(16.0, 48.0);

/// How far [at] is through a video of [duration], from 0 to 1; 0 if the
/// duration is unknown.
double _fraction(Duration at, Duration duration) {
  final int total = duration.inMilliseconds;
  return total <= 0 ? 0 : (at.inMilliseconds / total).clamp(0.0, 1.0);
}

/// [d] in whole seconds, such as "01:05" or "1:00:00".
String formatTime(Duration d) {
  final int s = d.inSeconds;
  final String mm = (s ~/ 60 % 60).toString().padLeft(2, '0');
  final String ss = (s % 60).toString().padLeft(2, '0');
  return s >= 3600 ? '${s ~/ 3600}:$mm:$ss' : '$mm:$ss';
}

/// The picture for [at], centred over that point of the progress bar but kept
/// inside its margins, as TVs may cut off the edge of the screen. It is at most
/// [maxHeight] high, and at most as high as the room it gets. Not part of the
/// public API.
class SeekPreview extends StatelessWidget {
  /// Shows the picture of [thumbnails] for [at].
  const SeekPreview({
    super.key,
    required this.thumbnails,
    required this.at,
    required this.duration,
    required this.maxHeight,
    this.imageProvider,
  });

  /// The pictures.
  final ThumbnailTrack thumbnails;

  /// The position to show.
  final Duration at;

  /// The length of the video, or zero if unknown.
  final Duration duration;

  /// The height limit.
  final double maxHeight;

  /// Passed on to [SeekThumbnail].
  final ImageProvider Function(Uri)? imageProvider;

  static const double _maxWidth = 240;
  // Lower than this a preview says nothing.
  static const double _minHeight = 48;

  /// Cues stop short of their end time, so the very end asks just before it.
  /// Encoders round, so the last cue may also end up to a second early. It then
  /// stands for the rest of the video.
  ThumbnailCue? _find() {
    const Duration tick = Duration(microseconds: 1);
    const Duration second = Duration(seconds: 1);
    final ThumbnailCue? exact = thumbnails.at(
      at < duration ? at : duration - tick,
    );
    final ThumbnailCue? last = thumbnails.last;
    if (exact != null || last == null) return exact;
    return at >= last.end && last.end >= duration - second ? last : null;
  }

  @override
  Widget build(BuildContext context) {
    // Without a duration there is no point of the bar to put it over.
    final ThumbnailCue? thumbnail = duration > Duration.zero ? _find() : null;
    if (thumbnail == null) return const SizedBox.shrink();
    final Rect? region = thumbnail.region;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double screen = constraints.maxWidth;
        final double side = playerMargin(screen);
        final double height = math.min(maxHeight, constraints.maxHeight);
        if (height < _minHeight) return const SizedBox.shrink();
        double width = math.min(_maxWidth, screen - 2 * side);
        // A tall tile is narrowed until it fits. Without a region the shape is
        // unknown until the image loads, and SeekThumbnail does it.
        if (region != null) {
          width = math.min(width, height * region.width / region.height);
        }
        return _Over(
          x: side + (screen - 2 * side) * _fraction(at, duration),
          side: side,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height, maxWidth: width),
            child: SeekThumbnail(
              thumbnail: thumbnail,
              width: width,
              imageProvider: imageProvider,
            ),
          ),
        );
      },
    );
  }
}

/// Centres [child] over [x], but keeps it [side] away from both sides. As wide
/// as it can be, and as high as [child]. Like the bar, from the left in every
/// locale.
class _Over extends SingleChildRenderObjectWidget {
  const _Over({required this.x, required this.side, super.child});

  final double x;
  final double side;

  @override
  _RenderOver createRenderObject(BuildContext context) => _RenderOver(x, side);

  @override
  void updateRenderObject(BuildContext context, _RenderOver box) {
    if (box.x == x && box.side == side) return;
    box
      ..x = x
      ..side = side
      ..markNeedsLayout();
  }
}

class _RenderOver extends RenderShiftedBox {
  _RenderOver(this.x, this.side) : super(null);

  double x;
  double side;

  @override
  void performLayout() {
    final RenderBox child = this.child!
      ..layout(constraints.loosen(), parentUsesSize: true);
    final double width = constraints.maxWidth;
    size = constraints.constrain(Size(width, child.size.height));
    (child.parentData! as BoxParentData).offset = Offset(
      math.max(
        side,
        math.min(x - child.size.width / 2, width - side - child.size.width),
      ),
      0,
    );
  }
}

/// The bar of `TvPlayerControls`: progress, times and pointer buttons. Not
/// part of the public API.
class ControlsBar extends StatelessWidget {
  /// Draws the bar for [handle], showing [position] as where playback is.
  const ControlsBar({
    super.key,
    required this.handle,
    required this.position,
    required this.focus,
    required this.pointer,
    required this.seekStep,
    required this.onToggle,
    required this.onSeek,
    required this.labels,
    this.onMenu,
  });

  /// The player shown.
  final TvPlaybackHandle handle;

  /// The position to show: the player's, or where it is seeking to.
  final Duration position;

  /// The controls' own node. While it has focus, OK is for the play/pause
  /// button, which then shows a ring.
  final FocusNode focus;

  /// Whether the Magic Remote pointer is in use.
  final bool pointer;

  /// How far the rewind and forward buttons seek.
  final Duration seekStep;

  /// Called by the play/pause button.
  final VoidCallback onToggle;

  /// Called by the rewind and forward buttons.
  final ValueChanged<Duration> onSeek;

  /// The texts of the buttons.
  final TvPlayerLabels labels;

  /// Called by the menu button, which shows only if this is set.
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints box) =>
        _bar(context, playerMargin(box.maxWidth)),
  );

  Widget _bar(BuildContext context, double side) {
    // The labels shrink when the fonts leave them too little room.
    Widget time(Duration d) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        formatTime(d),
        style: playerTextStyle(context).copyWith(fontSize: 24),
      ),
    );

    // Pointer targets only. In key mode the keys act directly, so the
    // buttons stay out of the focus order and cannot trap focus.
    Widget button(
      String key,
      PlayerIconShape icon,
      String label,
      VoidCallback onTap,
    ) => ExcludeFocus(
      child: RoundButton(
        key: ValueKey<String>(key),
        tooltip: pointer ? label : null,
        size: math.max(24, side),
        lightsUp: pointer,
        icon: PlayerIcon(icon, semanticLabel: label),
        onTap: onTap,
      ),
    );

    final bool tenSeconds = seekStep == const Duration(seconds: 10);

    // Media controls read left to right in every locale.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: CustomPaint(
        painter: const BarScrim(),
        child: Padding(
          padding: EdgeInsets.fromLTRB(side, BarScrim.top, side, 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              PlayerProgress(
                position: position,
                duration: handle.duration,
                label: labels.progress,
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: time(position),
                    ),
                  ),
                  button(
                    'tv-controls-rewind',
                    tenSeconds
                        ? PlayerIconShape.back10
                        : PlayerIconShape.rewind,
                    labels.rewind,
                    () => onSeek(-seekStep),
                  ),
                  ListenableBuilder(
                    listenable: focus,
                    builder: (BuildContext context, Widget? button) => OkRing(
                      key: const ValueKey<String>('tv-controls-ring'),
                      shown: focus.hasPrimaryFocus,
                      child: button!,
                    ),
                    child: button(
                      'tv-controls-playpause',
                      handle.isPlaying
                          ? PlayerIconShape.pause
                          : PlayerIconShape.play,
                      handle.isPlaying ? labels.pause : labels.play,
                      onToggle,
                    ),
                  ),
                  button(
                    'tv-controls-forward',
                    tenSeconds
                        ? PlayerIconShape.forward10
                        : PlayerIconShape.forward,
                    labels.forward,
                    () => onSeek(seekStep),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        Flexible(child: time(handle.duration)),
                        if (onMenu != null)
                          button(
                            'tv-controls-menu',
                            PlayerIconShape.settings,
                            labels.settings,
                            onMenu!,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The progress bar, which cannot be moved. It fills from the left in every
/// locale. Not part of the public API.
class PlayerProgress extends StatelessWidget {
  /// Shows how far [position] is through [duration].
  const PlayerProgress({
    super.key,
    required this.position,
    required this.duration,
    required this.label,
  });

  /// Its height.
  static const double height = 6;

  /// Where playback is.
  final Duration position;

  /// The length, or zero if unknown.
  final Duration duration;

  /// The text for screen readers.
  final String label;

  /// How far playback is, from 0 to 1.
  double get value => _fraction(position, duration);

  @override
  Widget build(BuildContext context) => Semantics(
    // Without a container this would label the whole player.
    container: true,
    label: label,
    role: SemanticsRole.progressBar,
    minValue: '0',
    maxValue: '100',
    value: '${(value * 100).round()}',
    child: CustomPaint(
      size: const Size(double.infinity, height),
      painter: _ProgressPainter(value),
    ),
  );
}

class _ProgressPainter extends CustomPainter {
  const _ProgressPainter(this.value);

  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF8C8C8C),
    );
    if (value <= 0) return;
    canvas.drawRect(
      Offset.zero & Size(size.width * value, size.height),
      Paint()..color = const Color(0xFFFFFFFF),
    );
  }

  @override
  bool shouldRepaint(_ProgressPainter old) => old.value != value;
}

/// The ring around a round button that shows that OK goes to it. Not part of
/// the public API.
class OkRing extends StatelessWidget {
  /// Draws it over [child] while [shown].
  const OkRing({super.key, required this.shown, required this.child});

  /// Whether OK goes to [child].
  final bool shown;

  /// The button.
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: ShapeDecoration(
      shape: CircleBorder(
        side: shown
            ? const BorderSide(width: 4, color: Color(0xFFFFFFFF))
            : BorderSide.none,
      ),
    ),
    child: child,
  );
}

/// Darkens the picture behind the bar. It gets dark within the space above the
/// progress bar, so that this and the times can be seen over a white picture.
/// Not part of the public API.
class BarScrim extends CustomPainter {
  /// Paints it over the whole bar.
  const BarScrim();

  /// The height of the space above the progress bar.
  static const double top = 24;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect area = Offset.zero & size;
    canvas.drawRect(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const <Color>[
            Color(0x00000000),
            Color(0xC0000000),
            Color(0xCC000000),
          ],
          // Full a little above it, for the pixels that touch it.
          stops: <double>[0, (top - 4) / size.height, 1],
        ).createShader(area),
    );
  }

  @override
  bool shouldRepaint(BarScrim old) => false;
}
