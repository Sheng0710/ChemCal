// Untrusted input from other phones: every failure must become a readable
// ShareFormatException, never an uncaught error that leaves the user with
// nothing on screen.
import 'dart:convert';
import 'dart:io' show gzip;

import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/core/share_codec.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

const doc = FormulaDoc(
  id: 's',
  name: 'Doubling',
  expression: 'y = 2 * x',
  variables: [
    VariableDoc(symbol: 'y', unit: '1'),
    VariableDoc(symbol: 'x', unit: '1'),
  ],
);

/// A file with a *valid* checksum over an arbitrary payload, as an attacker
/// (or a buggy third-party tool) could produce.
String forged(Object? payload) => jsonEncode({
  'schema': 1,
  'kind': 'formula',
  'exportedAt': '2026-11-09T00:00:00.000Z',
  'appVersion': '1.0.0',
  'payload': payload,
  'checksum': 'sha256:${sha256.convert(utf8.encode(jsonEncode(payload)))}',
});

Map<String, Object?> payloadWith(void Function(Map<String, Object?>) change) {
  final p = Map<String, Object?>.of(doc.toJson());
  change(p);
  return p;
}

Matcher get readable => throwsA(isA<ShareFormatException>());

void main() {
  test('a non-finite number is refused readably', () {
    final text = encodeShareFile(doc)
        .replaceFirst('"default": null', '"default": 1e400');
    expect(() => decodeShared(text), readable);
  });

  test('wrongly typed fields are refused readably', () {
    for (final change in <void Function(Map<String, Object?>)>[
      (p) => p['category'] = 5,
      (p) => p['description'] = [1],
      (p) => p['catalogueVersion'] = 'x',
      (p) => p['catalogueId'] = 3,
      (p) => (p['variables']! as List)[0] = {
        'symbol': 'y',
        'unit': '1',
        'name': 7,
      },
    ]) {
      expect(() => decodeShared(forged(payloadWith(change))), readable);
    }
  });

  test('a wrongly typed envelope field is refused readably', () {
    final json = jsonDecode(encodeShareFile(doc)) as Map<String, Object?>;
    json['exportedAt'] = 5;
    expect(() => decodeShared(jsonEncode(json)), readable);
  });

  test('extremely deep nesting is refused readably, not a stack overflow', () {
    final deep = '${'[' * 60000}${']' * 60000}';
    final text =
        '{"schema":1,"kind":"formula","payload":{"x":$deep},"checksum":"sha256:0"}';
    expect(() => decodeShared(text), readable);
    final link =
        'chemcal://i/${base64Url.encode(gzip.encode(utf8.encode(text))).replaceAll('=', '')}';
    expect(link.length, lessThan(16 * 1024));
    expect(() => decodeShared(link), readable);
  });

  test('a payload that is not an object is refused readably', () {
    expect(() => decodeShared(forged([1, 2, 3])), readable);
    expect(() => decodeShared(forged('text')), readable);
  });

  test('the message relies on the link alone, with no file to tap', () {
    final m = shareMessage(doc, encodeShareLink(doc));
    expect(m, isNot(contains('attached')));
    expect(m, contains('offers the download'));
  });
}
