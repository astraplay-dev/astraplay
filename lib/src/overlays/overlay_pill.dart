import 'package:flutter/widgets.dart';

import '../look/player_text.dart';

const Color _black = Color(0xFF000000);
const Color _white = Color(0xFFFFFFFF);

/// The look of the overlays: a dark pill that, with focus, turns white inside
/// a white ring. A dark edge around the ring keeps it visible over a white
/// picture. Not part of the public API.
class OverlayPill extends StatelessWidget {
  /// Draws [children] in a row; a click calls [onTap]. Without it this is a
  /// text, not a button.
  const OverlayPill({
    super.key,
    required this.focused,
    this.onTap,
    required this.children,
  });

  /// Whether keys go to this overlay.
  final bool focused;

  /// Called on a click.
  final VoidCallback? onTap;

  /// The content, from start to end.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final Color ink = focused ? _black : _white;
    final TextStyle style = tvTextStyle(context, color: ink);
    return Semantics(
      container: true,
      button: onTap != null,
      focused: onTap == null ? null : focused,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // The ring keeps its place without focus, so nothing moves.
        child: Container(
          margin: const EdgeInsets.all(4),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: focused ? _black : null,
            border: Border.all(
              width: 4,
              color: focused ? _white : const Color(0x00000000),
            ),
            borderRadius: BorderRadius.circular(14),
            // The dark edge. It fills the margin.
            boxShadow: focused
                ? const <BoxShadow>[BoxShadow(spreadRadius: 4)]
                : null,
          ),
          child: Container(
            constraints: BoxConstraints(maxWidth: style.fontSize! * 20),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: focused ? _white : const Color(0xE6181818),
              borderRadius: BorderRadius.circular(8),
            ),
            child: DefaultTextStyle(
              style: style.copyWith(fontWeight: FontWeight.w700),
              child: IconTheme.merge(
                data: IconThemeData(color: ink, size: style.fontSize! * 1.25),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
