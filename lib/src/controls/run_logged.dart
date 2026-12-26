import 'dart:async';

import 'package:flutter/foundation.dart';

/// Runs an app or player call without letting it fail the app: a disposed or
/// failed controller would otherwise raise an uncaught async error.
///
/// A failure is logged as [what]. Not part of the public API.
void runLogged(String what, FutureOr<void> Function() call) {
  unawaited(
    // Not catchError: with a call that returns a Future<bool> it would have to
    // return a bool.
    Future<void>.sync(call).then<void>(
      (_) {},
      onError: (Object e) => debugPrint('TvPlayerControls: $what failed: $e'),
    ),
  );
}
