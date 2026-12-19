import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/share_codec.dart';

/// App-wide safety net, installed once in main(). Each screen still handles
/// its own failures; this only catches what slips past them, so one fault
/// shows a message where it happened and the rest of the app keeps working.
void installErrorHandlers() {
  final presentError = FlutterError.onError;
  FlutterError.onError = (details) {
    // Still logged (and still red in debug builds, where it helps).
    presentError?.call(details);
  };
  // An error in a background task (a share, a database write nobody
  // awaited) is logged instead of being treated as fatal.
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Uncaught error: $error\n$stack');
    return true;
  };
  if (!kDebugMode) ErrorWidget.builder = friendlyErrorWidget;
}

/// Replaces the grey (release) or red (debug) box Flutter shows where a
/// widget failed to build. It may sit anywhere in the tree, even outside a
/// MaterialApp, so it brings its own text direction and colours.
Widget friendlyErrorWidget(FlutterErrorDetails details) => const Directionality(
  textDirection: TextDirection.ltr,
  child: ColoredBox(
    color: Color(0xFF1E2329),
    child: Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Something went wrong showing this part. Go back and try again; '
          'the rest of ChemCal still works.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFFE8EBEF), fontSize: 16),
        ),
      ),
    ),
  ),
);

/// A sentence for the user about [error]: our own errors carry readable
/// messages; anything else gets a generic line instead of a stack trace.
String describeError(Object error) => switch (error) {
  ChemCalError(:final message) => message,
  ShareFormatException(:final message) => message,
  _ => 'Please try again.',
};

/// Runs [action] (a share, a save, a delete) and, if it fails, says so in a
/// snack bar starting with [failure], instead of failing silently.
/// Returns whether it succeeded.
Future<bool> runGuarded(
  BuildContext context,
  Future<void> Function() action, {
  required String failure,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await action();
    return true;
  } on Object catch (error, stack) {
    debugPrint('$failure: $error\n$stack');
    messenger?.showSnackBar(
      SnackBar(content: Text('$failure. ${describeError(error)}')),
    );
    return false;
  }
}
