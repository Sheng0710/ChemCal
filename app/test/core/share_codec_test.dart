import 'dart:convert';

import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/core/share_codec.dart';
import 'package:flutter_test/flutter_test.dart';

const doc = FormulaDoc(
  id: 'sender-id',
  name: 'Reynolds number',
  category: 'Fluids',
  expression: 'Re = rho * v * D / mu',
  variables: [
    VariableDoc(symbol: 'Re', unit: '1'),
    VariableDoc(
      symbol: 'rho',
      name: 'Density',
      unit: 'kg/m3',
      defaultValue: 998,
    ),
    VariableDoc(symbol: 'v', unit: 'm/s'),
    VariableDoc(symbol: 'D', unit: 'm'),
    VariableDoc(symbol: 'mu', unit: 'Pa*s'),
  ],
);
final when = DateTime.utc(2026, 11, 9, 12);

Matcher failsWith(String text) => throwsA(
  isA<ShareFormatException>().having(
    (e) => e.message,
    'message',
    contains(text),
  ),
);

void main() {
  test('file round-trip keeps the formula', () {
    final back = decodeShared(encodeShareFile(doc, now: when));
    expect(back.doc, doc);
    expect(back.exportedAt, when);
    expect(back.appVersion, appVersion);
  });

  test('the file carries the spec fields', () {
    final json =
        jsonDecode(encodeShareFile(doc, now: when)) as Map<String, Object?>;
    expect(
      json.keys,
      containsAll([
        'schema',
        'kind',
        'exportedAt',
        'appVersion',
        'payload',
        'checksum',
      ]),
    );
    expect(json['kind'], 'formula');
    expect(json['checksum'], startsWith('sha256:'));
  });

  test('link round-trip keeps the formula and is chat-sized', () {
    final link = encodeShareLink(doc, now: when);
    expect(link, startsWith('https://unknown051007.github.io/chemcal/i/#'));
    expect(link.length, lessThan(1200));
    expect(link, isNot(contains('=')));
    expect(decodeShared(link).doc, doc);
  });

  test('the formula rides in the fragment, never the path', () {
    final uri = Uri.parse(encodeShareLink(doc, now: when));
    expect(uri.path, '/chemcal/i/');
    expect(uri.fragment, isNotEmpty);
  });

  test('older chemcal:// links still import', () {
    final web = encodeShareLink(doc, now: when);
    final data = web.substring(web.indexOf('#') + 1);
    expect(decodeShared('chemcal://i/$data').doc, doc);
  });

  test('a web link followed by punctuation in a chat still imports', () {
    final link = encodeShareLink(doc, now: when);
    expect(decodeShared('see $link.').doc, doc);
    expect(decodeShared('($link)').doc, doc);
  });

  test('a link is found inside a whole chat message', () {
    final message = shareMessage(doc, encodeShareLink(doc, now: when));
    expect(decodeShared('Forwarded:\n$message\nthanks!').doc, doc);
  });

  test('an edited payload is caught by the checksum', () {
    final json =
        jsonDecode(encodeShareFile(doc, now: when)) as Map<String, Object?>;
    (json['payload']! as Map<String, Object?>)['expression'] =
        'Re = rho * v * D';
    expect(() => decodeShared(jsonEncode(json)), failsWith('damaged'));
  });

  test('a file from a newer app is refused clearly', () {
    final json =
        jsonDecode(encodeShareFile(doc, now: when)) as Map<String, Object?>;
    json['schema'] = 99;
    expect(() => decodeShared(jsonEncode(json)), failsWith('newer'));
  });

  test('something that is not a formula is refused clearly', () {
    expect(
      () => decodeShared('%PDF-1.7 binary junk'),
      failsWith('not a ChemCal formula'),
    );
    expect(
      () => decodeShared('{"hello": 1}'),
      failsWith('not a ChemCal formula'),
    );
    expect(() => decodeShared(''), failsWith('not a ChemCal formula'));
  });

  test('a truncated link is refused', () {
    final link = encodeShareLink(doc, now: when);
    expect(
      () => decodeShared(link.substring(0, link.length - 20)),
      failsWith('damaged'),
    );
  });

  test('an oversized input is refused before parsing', () {
    expect(
      () => decodeShared('x' * (maxShareBytes + 1)),
      failsWith('too large'),
    );
  });

  test('a formula the engine rejects is refused with the reason', () {
    const bad = FormulaDoc(
      id: 'b',
      name: 'Bad',
      expression: 'y = a * b',
      variables: [
        VariableDoc(symbol: 'y', unit: 'kg'),
        VariableDoc(symbol: 'a', unit: 'm'),
        VariableDoc(symbol: 'b', unit: 'm'),
      ],
    );
    expect(
      () => decodeShared(encodeShareFile(bad, now: when)),
      failsWith('dimension'),
    );
  });

  test('the message leads with the tappable link', () {
    final link = encodeShareLink(doc, now: when);
    final m = shareMessage(doc, link);
    expect(m, contains('Reynolds number'));
    expect(m, contains(link));
    expect(m, contains('Tap the link'));
    expect(m, isNot(contains('long-press')));
  });

  test('file names are safe', () {
    expect(safeFileName('Re / Pr: ratio?'), 'Re _ Pr_ ratio_');
    expect(safeFileName('   '), 'formula');
  });
}
