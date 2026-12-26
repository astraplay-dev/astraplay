import 'package:flutter/widgets.dart';

import 'thumbnail_track.dart';

/// Draws one [ThumbnailCue], cutting its region out of a sprite sheet.
///
/// The picture is [width] wide and keeps the shape of the region, or of the
/// whole image when there is no region. A whole image gets narrower if the
/// parent limits the height. An image that fails to load shows nothing.
class SeekThumbnail extends StatelessWidget {
  /// Draws [thumbnail].
  const SeekThumbnail({
    super.key,
    required this.thumbnail,
    this.width = 240,
    this.imageProvider,
  });

  /// What to draw.
  final ThumbnailCue thumbnail;

  /// Width on screen, in logical pixels.
  final double width;

  /// Loads the image at a URL. Defaults to [NetworkImage].
  ///
  /// Return providers that compare equal for the same URL, as [NetworkImage]
  /// does, so that Flutter's image cache fetches a sprite sheet once. Images
  /// must have a scale of 1.0 and must not be resized: the region counts in
  /// image pixels.
  final ImageProvider Function(Uri)? imageProvider;

  static Widget _nothing(BuildContext _, Object _, StackTrace? _) =>
      const SizedBox.shrink();

  @override
  Widget build(BuildContext context) {
    final ImageProvider provider =
        imageProvider?.call(thumbnail.uri) ??
        NetworkImage(thumbnail.uri.toString());
    final Rect? region = thumbnail.region;
    if (region == null) {
      // The shape is known once the image has loaded. The box then shrinks with
      // it into the height it gets.
      return FittedBox(
        child: Image(
          image: provider,
          width: width,
          errorBuilder: _nothing,
          excludeFromSemantics: true,
        ),
      );
    }
    // The sheet at its own size, shifted so the region fills a box of the
    // region's size, which is then scaled to the width.
    return SizedBox(
      width: width,
      height: width * region.height / region.width,
      child: FittedBox(
        fit: BoxFit.fill,
        child: SizedBox.fromSize(
          size: region.size,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: 0,
              minHeight: 0,
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: Transform.translate(
                offset: -region.topLeft,
                child: Image(
                  image: provider,
                  errorBuilder: _nothing,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
