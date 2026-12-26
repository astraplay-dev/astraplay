import 'dart:convert';
import 'dart:ui';

import 'package:http/http.dart' as http;

/// The preview picture for one stretch of a video.
class ThumbnailCue {
  /// Shows [uri], or the [region] of it, from [start] up to [end].
  const ThumbnailCue(this.start, this.end, this.uri, [this.region]);

  /// The first position this picture stands for.
  final Duration start;

  /// The position where it stops; [end] itself is not included.
  final Duration end;

  /// The image, often a sprite sheet shared by many thumbnails.
  final Uri uri;

  /// The part of the image to show, in image pixels, or null for all of it.
  final Rect? region;
}

/// Seek preview thumbnails listed in a WebVTT file.
///
/// Each cue covers a stretch of the video and names an image, optionally with
/// a region of a sprite sheet:
///
/// ```
/// WEBVTT
///
/// 00:00.000 --> 00:10.000
/// sheet.jpg#xywh=0,0,160,90
/// ```
class ThumbnailTrack {
  ThumbnailTrack._(this._cues);

  /// Reads the text of a WebVTT file. Relative image URLs resolve against
  /// [baseUrl], usually the URL of the file.
  ///
  /// Cues that cannot be read are skipped. Throws [FormatException] only when
  /// [vtt] does not start with the `WEBVTT` header.
  factory ThumbnailTrack.parse(String vtt, {required Uri baseUrl}) {
    final List<String> lines = const LineSplitter().convert(
      vtt.startsWith('\uFEFF') ? vtt.substring(1) : vtt,
    );
    if (lines.isEmpty || !_header.hasMatch(lines.first)) {
      throw const FormatException('Not a WebVTT file: no WEBVTT header');
    }
    lines.first = '';

    final List<ThumbnailCue> cues = <ThumbnailCue>[];
    final List<String> block = <String>[];
    void endBlock() {
      if (block.isNotEmpty && !_notACue.hasMatch(block.first)) {
        // A cue is a timing line, maybe after an id, then the image URL.
        for (int i = 0; i < block.length - 1; i++) {
          final ThumbnailCue? cue = _cue(block[i], block[i + 1], baseUrl);
          if (cue != null) cues.add(cue);
        }
      }
      block.clear();
    }

    for (final String line in lines) {
      line.trim().isEmpty ? endBlock() : block.add(line);
    }
    endBlock();
    // List.sort is not stable; cues starting together keep the file's order.
    final List<(int, ThumbnailCue)> order = cues.indexed.toList()
      ..sort(((int, ThumbnailCue) a, (int, ThumbnailCue) b) {
        final int byStart = a.$2.start.compareTo(b.$2.start);
        return byStart != 0 ? byStart : a.$1 - b.$1;
      });
    return ThumbnailTrack._(<ThumbnailCue>[for (final (_, cue) in order) cue]);
  }

  /// Downloads and parses the track at [url].
  ///
  /// [fetch] returns the text of the file; pass your own to add headers or a
  /// cache. By default it is an HTTP GET, which also works on the web, read as
  /// UTF-8. It throws [http.ClientException] on a status other than 2xx.
  static Future<ThumbnailTrack> load(
    Uri url, {
    Future<String> Function(Uri)? fetch,
  }) async => ThumbnailTrack.parse(await (fetch ?? _get)(url), baseUrl: url);

  static Future<String> _get(Uri url) async {
    final http.Response response = await http.get(url);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw http.ClientException('HTTP ${response.statusCode}', url);
    }
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  static final RegExp _header = RegExp(r'^WEBVTT([ \t].*)?$');
  static final RegExp _notACue = RegExp(r'^(NOTE|STYLE|REGION)([ \t].*)?$');

  // [hours:]minutes:seconds.milliseconds
  static const String _time = r'(?:(\d{1,4}):)?([0-5]\d):([0-5]\d)\.(\d{3})';

  // Cue settings may follow the end time.
  static final RegExp _timing = RegExp(
    '^\\s*$_time\\s+-->\\s+$_time(?:\\s.*)?\$',
  );

  static final RegExp _xywh = RegExp(r'^(?:pixel:)?(\d+),(\d+),(\d+),(\d+)$');

  /// The cue made of a [timing] line and its [payload], or null if either
  /// cannot be read.
  static ThumbnailCue? _cue(String timing, String payload, Uri baseUrl) {
    final RegExpMatch? times = _timing.firstMatch(timing);
    if (times == null || payload.contains('-->')) return null;
    final Duration start = _duration(times, 1);
    final Duration end = _duration(times, 5);
    final Uri? uri = Uri.tryParse(payload.trim());
    if (end <= start || uri == null) return null;

    Uri image = baseUrl.resolveUri(uri);
    Rect? region;
    if (image.fragment.startsWith('xywh=')) {
      final String value;
      try {
        value = Uri.decodeComponent(image.fragment.substring(5));
      } on FormatException {
        return null; // not UTF-8
      }
      final RegExpMatch? xywh = _xywh.firstMatch(value);
      if (xywh == null) return null;
      final List<double> n = <double>[
        for (int i = 1; i <= 4; i++) double.parse(xywh.group(i)!),
      ];
      if (n[2] == 0 || n[3] == 0) return null;
      region = Rect.fromLTWH(n[0], n[1], n[2], n[3]);
      // One URL per sheet, so it is downloaded and cached once.
      image = image.removeFragment();
    }
    return ThumbnailCue(start, end, image, region);
  }

  static Duration _duration(RegExpMatch m, int group) => Duration(
    hours: int.parse(m.group(group) ?? '0'),
    minutes: int.parse(m.group(group + 1)!),
    seconds: int.parse(m.group(group + 2)!),
    milliseconds: int.parse(m.group(group + 3)!),
  );

  final List<ThumbnailCue> _cues;

  /// The last thumbnail, or null if there are none.
  ThumbnailCue? get last => _cues.lastOrNull;

  /// The thumbnail for [position], or null if no cue covers it.
  ///
  /// Cues are expected not to overlap. If they do, only the last one to start
  /// is considered.
  ThumbnailCue? at(Duration position) {
    // Binary search for the first cue starting after position.
    int low = 0;
    int high = _cues.length;
    while (low < high) {
      final int mid = (low + high) ~/ 2;
      if (_cues[mid].start <= position) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    if (low == 0 || position >= _cues[low - 1].end) return null;
    return _cues[low - 1];
  }
}
