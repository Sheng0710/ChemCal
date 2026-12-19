import 'dart:convert';
import 'dart:io' show gzip;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'formula_doc.dart';

const String chemcalMimeType = 'application/vnd.chemcal+json';

/// Written into shared files. Must match `version:` in pubspec.yaml; a test
/// fails if they drift apart, so bump both together.
const String appVersion = '0.1.0';
const int shareSchemaVersion = 1;

/// Largest input accepted, file or text. A formula is a few hundred bytes.
const int maxShareBytes = 256 * 1024;

/// Largest link payload accepted before decompression, bounding a gzip bomb.
const int _maxLinkData = 16 * 1024;

/// The ChemCal web page. It hosts the download and, under /i/, the page a
/// shared link opens when the app is not installed. Android opens links here
/// straight in the app once it has verified /.well-known/assetlinks.json.
const String shareSite = 'https://unknown051007.github.io/chemcal';

/// The formula rides after the '#', so it never reaches the web server and
/// one static page can serve every link.
const String _webLinkPrefix = '$shareSite/i/#';

/// Matches a web link or an older chemcal:// link, anywhere in a message.
final RegExp _link = RegExp(
  r'(?:chemcal://i/|https://unknown051007\.github\.io/chemcal/i/#)([A-Za-z0-9_-]+)',
  caseSensitive: false,
);

class ShareFormatException implements Exception {
  const ShareFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

@immutable
class SharedFormula {
  const SharedFormula({
    required this.doc,
    required this.exportedAt,
    required this.appVersion,
  });
  final FormulaDoc doc;
  final DateTime exportedAt;
  final String appVersion;
}

String _checksum(Object? payload) =>
    'sha256:${sha256.convert(utf8.encode(jsonEncode(payload)))}';

Map<String, Object?> _envelope(FormulaDoc doc, DateTime now) {
  final payload = doc.toJson();
  return {
    'schema': shareSchemaVersion,
    'kind': 'formula',
    'exportedAt': now.toUtc().toIso8601String(),
    'appVersion': appVersion,
    'payload': payload,
    'checksum': _checksum(payload),
  };
}

String encodeShareFile(FormulaDoc doc, {DateTime? now}) =>
    const JsonEncoder.withIndent('  ')
        .convert(_envelope(doc, now ?? DateTime.now()));

String encodeShareLink(FormulaDoc doc, {DateTime? now}) {
  final bytes = gzip.encode(
    utf8.encode(jsonEncode(_envelope(doc, now ?? DateTime.now()))),
  );
  return '$_webLinkPrefix${base64Url.encode(bytes).replaceAll('=', '')}';
}

/// Decodes a shared formula from file JSON, a link, or any text containing
/// a link (WhatsApp shares the whole message). Throws
/// [ShareFormatException] with a message fit for the user.
SharedFormula decodeShared(String text) {
  try {
    return _decode(text);
  } on ShareFormatException {
    rethrow;
  } on Object {
    // Anything else (a stack overflow from absurd nesting, a value JSON
    // cannot re-encode, a type that slipped past a check) is still a file
    // the user cannot use. Say so instead of failing silently.
    throw const ShareFormatException(
      'This formula is damaged and cannot be read. Ask the sender to share it again.',
    );
  }
}

SharedFormula _decode(String text) {
  if (text.length > maxShareBytes) {
    throw const ShareFormatException(
      'This file is too large to be a ChemCal formula.',
    );
  }
  final trimmed = text.trim();
  if (trimmed.startsWith('{')) return _decodeFile(trimmed);
  final match = _link.firstMatch(trimmed);
  if (match != null) return _decodeLink(match.group(1)!);
  throw const ShareFormatException(
    'This is not a ChemCal formula file or link.',
  );
}

SharedFormula _decodeLink(String data) {
  if (data.length > _maxLinkData) {
    throw const ShareFormatException(
      'This link is too large to be a ChemCal formula.',
    );
  }
  final String json;
  try {
    final padded = data.padRight((data.length + 3) ~/ 4 * 4, '=');
    final bytes = gzip.decode(base64Url.decode(padded));
    if (bytes.length > maxShareBytes) {
      throw const ShareFormatException(
        'This link is too large to be a ChemCal formula.',
      );
    }
    json = utf8.decode(bytes);
  } on ShareFormatException {
    rethrow;
  } on Object {
    throw const ShareFormatException(
      'This link is damaged or incomplete. Ask the sender to share it again.',
    );
  }
  return _decodeFile(json);
}

SharedFormula _decodeFile(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw const ShareFormatException(
      'This file is damaged and cannot be read. Ask the sender to share it again.',
    );
  }
  if (json is! Map<String, Object?> ||
      json['kind'] != 'formula' ||
      json['payload'] is! Map) {
    throw const ShareFormatException(
      'This is not a ChemCal formula file or link.',
    );
  }
  final schema = json['schema'];
  if (schema is! int) {
    throw const ShareFormatException(
      'This is not a ChemCal formula file or link.',
    );
  }
  if (schema > shareSchemaVersion) {
    throw const ShareFormatException(
      'This formula was made by a newer version of ChemCal. Update the app to open it.',
    );
  }
  final payload = json['payload']! as Map<String, Object?>;
  if (json['checksum'] != _checksum(payload)) {
    throw const ShareFormatException(
      'This formula is damaged or was edited after it was shared. Ask the sender to share it again.',
    );
  }
  final FormulaDoc doc;
  try {
    doc = FormulaDoc.fromJson(payload);
  } on FormatException catch (e) {
    throw ShareFormatException('This formula cannot be read: ${e.message}.');
  }
  try {
    doc.toEngine();
  } on ChemCalError catch (e) {
    throw ShareFormatException(
      'This formula has a problem and cannot be added: ${e.message}.',
    );
  }
  final exportedAt = json['exportedAt'];
  final version = json['appVersion'];
  if (exportedAt is! String || version is! String) {
    throw const ShareFormatException(
      'This formula is damaged and cannot be read. Ask the sender to share it again.',
    );
  }
  return SharedFormula(
    doc: doc,
    exportedAt: DateTime.tryParse(exportedAt)?.toUtc() ?? DateTime.utc(1970),
    appVersion: version,
  );
}

/// The link is a normal web address, so chat apps make it tappable. It
/// opens ChemCal if installed, or a page offering the download. The attached
/// file stays as a fallback for apps that strip links.
String shareMessage(FormulaDoc doc, String link) => [
  'ChemCal formula: ${doc.name}',
  doc.expression,
  '',
  'Tap the link to add it to ChemCal:',
  link,
  '',
  'No ChemCal yet? The link offers the download.',
  'Or open the attached .chemcal file with ChemCal.',
].join('\n');

String safeFileName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '_').trim();
  return cleaned.isEmpty ? 'formula' : cleaned;
}
