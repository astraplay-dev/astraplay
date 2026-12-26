import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'player_focus.dart';

/// Every text the controls, the menu, the overlays and the ad controls bring
/// themselves, on the screen, in tooltips and for screen readers. English
/// unless you pass your own to `TvPlayerControls.labels` and
/// `TvAdControls.labels`.
@immutable
class TvPlayerLabels {
  /// Replaces the English texts that are given.
  const TvPlayerLabels({
    this.rewind = 'Rewind',
    this.forward = 'Forward',
    this.play = 'Play',
    this.pause = 'Pause',
    this.settings = 'Settings',
    this.closeSettings = 'Close settings',
    this.playNow = 'Play now',
    this.cancel = 'Cancel',
    this.progress = 'Progress',
    this.ad = 'Ad',
    this.adOf = 'Ad {number} of {count}',
    this.adTimeLeft = 'Time left {time}',
    this.skipAdIn = 'Skip in {seconds}',
    this.skipAd = 'Skip ad',
    this.learnMore = 'Learn more',
    this.loading = 'Loading',
  });

  /// The rewind button.
  final String rewind;

  /// The forward button.
  final String forward;

  /// The play button, while paused.
  final String play;

  /// The pause button, while playing.
  final String pause;

  /// The button that opens the menu.
  final String settings;

  /// The area beside the menu, which closes it.
  final String closeSettings;

  /// The next-up countdown.
  final String playNow;

  /// The cross on the next-up countdown.
  final String cancel;

  /// The progress bar.
  final String progress;

  /// An ad on its own.
  final String ad;

  /// One ad of several. `{number}` and `{count}` are filled in.
  final String adOf;

  /// The time left of an ad, for screen readers. `{time}` is filled in, such as
  /// "00:15".
  final String adTimeLeft;

  /// The time until an ad can be skipped. `{seconds}` is filled in.
  final String skipAdIn;

  /// The button that skips an ad.
  final String skipAd;

  /// The button to know more about what an ad shows.
  final String learnMore;

  /// The spinner while an ad loads, for screen readers.
  final String loading;

  List<String> get _all => <String>[
    rewind,
    forward,
    play,
    pause,
    settings,
    closeSettings,
    playNow,
    cancel,
    progress,
    ad,
    adOf,
    adTimeLeft,
    skipAdIn,
    skipAd,
    learnMore,
    loading,
  ];

  @override
  bool operator ==(Object other) =>
      other is TvPlayerLabels && listEquals(other._all, _all);

  @override
  int get hashCode => Object.hashAll(_all);

  /// The labels of the controls around [context], or the English ones outside
  /// them.
  static TvPlayerLabels of(BuildContext context) =>
      PlayerFocusScope.maybeOf(context)?.labels ?? const TvPlayerLabels();
}
