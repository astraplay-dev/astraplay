/// Player controls for Flutter TV apps, driven by a remote.
///
/// Wrap your video in [TvPlayerControls] and pass it a [TvPlaybackHandle],
/// usually a [VideoControllerHandle] around a `VideoPlayerController`.
///
/// [ThumbnailTrack] adds preview pictures while seeking.
///
/// [PlayerMenuSection]s add a settings menu, and [TvSkipButton] and
/// [TvNextUpCountdown] are overlays for skipping a part and for the next video.
///
/// [TvAdControls] takes the place of the controls while an ad plays.
///
/// [PlaybackQoe] measures startup time, rebuffers and watch time.
library;

export 'src/ads/ad_controls.dart';
export 'src/controls/playback_handle.dart';
export 'src/controls/player_labels.dart';
export 'src/controls/tv_player_controls.dart';
export 'src/menu/player_menu.dart' hide isMenuKey;
export 'src/overlays/next_up_countdown.dart';
export 'src/overlays/skip_button.dart';
export 'src/qoe/playback_qoe.dart';
export 'src/qoe/qoe_event.dart';
export 'src/qoe/qoe_source.dart';
export 'src/thumbnails/seek_thumbnail.dart';
export 'src/thumbnails/thumbnail_track.dart';
