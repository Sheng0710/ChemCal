import 'dart:async';

import 'package:flutter/services.dart';

class IncomingPayload {
  const IncomingPayload({this.text, this.error});
  factory IncomingPayload.fromMap(Object? raw) {
    final map = raw is Map ? raw : const {};
    return IncomingPayload(
      text: map['text'] as String?,
      error: map['error'] as String?,
    );
  }
  final String? text;
  final String? error;
}

/// Shared files and links delivered by Android to MainActivity.
class IncomingShares {
  IncomingShares({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('chemcal/incoming');

  final MethodChannel _channel;
  final StreamController<IncomingPayload> _controller =
      StreamController.broadcast();

  Stream<IncomingPayload> get stream => _controller.stream;

  void start() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'incoming') {
        _controller.add(IncomingPayload.fromMap(call.arguments));
      }
    });
  }

  /// The share that launched the app, if any. Returns it once.
  Future<IncomingPayload?> takeInitial() async {
    try {
      final raw = await _channel.invokeMethod<Object?>('takeInitial');
      return raw == null ? null : IncomingPayload.fromMap(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      return IncomingPayload(
        error: 'The shared formula could not be read (${e.message ?? e.code}).',
      );
    }
  }
}
