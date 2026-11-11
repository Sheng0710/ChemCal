import 'package:flutter/material.dart';

import '../../core/share_codec.dart';
import 'import_screen.dart';
import 'incoming_shares.dart';

/// Turns any incoming text (file contents, link, chat message) into the
/// import preview, or its error page.
/// Picks a file with [Sharer.pickFileText] and opens its import preview,
/// or the error page if it cannot be read.
Future<void> importFromFile(
  BuildContext context,
  Future<String?> Function() pick,
) async {
  final navigator = Navigator.of(context);
  Widget? screen;
  try {
    final text = await pick();
    if (text == null) return;
    screen = ImportScreen(shared: decodeShared(text));
  } on ShareFormatException catch (e) {
    screen = ImportScreen.error(e.message);
  } on Object {
    // A provider that fails mid-read, a revoked permission: still tell the
    // user something rather than doing nothing.
    screen = const ImportScreen.error('The file could not be read.');
  }
  await navigator.push(MaterialPageRoute<void>(builder: (_) => screen!));
}

class ImportCoordinator {
  ImportCoordinator(this.navigator);
  final GlobalKey<NavigatorState> navigator;

  Future<void> handle(IncomingPayload payload) async {
    final nav = navigator.currentState;
    if (nav == null) return;
    Widget screen;
    if (payload.error != null) {
      screen = ImportScreen.error(payload.error!);
    } else {
      try {
        screen = ImportScreen(shared: decodeShared(payload.text ?? ''));
      } on ShareFormatException catch (e) {
        screen = ImportScreen.error(e.message);
      }
    }
    await nav.push(MaterialPageRoute<void>(builder: (_) => screen));
  }
}
