# Seek previews

Give the controls a `ThumbnailTrack` and they show a picture of the target
above the progress bar while the viewer seeks:

```dart
final ThumbnailTrack thumbnails = await ThumbnailTrack.load(
  Uri.parse('https://example.com/video/thumbs.vtt'),
);

TvPlayerControls(handle: handle, thumbnails: thumbnails, child: video);
```

The track is a WebVTT file. Each cue covers a stretch of the video and names an
image, or a region of a sprite sheet:

```
WEBVTT

00:00.000 --> 00:10.000
sheet.jpg#xywh=0,0,160,90

00:10.000 --> 00:20.000
sheet.jpg#xywh=160,0,160,90
```

- Relative image URLs resolve against the URL of the track.
- Cues that cannot be read are skipped. Cues should not overlap.
- `load` uses an HTTP GET. Pass `fetch:` to add headers or a cache. On the web
  the server must allow your app to read the track (CORS).
- Images load with `NetworkImage`. Pass `thumbnailImageProvider` to load them
  in another way, such as with headers. On the web the server must allow your
  app to read the images too (CORS).
- Flutter's image cache is shared, and a sheet larger than that cache (100 MB
  decoded by default) is not kept. A decoded sheet takes 4 bytes per pixel. TVs
  have little memory, so prefer small sheets and consider a smaller cache:
  `PaintingBinding.instance.imageCache.maximumSizeBytes = 40 << 20;`
- The preview is up to 240 px wide and a third of the player high, and is left
  out when there is no room above the bar. It stays inside the side margins of
  the bar, and the overlays move up for it. Images must have a scale of 1.0.
- There is no preview while the duration is unknown.
- `SeekThumbnail` draws one thumbnail, if you build your own controls.

## Options

`ThumbnailTrack.load`:

| Name | Type | Default | Meaning |
|---|---|---|---|
| `url` (positional) | `Uri` | required | Where the track is |
| `fetch` | `Future<String> Function(Uri)?` | HTTP GET | Returns the text of the track. The default throws a `ClientException` on a status other than 2xx |

`SeekThumbnail`:

| Name | Type | Default | Meaning |
|---|---|---|---|
| `thumbnail` | `ThumbnailCue` | required | What to draw, from `ThumbnailTrack.at` |
| `width` | `double` | `240` | Width in logical pixels |
| `imageProvider` | `ImageProvider Function(Uri)?` | `NetworkImage` | Loads the image. Return providers that compare equal for the same URL, so that a sheet is fetched once |
