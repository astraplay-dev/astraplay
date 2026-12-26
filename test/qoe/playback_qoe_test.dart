import 'package:astraplay/astraplay.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';

base class FakeSource extends QoeSource with ChangeNotifier {
  @override
  bool isPlaying = false;
  @override
  bool isBuffering = false;
  @override
  Duration position = Duration.zero;
  @override
  Duration duration = const Duration(minutes: 10);
  @override
  String? errorDescription;
  @override
  bool get hasError => errorDescription != null;
  @override
  bool isInitialized = true;
  @override
  bool isCompleted = false;
  @override
  QoeRendition? rendition;

  bool get listened => hasListeners;

  void set({
    bool? playing,
    bool? buffering,
    Duration? position,
    bool? completed,
  }) {
    isPlaying = playing ?? isPlaying;
    isBuffering = buffering ?? isBuffering;
    this.position = position ?? this.position;
    isCompleted = completed ?? isCompleted;
    notifyListeners();
  }
}

Duration ms(int v) => Duration(milliseconds: v);
Duration s(int v) => Duration(seconds: v);

/// A tracker on a fake source, driven by fake time.
class Rig {
  Rig(this.async) {
    qoe = PlaybackQoe(source, clock: () => epoch.add(async.elapsed + skew));
    qoe.events.listen(events.add);
  }

  static final DateTime epoch = DateTime.utc(2026);

  final FakeAsync async;

  /// Added to the clock, as a TV clock correction would.
  Duration skew = Duration.zero;
  final FakeSource source = FakeSource();
  final List<QoeEvent> events = <QoeEvent>[];
  late final PlaybackQoe qoe;

  QoeSummary get summary => qoe.summary;

  List<T> of<T extends QoeEvent>() {
    async.flushMicrotasks();
    return events.whereType<T>().toList();
  }

  List<Type> get types {
    async.flushMicrotasks();
    return <Type>[for (final e in events) e.runtimeType];
  }

  void wait(Duration time) => async.elapse(time);

  /// Plays for [time], reporting the position every 250 ms.
  void play(Duration time) {
    source.set(playing: true, buffering: false);
    for (var done = Duration.zero; done < time; done += ms(250)) {
      wait(ms(250));
      source.set(position: source.position + ms(250));
    }
  }

  /// Starts the tracker and plays 250 ms, so startup is over.
  void begin() {
    qoe.start();
    play(ms(250));
  }

  void stall(Duration time) {
    source.set(buffering: true);
    wait(time);
    source.set(buffering: false);
  }
}

void qoeTest(String name, void Function(Rig rig) body) {
  test(name, () => fakeAsync((async) => body(Rig(async))));
}

void main() {
  group('startup', () {
    qoeTest('ends when playing, not buffering and the position moved', (r) {
      r.qoe.start();
      r.source.set(buffering: true);
      r.wait(s(1));
      r.source.set(playing: true);
      r.wait(s(1));
      // Position moves but it still buffers.
      r.source.set(position: ms(100));
      expect(r.types, isEmpty);
      // Not buffering, but the position has not moved since start.
      r.source.set(position: Duration.zero);
      r.source.set(buffering: false);
      expect(r.types, isEmpty);
      r.wait(ms(100));
      r.source.set(position: ms(100));

      final started = r.of<QoeStarted>().single;
      expect(started.startupTime, ms(2100));
      expect(started.position, ms(100));
      expect(started.at, Rig.epoch.add(ms(2100)));
      expect(r.summary.startupTime, ms(2100));
      // Buffering during startup is not a rebuffer.
      expect(r.summary.rebufferCount, 0);
      expect(r.types, <Type>[QoeStarted]);
    });

    qoeTest('does not end on the jump to a resume point', (r) {
      r.qoe.start();
      r.source.set(playing: true);
      r.wait(ms(100));
      r.source.set(position: s(60));
      expect(r.types, isEmpty);
      r.wait(ms(100));
      r.source.set(position: s(60) + ms(100));
      expect(r.of<QoeStarted>().single.startupTime, ms(200));
    });

    qoeTest('does not end on a seek made while paused', (r) {
      r.qoe.start();
      r.source.set(position: s(60));
      r.source.set(playing: true);
      expect(r.types, isEmpty);
    });

    qoeTest('nothing is tracked before start', (r) {
      r.play(s(2));
      r.stall(s(1));
      expect(r.types, isEmpty);
      expect(r.summary.startupTime, isNull);
      expect(r.summary.watchTime, Duration.zero);
    });
  });

  group('watch time and rebuffers', () {
    qoeTest('an empty summary has a ratio of 0', (r) {
      r.qoe.start();
      expect(r.summary.startupTime, isNull);
      expect(r.summary.rebufferCount, 0);
      expect(r.summary.rebufferTime, Duration.zero);
      expect(r.summary.seekRebufferCount, 0);
      expect(r.summary.seekRebufferTime, Duration.zero);
      expect(r.summary.watchTime, Duration.zero);
      expect(r.summary.rebufferRatio, 0);
    });

    qoeTest('a stall is one rebuffer and is in the ratio', (r) {
      r.begin();
      r.play(s(9));
      r.stall(s(1));
      r.play(Duration.zero);

      expect(r.of<QoeRebufferStarted>().single.causedBySeek, isFalse);
      final ended = r.of<QoeRebufferEnded>().single;
      expect(ended.duration, s(1));
      expect(ended.causedBySeek, isFalse);
      expect(r.summary.rebufferCount, 1);
      expect(r.summary.rebufferTime, s(1));
      expect(r.summary.watchTime, s(9));
      expect(r.summary.rebufferRatio, closeTo(0.1, 1e-9));
    });

    qoeTest('a pause is not watch time', (r) {
      r.begin();
      r.play(s(2));
      r.source.set(playing: false);
      r.wait(s(30));
      expect(r.summary.watchTime, s(2));
      r.play(s(1));
      expect(r.summary.watchTime, s(3));
    });

    qoeTest('a summary read mid-play includes the running interval', (r) {
      r.begin();
      r.wait(s(3));
      expect(r.summary.watchTime, s(3));
      r.source.set(buffering: true);
      r.wait(s(1));
      expect(r.summary.watchTime, s(3));
      expect(r.summary.rebufferCount, 1);
      expect(r.summary.rebufferTime, s(1));
      expect(r.summary.rebufferRatio, closeTo(0.25, 1e-9));
    });

    qoeTest('counts a stall when the player also reports not playing', (r) {
      // ExoPlayer: buffering first, then isPlaying false; the reverse after.
      r.begin();
      r.source.set(buffering: true);
      r.source.set(playing: false);
      r.wait(s(3));
      r.source.set(buffering: false);
      r.source.set(playing: true);
      expect(r.of<QoeRebufferEnded>().single.duration, s(3));
      expect(r.summary.rebufferCount, 1);
    });

    qoeTest('a pause in the first second of a stall closes it', (r) {
      r.begin();
      r.source.set(buffering: true);
      r.wait(ms(500));
      r.source.set(playing: false);
      r.wait(s(60));
      r.source.set(buffering: false);
      expect(r.of<QoeRebufferEnded>().single.duration, ms(500));
      expect(r.summary.rebufferTime, ms(500));
    });

    qoeTest('a "not playing" that comes with the buffering is no pause', (r) {
      r.begin();
      r.source.set(buffering: true);
      r.wait(ms(200));
      r.source.set(playing: false);
      r.wait(s(3));
      r.source.set(buffering: false);
      expect(r.of<QoeRebufferEnded>().single.duration, ms(3200));
    });

    qoeTest('buffering while paused is not a rebuffer', (r) {
      r.begin();
      r.source.set(playing: false);
      r.wait(s(5));
      r.stall(s(2));
      expect(r.types, <Type>[QoeStarted]);
    });

    qoeTest('pausing during a stall closes the rebuffer', (r) {
      r.begin();
      r.source.set(buffering: true);
      r.wait(s(2));
      r.source.set(playing: false);
      r.wait(s(60));
      r.source.set(position: r.source.position);
      expect(r.of<QoeRebufferEnded>().single.duration, s(2));
      expect(r.of<QoeRebufferStarted>(), hasLength(1));
      expect(r.summary.rebufferTime, s(2));
    });

    qoeTest('repeated notifications with no change emit nothing', (r) {
      r.begin();
      r.source.set();
      r.source.set();
      r.source.set(buffering: true);
      r.source.set();
      r.source.set(buffering: true);
      r.source.set(buffering: false);
      r.source.set();
      expect(r.types, <Type>[QoeStarted, QoeRebufferStarted, QoeRebufferEnded]);
    });
  });

  group('seeks', () {
    void expectSeekStall(Rig r) {
      final ended = r.of<QoeRebufferEnded>().single;
      expect(ended.causedBySeek, isTrue);
      expect(r.summary.rebufferCount, 0);
      expect(r.summary.rebufferTime, Duration.zero);
      expect(r.summary.seekRebufferCount, 1);
      expect(r.summary.seekRebufferTime, ended.duration);
      expect(r.summary.rebufferRatio, 0);
    }

    qoeTest('a stall after a seek forward is flagged', (r) {
      r.begin();
      r.source.set(position: s(30));
      r.source.set(buffering: true);
      r.wait(s(2));
      // Mid-stall, it is in the seek totals only.
      expect(r.summary.rebufferCount, 0);
      expect(r.summary.rebufferTime, Duration.zero);
      expect(r.summary.seekRebufferCount, 1);
      expect(r.summary.seekRebufferTime, s(2));
      r.source.set(buffering: false);
      expect(r.of<QoeRebufferStarted>().single.causedBySeek, isTrue);
      expectSeekStall(r);
    });

    qoeTest('a stall after a seek backwards is flagged', (r) {
      r.begin();
      r.play(s(20));
      r.source.set(position: s(19));
      r.stall(s(2));
      expectSeekStall(r);
    });

    qoeTest('a seek made after a long pause is flagged', (r) {
      r.begin();
      r.source.set(playing: false);
      r.wait(s(60));
      r.source.set(position: s(30));
      r.source.set(playing: true);
      r.stall(s(2));
      expectSeekStall(r);
    });

    qoeTest('buffering reported before the new position is flagged', (r) {
      r.begin();
      r.source.set(buffering: true);
      r.wait(ms(200));
      r.source.set(position: s(30));
      r.wait(s(2));
      r.source.set(buffering: false);
      expectSeekStall(r);
    });

    qoeTest('a late position never lowers a count', (r) {
      r.begin();
      r.source.set(buffering: true);
      r.wait(ms(999));
      // It may still turn out to be a seek.
      expect(r.summary.rebufferCount, 0);
      expect(r.summary.rebufferTime, Duration.zero);
      expect(r.summary.seekRebufferCount, 0);
      r.source.set(position: s(30));
      expect(r.summary.rebufferCount, 0);
      expect(r.summary.seekRebufferCount, 1);
      r.source.set(buffering: false);
      expectSeekStall(r);
    });

    qoeTest('a count that shows stays, with a later position or mark', (r) {
      r.begin();
      r.source.set(buffering: true);
      r.wait(s(1));
      expect(r.summary.rebufferCount, 1);
      expect(r.summary.rebufferTime, s(1));
      r.source.set(position: s(30));
      expect(r.summary.rebufferCount, 1);
      r.qoe.markSeek();
      expect(r.summary.rebufferCount, 1);
      expect(r.summary.rebufferTime, s(1));
    });

    qoeTest('a stall shorter than a second counts when it ends', (r) {
      r.begin();
      r.stall(ms(300));
      expect(r.summary.rebufferCount, 1);
      expect(r.summary.rebufferTime, ms(300));
    });

    qoeTest('a seek long after a stall began does not excuse it', (r) {
      r.begin();
      r.source.set(buffering: true);
      r.wait(s(5));
      r.source.set(position: s(30));
      r.wait(s(1));
      r.source.set(buffering: false);
      expect(r.of<QoeRebufferEnded>().single.causedBySeek, isFalse);
      expect(r.summary.rebufferTime, s(6));
    });

    qoeTest('a jump up to elapsed time plus 1 s is not a seek', (r) {
      r.begin();
      r.wait(ms(500));
      r.source.set(position: r.source.position + ms(1500));
      r.stall(s(1));
      expect(r.of<QoeRebufferEnded>().single.causedBySeek, isFalse);
    });

    qoeTest('a jump past elapsed time plus 1 s is a seek', (r) {
      r.begin();
      r.wait(ms(500));
      r.source.set(position: r.source.position + ms(1501));
      r.stall(s(1));
      expect(r.of<QoeRebufferEnded>().single.causedBySeek, isTrue);
    });

    qoeTest('a stall long after a seek is an ordinary rebuffer', (r) {
      r.begin();
      r.source.set(position: s(30));
      r.play(s(5));
      r.stall(s(1));
      expect(r.of<QoeRebufferEnded>().single.causedBySeek, isFalse);
      expect(r.summary.rebufferTime, s(1));
    });
  });

  group('markSeek', () {
    qoeTest('flags a stall that comes late, with a later position', (r) {
      r.begin();
      r.qoe.markSeek();
      r.play(s(3)); // still from the old place
      r.source.set(buffering: true);
      r.wait(s(5));
      expect(r.summary.rebufferCount, 0);
      expect(r.summary.seekRebufferCount, 1);
      r.source.set(buffering: false);
      r.source.set(position: s(60));
      expect(r.of<QoeRebufferStarted>().single.causedBySeek, isTrue);
      expect(r.of<QoeRebufferEnded>().single.causedBySeek, isTrue);
      expect(r.summary.seekRebufferTime, s(5));
      expect(r.summary.rebufferTime, Duration.zero);
    });

    qoeTest('flags a stall long after the jump, before playback', (r) {
      r.begin();
      r.qoe.markSeek();
      r.source.set(position: s(60));
      r.wait(s(3));
      r.stall(s(2));
      r.wait(s(3));
      r.stall(s(2)); // the position has not moved yet
      expect(r.summary.rebufferCount, 0);
      expect(r.summary.seekRebufferCount, 2);
    });

    qoeTest('ends when playback goes on', (r) {
      r.begin();
      r.qoe.markSeek();
      r.source.set(position: s(60));
      r.stall(s(2));
      r.play(s(3));
      r.stall(s(1));
      expect(r.summary.seekRebufferTime, s(2));
      expect(r.summary.rebufferCount, 1);
      expect(r.summary.rebufferTime, s(1));
    });

    qoeTest('of a seek too short to see ends after 10 s of playback', (r) {
      r.begin();
      r.qoe.markSeek();
      r.play(s(11));
      r.stall(s(1));
      expect(r.summary.seekRebufferCount, 0);
      expect(r.summary.rebufferCount, 1);
    });

    qoeTest('splits a rebuffer that was already long', (r) {
      r.begin();
      r.source.set(buffering: true);
      r.wait(s(5));
      r.qoe.markSeek();
      r.wait(s(2));
      r.source.set(buffering: false, position: s(60));
      expect(r.summary.rebufferCount, 1);
      expect(r.summary.rebufferTime, s(5));
      expect(r.summary.seekRebufferCount, 1);
      expect(r.summary.seekRebufferTime, s(2));
      expect(r.of<QoeRebufferEnded>().map((e) => e.causedBySeek), <bool>[
        false,
        true,
      ]);
    });

    qoeTest('takes over a rebuffer that has just begun', (r) {
      r.begin();
      r.source.set(buffering: true);
      r.wait(ms(500));
      r.qoe.markSeek();
      r.wait(s(2));
      r.source.set(buffering: false);
      expect(r.summary.rebufferCount, 0);
      expect(r.summary.seekRebufferTime, ms(2500));
    });

    qoeTest('while paused counts for the stall after play', (r) {
      r.begin();
      r.source.set(playing: false);
      r.qoe.markSeek();
      r.source.set(position: s(60));
      r.wait(s(60));
      r.source.set(playing: true);
      r.wait(s(2));
      r.stall(s(1));
      expect(r.summary.seekRebufferCount, 1);
      expect(r.summary.rebufferCount, 0);
    });

    qoeTest('does nothing before start and after dispose', (r) {
      r.qoe.markSeek();
      r.begin();
      r.play(s(2));
      r.stall(s(1));
      expect(r.summary.rebufferCount, 1);
      r.qoe.dispose();
      r.qoe.markSeek();
      expect(r.summary.rebufferCount, 1);
    });
  });

  group('end of playback', () {
    /// The values VideoPlayerController goes through at the end.
    void complete(Rig r) {
      final end = r.source.duration;
      r.source.set(playing: false);
      r.source.set(completed: true);
      // A position request that was already on its way.
      r.source.set(position: end - ms(100), completed: false);
      r.source.set(position: end, completed: true);
    }

    qoeTest('sends QoeEnded once, with the summary', (r) {
      r.source.duration = s(3);
      r.begin();
      r.play(s(2));
      complete(r);
      r.wait(s(10));
      r.source.set();

      final ended = r.of<QoeEnded>().single;
      expect(ended.summary.watchTime, s(2));
      expect(ended.summary.startupTime, ms(250));
      expect(r.summary.watchTime, s(2));
      expect(r.types, <Type>[QoeStarted, QoeEnded]);
    });

    qoeTest('closes an open rebuffer before QoeEnded', (r) {
      r.begin();
      r.source.set(buffering: true);
      r.wait(ms(500));
      r.source.set(completed: true);
      expect(r.types, <Type>[
        QoeStarted,
        QoeRebufferStarted,
        QoeRebufferEnded,
        QoeEnded,
      ]);
      final summary = r.of<QoeEnded>().single.summary;
      expect(summary.rebufferCount, 1);
      expect(summary.rebufferTime, ms(500));
      // Nothing more counts after the end.
      r.wait(s(5));
      r.source.set(buffering: false);
      r.source.set(buffering: true);
      expect(r.summary.rebufferCount, 1);
      expect(r.summary.rebufferTime, ms(500));
    });

    qoeTest('a replay keeps the counters and can end again', (r) {
      r.source.duration = s(3);
      r.begin();
      r.play(s(2));
      complete(r);
      r.wait(s(10));
      // play() at the end seeks to zero, then plays.
      r.source.set(position: Duration.zero, completed: false);
      r.play(s(2));
      r.stall(s(1));
      r.play(s(1));
      expect(r.summary.watchTime, s(5));
      expect(r.summary.rebufferCount, 1);
      complete(r);

      expect(r.of<QoeEnded>(), hasLength(2));
      expect(r.of<QoeEnded>().last.summary.watchTime, s(5));
      expect(r.of<QoeStarted>(), hasLength(1));
    });

    qoeTest('ignores completion when the duration is unknown', (r) {
      r.source.duration = Duration.zero;
      r.begin();
      r.source.set(completed: true);
      r.play(s(1));
      expect(r.types, <Type>[QoeStarted]);
      expect(r.summary.watchTime, s(1));
    });

    qoeTest('does not end a video that never started', (r) {
      r.qoe.start();
      r.source.set(position: r.source.duration, completed: true);
      expect(r.types, isEmpty);
    });
  });

  group('errors', () {
    qoeTest('sends one QoeError for each error', (r) {
      r.begin();
      r.play(s(1));
      // VideoPlayerController resets its value on an error.
      r.source.errorDescription = 'network';
      r.source.set(playing: false, buffering: false, position: Duration.zero);
      r.source.set();

      final error = r.of<QoeError>().single;
      expect(error.description, 'network');
      expect(error.position, s(1) + ms(250));
      r.wait(s(5));
      expect(r.summary.watchTime, s(1));

      r.source.errorDescription = 'decode';
      r.source.set();
      expect(r.of<QoeError>(), hasLength(2));
      r.source.errorDescription = null;
      r.source.set();
      r.source.errorDescription = 'decode';
      r.source.set();
      expect(r.of<QoeError>(), hasLength(3));
    });

    qoeTest('closes an open rebuffer before QoeError', (r) {
      r.begin();
      r.source.set(buffering: true);
      r.wait(s(2));
      r.source.errorDescription = 'network';
      r.source.set();
      r.wait(s(5));
      expect(r.types, <Type>[
        QoeStarted,
        QoeRebufferStarted,
        QoeRebufferEnded,
        QoeError,
      ]);
      expect(r.summary.rebufferTime, s(2));
    });

    qoeTest('start on a failed source sends its error once', (r) {
      r.source.errorDescription = 'not found';
      r.qoe.start();
      expect(r.of<QoeError>().single.description, 'not found');
      r.source.set();
      expect(r.of<QoeError>(), hasLength(1));
    });

    qoeTest('an error during startup leaves the startup time empty', (r) {
      r.qoe.start();
      r.source.errorDescription = 'not found';
      r.source.set();
      expect(r.types, <Type>[QoeError]);
      expect(r.summary.startupTime, isNull);
    });
  });

  group('clock', () {
    qoeTest('a clock set back never gives a negative time', (r) {
      r.begin();
      r.play(s(2));
      r.wait(ms(250));
      r.skew = const Duration(hours: -1);
      // The step back counts as no time, and the tick is not a seek.
      r.source.set(position: r.source.position + ms(250));
      expect(r.summary.watchTime, s(2));
      r.play(s(1));
      expect(r.summary.watchTime, s(3));
      r.stall(s(1));
      expect(r.of<QoeRebufferEnded>().single.causedBySeek, isFalse);

      r.source.set(buffering: true);
      r.skew = const Duration(hours: -2);
      expect(r.summary.rebufferTime, s(1));
      r.source.set(buffering: false);
      expect(r.of<QoeRebufferEnded>().last.duration, Duration.zero);
      expect(r.summary.rebufferRatio, inInclusiveRange(0, 1));
      expect(r.summary.rebufferRatio, closeTo(0.25, 1e-9));
    });

    qoeTest('a clock set back during startup is not negative', (r) {
      r.qoe.start();
      r.source.set(playing: true);
      r.wait(ms(250));
      r.skew = const Duration(hours: -1);
      r.source.set(position: ms(250));
      expect(r.summary.startupTime, Duration.zero);
    });

    qoeTest('event times are the clock readings', (r) {
      r.skew = const Duration(hours: -1);
      r.begin();
      expect(
        r.of<QoeStarted>().single.at,
        Rig.epoch.add(ms(250) - const Duration(hours: 1)),
      );
    });

    test('the default clock starts at the present time', () async {
      final source = FakeSource()..errorDescription = 'x';
      final qoe = PlaybackQoe(source);
      final event = qoe.events.first;
      qoe.start();
      expect((await event).at.difference(DateTime.now()).abs(), lessThan(s(5)));
      qoe.dispose();
    });
  });

  group('rendition', () {
    const low = QoeRendition(640, 360, 800000);
    const high = QoeRendition(1920, 1080, 5000000);

    qoeTest('sends a change from one rendition to another', (r) {
      r.qoe.start();
      r.source.set();
      r.source.rendition = low;
      r.source.set();
      expect(r.types, isEmpty);
      r.source.rendition = const QoeRendition(640, 360, 800000);
      r.source.set();
      r.source.rendition = null;
      r.source.set();
      expect(r.types, isEmpty);
      r.source.rendition = high;
      r.source.set();
      r.source.set();

      final change = r.of<QoeRenditionChanged>().single;
      expect(change.from, low);
      expect(change.to, high);
    });

    test('compares by value', () {
      expect(low, const QoeRendition(640, 360, 800000));
      expect(low.hashCode, const QoeRendition(640, 360, 800000).hashCode);
      expect(low, isNot(const QoeRendition(640, 360)));
      expect(low, isNot(high));
    });
  });

  group('dispose', () {
    qoeTest('closes an open rebuffer and stops listening', (r) {
      var done = false;
      r.qoe.events.listen(null, onDone: () => done = true);
      r.begin();
      r.source.set(buffering: true);
      r.wait(s(2));
      r.qoe.dispose();
      r.async.flushMicrotasks();

      expect(r.of<QoeRebufferEnded>().single.duration, s(2));
      expect(done, isTrue);
      expect(r.source.listened, isFalse);
      r.wait(s(5));
      expect(r.summary.rebufferTime, s(2));
      r.qoe.dispose();
      r.qoe.start();
      expect(r.source.listened, isFalse);
    });

    qoeTest('stops the watch time', (r) {
      r.begin();
      r.wait(s(2));
      r.qoe.dispose();
      r.wait(s(5));
      expect(r.summary.watchTime, s(2));
    });

    qoeTest('a second start does not restart the startup time', (r) {
      r.qoe.start();
      r.wait(s(2));
      r.qoe.start();
      r.play(ms(250));
      expect(r.summary.startupTime, ms(2250));
    });
  });

  test('VideoControllerQoeSource reads the controller', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final controller = VideoPlayerController.networkUrl(
      Uri.parse('https://example.com/a.mp4'),
    );
    QoeRendition? current;
    final source = VideoControllerQoeSource(
      controller,
      rendition: () => current,
    );
    var calls = 0;
    void listener() => calls++;

    expect(source.isInitialized, isFalse);
    expect(source.hasError, isFalse);
    expect(source.rendition, isNull);
    expect(VideoControllerQoeSource(controller).rendition, isNull);

    source.addListener(listener);
    controller.value = const VideoPlayerValue(
      duration: Duration(minutes: 2),
      position: Duration(seconds: 5),
      isInitialized: true,
      isPlaying: true,
      isBuffering: true,
      isCompleted: true,
    );
    current = const QoeRendition(1280, 720);
    expect(calls, 1);
    expect(source.isInitialized, isTrue);
    expect(source.isPlaying, isTrue);
    expect(source.isBuffering, isTrue);
    expect(source.isCompleted, isTrue);
    expect(source.position, s(5));
    expect(source.duration, const Duration(minutes: 2));
    expect(source.rendition, const QoeRendition(1280, 720));

    controller.value = const VideoPlayerValue.erroneous('boom');
    expect(source.hasError, isTrue);
    expect(source.errorDescription, 'boom');

    source.removeListener(listener);
    controller.value = const VideoPlayerValue.uninitialized();
    expect(calls, 2);
    controller.dispose();
  });
}
