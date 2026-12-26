import 'dart:convert';
import 'dart:ui';

import 'package:astraplay/astraplay.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final Uri base = Uri.parse('https://cdn.example.com/v/42/thumbs.vtt');
const String sheet = 'https://cdn.example.com/v/42/sheet.jpg';

Duration ms(int n) => Duration(milliseconds: n);

/// The only cue of a track, looked up at [at].
ThumbnailCue? only(String body, {Duration at = const Duration(seconds: 1)}) =>
    ThumbnailTrack.parse('WEBVTT\n\n$body', baseUrl: base).at(at);

void main() {
  group('parse', () {
    // Name, cue text, expected URL, expected region. All cues cover 1 s.
    final table = <(String, String, String, Rect?)>[
      ('MM:SS.mmm times', '00:00.000 --> 00:05.000\nsheet.jpg', sheet, null),
      (
        'HH:MM:SS.mmm times',
        '00:00:00.000 --> 00:00:05.000\nsheet.jpg',
        sheet,
        null,
      ),
      (
        'a sprite region',
        '00:00.000 --> 00:05.000\nsheet.jpg#xywh=160,90,160,90',
        sheet,
        const Rect.fromLTWH(160, 90, 160, 90),
      ),
      (
        'a percent-encoded region',
        '00:00.000 --> 00:05.000\nsheet.jpg#xywh=160%2C90%2C160%2C90',
        sheet,
        const Rect.fromLTWH(160, 90, 160, 90),
      ),
      (
        'a region given in pixels',
        '00:00.000 --> 00:05.000\nsheet.jpg#xywh=pixel:0,90,160,90',
        sheet,
        const Rect.fromLTWH(0, 90, 160, 90),
      ),
      (
        'a root-relative URL',
        '00:00.000 --> 00:05.000\n/t/1.jpg',
        'https://cdn.example.com/t/1.jpg',
        null,
      ),
      (
        'an absolute URL with a query',
        '00:00.000 --> 00:05.000\nhttps://img.example.com/a.jpg?k=1',
        'https://img.example.com/a.jpg?k=1',
        null,
      ),
      ('a cue id', 'thumb-1\n00:00.000 --> 00:05.000\nsheet.jpg', sheet, null),
      (
        'cue settings',
        '00:00.000 --> 00:05.000 line:0 align:start\nsheet.jpg',
        sheet,
        null,
      ),
    ];
    for (final (name, body, url, region) in table) {
      test('reads $name', () {
        final ThumbnailCue thumbnail = only(body)!;
        expect(thumbnail.uri, Uri.parse(url));
        expect(thumbnail.region, region);
        expect(thumbnail.start, Duration.zero);
        expect(thumbnail.end, ms(5000));
      });
    }

    test('reads hours', () {
      final ThumbnailCue thumbnail = only(
        '01:02:03.004 --> 100:00:00.000\nsheet.jpg',
        at: const Duration(hours: 2),
      )!;
      expect(
        thumbnail.start,
        const Duration(hours: 1, minutes: 2, seconds: 3, milliseconds: 4),
      );
      expect(thumbnail.end, const Duration(hours: 100));
    });

    test('handles a BOM, CRLF, header text and NOTE, STYLE and REGION '
        'blocks', () {
      final track = ThumbnailTrack.parse(
        '\uFEFFWEBVTT - thumbnails\r\nKind: metadata\r\n\r\n'
        'NOTE\r\n00:00.000 --> 00:09.000\r\nnote.jpg\r\n\r\n'
        'STYLE\r\n::cue { color: red }\r\n\r\n'
        'REGION\r\nid:a\r\n\r\n'
        '00:00.000 --> 00:05.000\r\nsheet.jpg\r\n\r\n\r\n'
        '00:05.000 --> 00:10.000\r\nb.jpg\r\n',
        baseUrl: base,
      );
      expect(track.at(ms(1000))!.uri, Uri.parse(sheet));
      expect(track.at(ms(6000))!.uri.path, '/v/42/b.jpg');
    });

    // Name and cue text that must be skipped without losing the next cue.
    final malformed = <(String, String)>[
      ('a bad time', '00:0x.000 --> 00:05.000\nsheet.jpg'),
      ('a missing end time', '00:00.000 -->\nsheet.jpg'),
      ('seconds over 59', '00:60.000 --> 01:05.000\nsheet.jpg'),
      (
        'endless hours',
        '99999999999999999999:00:00.000 --> 00:05.000\nsheet.jpg',
      ),
      ('an end before the start', '00:05.000 --> 00:01.000\nsheet.jpg'),
      ('no payload', '00:00.000 --> 00:05.000'),
      ('a short region', '00:00.000 --> 00:05.000\nsheet.jpg#xywh=0,0,160'),
      ('an empty region', '00:00.000 --> 00:05.000\nsheet.jpg#xywh=0,0,0,90'),
      (
        'a percent region',
        '00:00.000 --> 00:05.000\nsheet.jpg#xywh=percent:0,0,50,50',
      ),
      (
        'a region that is not UTF-8',
        '00:00.000 --> 00:05.000\nsheet.jpg#xywh=%FF',
      ),
      ('a URL that does not parse', '00:00.000 --> 00:05.000\nhttp://[bad'),
      ('text that is no cue', 'just some text'),
    ];
    for (final (name, body) in malformed) {
      test('skips a cue with $name', () {
        final track = ThumbnailTrack.parse(
          'WEBVTT\n\n$body\n\n00:07.000 --> 00:09.000\nb.jpg',
          baseUrl: base,
        );
        expect(track.at(ms(1000)), isNull);
        expect(track.at(ms(8000))!.uri.path, '/v/42/b.jpg');
      });
    }

    test('throws FormatException only when the header is missing', () {
      for (final vtt in <String>[
        '',
        '00:00.000 --> 00:05.000\nsheet.jpg',
        'WEBVTTX\n',
        '\nWEBVTT\n',
      ]) {
        expect(
          () => ThumbnailTrack.parse(vtt, baseUrl: base),
          throwsFormatException,
          reason: vtt,
        );
      }
      expect(ThumbnailTrack.parse('WEBVTT', baseUrl: base).at(ms(0)), isNull);
    });
  });

  group('at', () {
    // Given out of order, with a gap from 10 s to 20 s.
    final track = ThumbnailTrack.parse(
      'WEBVTT\n\n'
      '00:20.000 --> 00:25.000\nc.jpg\n\n'
      '00:00.000 --> 00:05.000\na.jpg\n\n'
      '00:05.000 --> 00:10.000\nb.jpg\n',
      baseUrl: base,
    );
    String? name(int millis) => track.at(ms(millis))?.uri.pathSegments.last;

    test('of cues starting together, takes the last in the file', () {
      // Enough cues that an unstable sort would reorder them.
      final track = ThumbnailTrack.parse(
        <String>[
          'WEBVTT',
          for (int i = 0; i < 100; i++)
            '\n00:0${i.isEven ? 0 : 1}.000 --> 00:09.000\n$i.jpg',
        ].join('\n'),
        baseUrl: base,
      );
      expect(track.at(ms(0))!.uri.pathSegments.last, '98.jpg');
      expect(track.at(ms(1000))!.uri.pathSegments.last, '99.jpg');
    });

    test('includes a cue start and excludes its end', () {
      expect(name(0), 'a.jpg');
      expect(name(4999), 'a.jpg');
      expect(name(5000), 'b.jpg');
      expect(name(9999), 'b.jpg');
      expect(name(20000), 'c.jpg');
      expect(name(24999), 'c.jpg');
    });

    test('is null before, between and after the cues', () {
      expect(name(-1), isNull);
      expect(name(10000), isNull);
      expect(name(19999), isNull);
      expect(name(25000), isNull);
    });
  });

  group('load', () {
    const String vtt = 'WEBVTT\n\n00:00.000 --> 00:05.000\nsheet.jpg';

    test('parses what fetch returns, relative to the track URL', () async {
      final asked = <Uri>[];
      final track = await ThumbnailTrack.load(
        base,
        fetch: (Uri url) async {
          asked.add(url);
          return vtt;
        },
      );
      expect(asked, <Uri>[base]);
      expect(track.at(ms(0))!.uri, Uri.parse(sheet));
    });

    test('fetches over HTTP and reads the body as UTF-8', () async {
      final track = await http.runWithClient(
        () => ThumbnailTrack.load(base),
        () => MockClient(
          (http.Request request) async => http.Response.bytes(
            utf8.encode('WEBVTT\n\n00:00.000 --> 00:05.000\né.jpg'),
            200,
          ),
        ),
      );
      expect(track.at(ms(0))!.uri.pathSegments.last, 'é.jpg');
    });

    test('fails on an HTTP error status', () {
      expect(
        http.runWithClient(
          () => ThumbnailTrack.load(base),
          () => MockClient((_) async => http.Response(vtt, 404)),
        ),
        throwsA(isA<http.ClientException>()),
      );
    });
  });
}
