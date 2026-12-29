import 'package:flutter/widgets.dart';

const Color _white = Color(0xFFFFFFFF);

/// The style for the player's texts: the font of the text around the player,
/// and nothing else from there. An app's theme is not asked, as an app may use
/// a copy of Material that this package cannot see. Not part of the public API.
TextStyle playerTextStyle(BuildContext context) {
  final TextStyle around = DefaultTextStyle.of(context).style;
  final bool usable = !_isWarning(around);
  return TextStyle(
    inherit: false,
    color: _white,
    fontFamily: usable ? around.fontFamily : null,
    fontFamilyFallback: usable ? around.fontFamilyFallback : null,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.25,
    height: 1.43,
    textBaseline: TextBaseline.alphabetic,
    leadingDistribution: TextLeadingDistribution.even,
    decoration: TextDecoration.none,
  );
}

/// Text for the menu and the overlays, sized to be read from the sofa: 3% of
/// the screen height, but at least 16 and at most 32.
TextStyle tvTextStyle(BuildContext context, {required Color color}) =>
    playerTextStyle(context).copyWith(
      color: color,
      fontSize: (MediaQuery.sizeOf(context).height * 0.03).clamp(16.0, 32.0),
      fontWeight: FontWeight.w500,
      letterSpacing: 0.15,
      height: 1.25,
    );

/// Whether [style] is the one that MaterialApp gives to texts outside a
/// Scaffold, to warn the developer: a double yellow line under red letters.
bool _isWarning(TextStyle style) =>
    style.decorationStyle == TextDecorationStyle.double &&
    style.decorationColor == const Color(0xFFFFFF00);

/// Keeps the warning style of MaterialApp away from the texts in [child], such
/// as those of the app's own overlays. Not part of the public API.
class PlainText extends StatelessWidget {
  /// Changes nothing if the text around the player has a normal style.
  const PlainText({super.key, required this.child});

  /// The player's layer.
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      _isWarning(DefaultTextStyle.of(context).style)
      ? DefaultTextStyle(style: playerTextStyle(context), child: child)
      : child;
}
