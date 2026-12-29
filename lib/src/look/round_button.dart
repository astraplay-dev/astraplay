import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'player_icon.dart';
import 'player_text.dart';

/// A round button for the pointer or a finger. It never takes focus: the keys
/// act on the player directly. Not part of the public API.
class RoundButton extends StatefulWidget {
  /// Shows [icon]; a click calls [onTap].
  const RoundButton({
    super.key,
    required this.icon,
    required this.size,
    required this.onTap,
    this.lightsUp = true,
    this.tooltip,
  });

  /// The icon, whose label is the name of the button.
  final PlayerIcon icon;

  /// The size of the icon.
  final double size;

  /// Called on a click.
  final VoidCallback onTap;

  /// Whether it lights up under the pointer.
  final bool lightsUp;

  /// The text shown above the button under the pointer.
  final String? tooltip;

  @override
  State<RoundButton> createState() => _RoundButtonState();
}

class _RoundButtonState extends State<RoundButton> {
  bool _hovered = false;
  bool _pressed = false;

  /// The end of a press also comes when the button is gone.
  void _press(bool pressed) {
    if (mounted) setState(() => _pressed = pressed);
  }

  Color get _light {
    if (_pressed) return const Color(0x5CFFFFFF);
    return _hovered && widget.lightsUp
        ? const Color(0x3DFFFFFF)
        : const Color(0x00FFFFFF);
  }

  @override
  Widget build(BuildContext context) {
    final Widget button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: Feedback.wrapForTap(widget.onTap, context),
      child: ConstrainedBox(
        // Room for a finger, also on a small player.
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              shape: const CircleBorder(),
              color: _light,
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: IconTheme(
                data: IconThemeData(size: widget.size, color: _white),
                child: widget.icon,
              ),
            ),
          ),
        ),
      ),
    );
    // Around the tooltip, or its text would go to the whole player.
    return Semantics(
      container: true,
      button: true,
      enabled: true,
      child: MouseRegion(
        cursor: kIsWeb ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        // Not the callbacks of the tap: it is also cancelled while the button is
        // being removed, when nothing may be built.
        child: Listener(
          onPointerDown: (_) => _press(true),
          onPointerUp: (_) => _press(false),
          onPointerCancel: (_) => _press(false),
          child: _withTooltip(button),
        ),
      ),
    );
  }

  Widget _withTooltip(Widget button) {
    final String? tooltip = widget.tooltip;
    if (tooltip == null || tooltip.isEmpty) return button;
    return RawTooltip(
      semanticsTooltip: tooltip,
      positionDelegate: (TooltipPositionContext at) => positionDependentBox(
        size: at.overlaySize,
        childSize: at.tooltipSize,
        target: at.target,
        verticalOffset: 24,
        // Below it the edge of the screen would cut it off.
        preferBelow: false,
      ),
      tooltipBuilder: (_, Animation<double> shown) => FadeTransition(
        opacity: shown,
        child: _Tip(tooltip, style: tvTextStyle(context, color: _white)),
      ),
      child: button,
    );
  }
}

const Color _white = Color(0xFFFFFFFF);

class _Tip extends StatelessWidget {
  const _Tip(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xF0181818),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Text(
        text,
        style: style.copyWith(
          fontSize: style.fontSize! < 20 ? 20 : style.fontSize,
        ),
      ),
    ),
  );
}
