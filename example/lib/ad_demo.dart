import 'dart:async';

import 'package:astraplay/astraplay.dart';
import 'package:flutter/material.dart';

/// Two pretend ads, to try [TvAdControls]. An app would take these values from
/// its ad player.
class AdBreak extends StatefulWidget {
  const AdBreak({
    super.key,
    required this.onDone,
    required this.onBack,
    this.video,
  });

  /// Called after the last ad.
  final VoidCallback onDone;

  /// Called on Back.
  final VoidCallback onBack;

  /// The paused video. It stays in the page, under the ads.
  final Widget? video;

  @override
  State<AdBreak> createState() => _AdBreakState();
}

class _AdBreakState extends State<AdBreak> {
  static const int _ads = 2;
  static const Duration _length = Duration(seconds: 15);
  static const Duration _skipAfter = Duration(seconds: 5);
  static const Duration _step = Duration(milliseconds: 250);

  late final Timer _clock = Timer.periodic(_step, (_) => _tick());
  int _number = 1;
  Duration _position = Duration.zero;
  bool _paused = false;

  @override
  void initState() {
    super.initState();
    _clock; // starts it
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  void _tick() {
    if (_paused) return;
    setState(() => _position += _step);
    if (_position >= _length) _next();
  }

  /// Plays the next ad, or ends the break after the last one.
  void _next() {
    if (_number == _ads) {
      _clock.cancel();
      widget.onDone();
      return;
    }
    setState(() {
      _number++;
      _position = Duration.zero;
    });
  }

  Future<void> _learnMore() async {
    setState(() => _paused = true);
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('About this ad'),
        content: const Text('An app could show a QR code here.'),
        actions: <Widget>[
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    if (mounted) setState(() => _paused = false);
  }

  @override
  Widget build(BuildContext context) => TvAdControls(
    adNumber: _number,
    adCount: _ads,
    position: _position,
    duration: _length,
    skipIn: _skipAfter - _position,
    paused: _paused,
    onSkip: _next,
    onPlay: () => setState(() => _paused = false),
    onPause: () => setState(() => _paused = true),
    onLearnMore: _learnMore,
    onBack: widget.onBack,
    child: Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Center(child: widget.video),
        ColoredBox(
          color: Colors.black,
          child: Center(child: Text('Pretend ad $_number')),
        ),
      ],
    ),
  );
}
