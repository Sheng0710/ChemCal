# ChemCal Share & Import Implementation Plan (Plan 4a)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let a user send one of their formulas by WhatsApp, Gmail or any share target as a `.chemcal` file and a `chemcal://` link. The recipient taps either and lands on a preview that adds the formula with one tap.

**Architecture:** A pure-Dart codec encodes a `FormulaDoc` into the spec's versioned, checksummed JSON file and into a gzip+base64url link. It decodes and validates anything it receives. Android delivers incoming files and links to `MainActivity`. A small Kotlin method channel reads the content there and hands the text to Dart, which opens an import preview. Sending uses `share_plus` with a temporary `.chemcal` file. The in-app Import button uses `file_picker`.

**Tech Stack:** Flutter, Kotlin (one activity), `crypto`, `share_plus` 13, `file_picker` 13, `path_provider`.

**Spec:** `docs/superpowers/specs/2026-11-09-chemcal-design.md` §6. **Decided with the user (2026-11-09):** a received formula is **previewed, then added with one tap**, never added silently. A name clash offers keep both, replace, or rename.

## Global Constraints

- Still **no `INTERNET` permission**; no server. A recipient without ChemCal sees Android's own "can't open" message (spec §6). The shared message says ChemCal is needed to open it.
- File format exactly per spec §6: `schema`, `kind`, `exportedAt`, `appVersion`, `payload`, `checksum` (`sha256:` over the compact JSON of `payload`).
- Link: `chemcal://i/<base64url(gzip(compact file JSON))>`, padding stripped.
- Incoming content is untrusted. Cap the input at 256 KB, and the link data at 16 KB before decompression (which bounds a gzip bomb). Validate the checksum, the schema, the kind, the `FormulaDoc` fields, and finally `toEngine()`.
- An imported formula always gets a **new id**. The sender's id means nothing on this phone.
- Three ways in (spec §6): `ACTION_VIEW` on a file or link, `ACTION_SEND` (a file or text containing a link), and the in-app Import button.

## Review Focus

1. **A rotated phone or recreated activity** must not show the import preview a second time. (Task 3)
2. **WhatsApp's shared text** carries the whole message, so the link must be found inside the surrounding text. (Task 1)
3. **Tampered, truncated or future-version files** get a clear message, never a crash or a half-imported formula. (Task 1)
4. **A name clash** must never overwrite silently. Replace is an explicit choice. (Tasks 2, 4)
5. **ChemCal listed for unrelated files** (`application/octet-stream`): opening one shows "not a ChemCal formula". (Tasks 1, 4)

---

## Task 1: Share codec

**Files:** Create `app/lib/core/share_codec.dart`; Test `app/test/core/share_codec_test.dart`

**Interfaces — Produces:**
- `const chemcalMimeType = 'application/vnd.chemcal+json'`, `const appVersion = '1.0.0'`, `const maxShareBytes = 256 * 1024`
- `class ShareFormatException implements Exception { final String message; }`
- `class SharedFormula({required FormulaDoc doc, required DateTime exportedAt, required String appVersion})`
- `String encodeShareFile(FormulaDoc doc, {DateTime? now})`: pretty JSON
- `String encodeShareLink(FormulaDoc doc, {DateTime? now})`: `chemcal://i/...`
- `SharedFormula decodeShared(String text)`: accepts file JSON, a bare link, or any text containing a link
- `String shareMessage(FormulaDoc doc, String link)`, `String safeFileName(String name)`

- [ ] **Step 1: Write the failing test**

```dart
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
    VariableDoc(symbol: 'rho', name: 'Density', unit: 'kg/m3', defaultValue: 998),
    VariableDoc(symbol: 'v', unit: 'm/s'),
    VariableDoc(symbol: 'D', unit: 'm'),
    VariableDoc(symbol: 'mu', unit: 'Pa*s'),
  ],
);
final when = DateTime.utc(2026, 11, 9, 12);

Matcher failsWith(String text) => throwsA(isA<ShareFormatException>()
    .having((e) => e.message, 'message', contains(text)));

void main() {
  test('file round-trip keeps the formula', () {
    final back = decodeShared(encodeShareFile(doc, now: when));
    expect(back.doc, doc);
    expect(back.exportedAt, when);
    expect(back.appVersion, appVersion);
  });

  test('the file carries the spec fields', () {
    final json = jsonDecode(encodeShareFile(doc, now: when)) as Map<String, Object?>;
    expect(json.keys, containsAll(['schema', 'kind', 'exportedAt', 'appVersion', 'payload', 'checksum']));
    expect(json['kind'], 'formula');
    expect(json['checksum'], startsWith('sha256:'));
  });

  test('link round-trip keeps the formula and is chat-sized', () {
    final link = encodeShareLink(doc, now: when);
    expect(link, startsWith('chemcal://i/'));
    expect(link.length, lessThan(1200));
    expect(link, isNot(contains('=')));
    expect(decodeShared(link).doc, doc);
  });

  test('a link is found inside a whole chat message', () {
    final message = shareMessage(doc, encodeShareLink(doc, now: when));
    expect(decodeShared('Forwarded:\n$message\nthanks!').doc, doc);
  });

  test('an edited payload is caught by the checksum', () {
    final json = jsonDecode(encodeShareFile(doc, now: when)) as Map<String, Object?>;
    (json['payload']! as Map<String, Object?>)['expression'] = 'Re = rho * v * D';
    expect(() => decodeShared(jsonEncode(json)), failsWith('damaged'));
  });

  test('a file from a newer app is refused clearly', () {
    final json = jsonDecode(encodeShareFile(doc, now: when)) as Map<String, Object?>;
    json['schema'] = 99;
    expect(() => decodeShared(jsonEncode(json)), failsWith('newer'));
  });

  test('something that is not a formula is refused clearly', () {
    expect(() => decodeShared('%PDF-1.7 binary junk'), failsWith('not a ChemCal formula'));
    expect(() => decodeShared('{"hello": 1}'), failsWith('not a ChemCal formula'));
    expect(() => decodeShared(''), failsWith('not a ChemCal formula'));
  });

  test('a truncated link is refused', () {
    final link = encodeShareLink(doc, now: when);
    expect(() => decodeShared(link.substring(0, link.length - 20)), failsWith('damaged'));
  });

  test('an oversized input is refused before parsing', () {
    expect(() => decodeShared('x' * (maxShareBytes + 1)), failsWith('too large'));
  });

  test('a formula the engine rejects is refused with the reason', () {
    const bad = FormulaDoc(id: 'b', name: 'Bad', expression: 'y = a * b',
        variables: [VariableDoc(symbol: 'y', unit: 'kg'), VariableDoc(symbol: 'a', unit: 'm'),
          VariableDoc(symbol: 'b', unit: 'm')]);
    expect(() => decodeShared(encodeShareFile(bad, now: when)), failsWith('dimension'));
  });

  test('the message tells a recipient they need ChemCal', () {
    final m = shareMessage(doc, 'chemcal://i/abc');
    expect(m, contains('Reynolds number'));
    expect(m, contains('chemcal://i/abc'));
    expect(m, contains('ChemCal app'));
  });

  test('file names are safe', () {
    expect(safeFileName('Re / Pr: ratio?'), 'Re _ Pr_ ratio_');
    expect(safeFileName('   '), 'formula');
  });
}
```

- [ ] **Step 2: Run it to make sure it fails.** `cd app && flutter pub add crypto && flutter test test/core/share_codec_test.dart --timeout 60s`. Expected: FAIL, `share_codec.dart` not found.

- [ ] **Step 3: Implement**

```dart
import 'dart:convert';
import 'dart:io' show gzip;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'formula_doc.dart';

const String chemcalMimeType = 'application/vnd.chemcal+json';
const String appVersion = '1.0.0';
const int shareSchemaVersion = 1;

/// Largest input accepted, file or text. A formula is a few hundred bytes.
const int maxShareBytes = 256 * 1024;

/// Largest link payload accepted before decompression, bounding a gzip bomb.
const int _maxLinkData = 16 * 1024;

final RegExp _link = RegExp(r'chemcal://i/([A-Za-z0-9_-]+)');

class ShareFormatException implements Exception {
  const ShareFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

@immutable
class SharedFormula {
  const SharedFormula({required this.doc, required this.exportedAt, required this.appVersion});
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
    const JsonEncoder.withIndent('  ').convert(_envelope(doc, now ?? DateTime.now()));

String encodeShareLink(FormulaDoc doc, {DateTime? now}) {
  final bytes = gzip.encode(utf8.encode(jsonEncode(_envelope(doc, now ?? DateTime.now()))));
  return 'chemcal://i/${base64Url.encode(bytes).replaceAll('=', '')}';
}

/// Decodes a shared formula from file JSON, a link, or any text containing
/// a link (WhatsApp shares the whole message). Throws
/// [ShareFormatException] with a message fit for the user.
SharedFormula decodeShared(String text) {
  if (text.length > maxShareBytes) {
    throw const ShareFormatException('This file is too large to be a ChemCal formula.');
  }
  final trimmed = text.trim();
  if (trimmed.startsWith('{')) return _decodeFile(trimmed);
  final match = _link.firstMatch(trimmed);
  if (match != null) return _decodeLink(match.group(1)!);
  throw const ShareFormatException('This is not a ChemCal formula file or link.');
}

SharedFormula _decodeLink(String data) {
  if (data.length > _maxLinkData) {
    throw const ShareFormatException('This link is too large to be a ChemCal formula.');
  }
  final String json;
  try {
    final padded = data.padRight((data.length + 3) ~/ 4 * 4, '=');
    final bytes = gzip.decode(base64Url.decode(padded));
    if (bytes.length > maxShareBytes) {
      throw const ShareFormatException('This link is too large to be a ChemCal formula.');
    }
    json = utf8.decode(bytes);
  } on ShareFormatException {
    rethrow;
  } on Object {
    throw const ShareFormatException(
        'This link is damaged or incomplete. Ask the sender to share it again.');
  }
  return _decodeFile(json);
}

SharedFormula _decodeFile(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw const ShareFormatException(
        'This file is damaged and cannot be read. Ask the sender to share it again.');
  }
  if (json is! Map<String, Object?> || json['kind'] != 'formula' || json['payload'] is! Map) {
    throw const ShareFormatException('This is not a ChemCal formula file or link.');
  }
  final schema = json['schema'];
  if (schema is! int) {
    throw const ShareFormatException('This is not a ChemCal formula file or link.');
  }
  if (schema > shareSchemaVersion) {
    throw const ShareFormatException(
        'This formula was made by a newer version of ChemCal. Update the app to open it.');
  }
  final payload = json['payload']! as Map<String, Object?>;
  if (json['checksum'] != _checksum(payload)) {
    throw const ShareFormatException(
        'This formula is damaged or was edited after it was shared. Ask the sender to share it again.');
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
    throw ShareFormatException('This formula has a problem and cannot be added: ${e.message}.');
  }
  return SharedFormula(
    doc: doc,
    exportedAt: DateTime.tryParse(json['exportedAt'] as String? ?? '')?.toUtc() ?? DateTime.utc(1970),
    appVersion: json['appVersion'] as String? ?? 'unknown',
  );
}

String shareMessage(FormulaDoc doc, String link) => [
      'ChemCal formula: ${doc.name}',
      doc.expression,
      '',
      'Open the attached .chemcal file, or tap this link, with the ChemCal app:',
      link,
      '',
      "No ChemCal app? Install it first; your phone can't open this without it.",
    ].join('\n');

String safeFileName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '_').trim();
  return cleaned.isEmpty ? 'formula' : cleaned;
}
```

- [ ] **Step 4: Run the tests and analyzer.** Expected: PASS, no issues. Commit `feat(app): add share file and link codec`.

---

## Task 2: Import service (name clashes, new ids)

**Files:** Create `app/lib/features/share/import_service.dart`; Test `app/test/features/import_service_test.dart`

**Interfaces — Produces:** `enum ClashChoice { keepBoth, replace, rename }`; `class ImportService(FormulaRepository formulas)` with `Future<FormulaEntry?> clashFor(FormulaDoc doc)` (same name, case-insensitive, valid rows only) and `Future<FormulaDoc> add(FormulaDoc incoming, {ClashChoice choice = ClashChoice.keepBoth, String? newName})`.

- [ ] **Step 1: Write the failing test**

```dart
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/features/share/import_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_services.dart';

FormulaDoc doc(String id, String name, [String expr = 'y = 2 * x']) => FormulaDoc(
      id: id, name: name, expression: expr,
      variables: const [VariableDoc(symbol: 'y', unit: '1'), VariableDoc(symbol: 'x', unit: '1')]);

void main() {
  test('a new formula is added with a fresh id', () async {
    final s = memoryServices();
    final added = await ImportService(s.formulas).add(doc('sender', 'Doubling'));
    expect(added.id, isNot('sender'));
    expect((await s.formulas.watchAll().first).single.doc.name, 'Doubling');
    await s.database.close();
  });

  test('a clash is detected by name, ignoring case', () async {
    final s = memoryServices();
    await s.formulas.save(doc('mine', 'Doubling'));
    final service = ImportService(s.formulas);
    expect((await service.clashFor(doc('x', 'DOUBLING')))!.doc.id, 'mine');
    expect(await service.clashFor(doc('x', 'Tripling')), isNull);
    await s.database.close();
  });

  test('keep both saves a numbered copy and leaves mine alone', () async {
    final s = memoryServices();
    await s.formulas.save(doc('mine', 'Doubling'));
    final service = ImportService(s.formulas);
    await service.add(doc('a', 'Doubling', 'y = 3 * x'));
    await service.add(doc('b', 'Doubling', 'y = 4 * x'));
    final names = (await s.formulas.watchAll().first).map((e) => e.doc.name).toList();
    expect(names, ['Doubling', 'Doubling (2)', 'Doubling (3)']);
    expect((await s.formulas.byId('mine'))!.doc.expression, 'y = 2 * x');
    await s.database.close();
  });

  test('replace overwrites mine only when chosen', () async {
    final s = memoryServices();
    await s.formulas.save(doc('mine', 'Doubling'));
    await ImportService(s.formulas).add(doc('a', 'Doubling', 'y = 3 * x'), choice: ClashChoice.replace);
    final all = await s.formulas.watchAll().first;
    expect(all, hasLength(1));
    expect(all.single.doc.id, 'mine');
    expect(all.single.doc.expression, 'y = 3 * x');
    await s.database.close();
  });

  test('rename saves under the new name and requires one', () async {
    final s = memoryServices();
    await s.formulas.save(doc('mine', 'Doubling'));
    final service = ImportService(s.formulas);
    await service.add(doc('a', 'Doubling'), choice: ClashChoice.rename, newName: 'Their doubling');
    expect((await s.formulas.watchAll().first).map((e) => e.doc.name), contains('Their doubling'));
    await expectLater(service.add(doc('b', 'Doubling'), choice: ClashChoice.rename, newName: '  '),
        throwsArgumentError);
    await s.database.close();
  });
}
```

- [ ] **Step 2: RED.** Expected: FAIL, file not found.

- [ ] **Step 3: Implement**

```dart
import '../../core/formula_doc.dart';
import '../../data/formula_repository.dart';

enum ClashChoice { keepBoth, replace, rename }

/// Adds a received formula to the workspace. Always under a new id, unless
/// the user explicitly chose to replace their own formula of the same name.
class ImportService {
  ImportService(this.formulas);
  final FormulaRepository formulas;

  Future<FormulaEntry?> clashFor(FormulaDoc doc) async {
    final name = doc.name.trim().toLowerCase();
    for (final e in await formulas.watchAll().first) {
      if (!e.isBroken && e.doc.name.trim().toLowerCase() == name) return e;
    }
    return null;
  }

  Future<FormulaDoc> add(FormulaDoc incoming,
      {ClashChoice choice = ClashChoice.keepBoth, String? newName}) async {
    final existing = await clashFor(incoming);
    late final FormulaDoc toSave;
    if (existing == null) {
      toSave = incoming.copyWith(id: newId());
    } else {
      switch (choice) {
        case ClashChoice.replace:
          toSave = incoming.copyWith(id: existing.doc.id);
        case ClashChoice.rename:
          final name = newName?.trim() ?? '';
          if (name.isEmpty) throw ArgumentError('a new name is required');
          toSave = incoming.copyWith(id: newId(), name: name);
        case ClashChoice.keepBoth:
          toSave = incoming.copyWith(id: newId(), name: await _numbered(incoming.name));
      }
    }
    await formulas.save(toSave);
    return toSave;
  }

  Future<String> _numbered(String name) async {
    final taken = {
      for (final e in await formulas.watchAll().first)
        if (!e.isBroken) e.doc.name.trim().toLowerCase(),
    };
    for (var n = 2;; n++) {
      final candidate = '${name.trim()} ($n)';
      if (!taken.contains(candidate.toLowerCase())) return candidate;
    }
  }
}
```

- [ ] **Step 4: GREEN and commit** `feat(app): add import service with explicit clash handling`.

---

## Task 3: Android intake and coordinator

**Files:** Modify `app/android/app/src/main/AndroidManifest.xml`, `app/android/app/src/main/kotlin/com/chemcal/chemcal/MainActivity.kt`, `app/lib/app_scope.dart`, `app/lib/app.dart`; Create `app/lib/features/share/incoming_shares.dart`, `app/lib/features/share/import_coordinator.dart`; Test `app/test/features/incoming_test.dart`

**Interfaces — Produces:**
- `class IncomingPayload({String? text, String? error})`
- `class IncomingShares({MethodChannel? channel})` with `void start()`, `Future<IncomingPayload?> takeInitial()`, `Stream<IncomingPayload> get stream`
- `class ImportCoordinator(GlobalKey<NavigatorState> navigator)` with `Future<void> handle(IncomingPayload payload)`, which pushes `ImportScreen`
- `AppServices` gains `incoming` (default: a real `IncomingShares`) and `sharer` (Task 5).
- `ChemCalApp` becomes stateful. It owns a `navigatorKey`, takes the initial payload after the first frame, and listens for later ones.

**This task owns Review Focus 1.** Kotlin reads the launching intent only when `savedInstanceState == null`.

- [ ] **Step 1: Intent filters** inside `<activity android:name=".MainActivity">`, after the launcher filter:

```xml
<intent-filter>
    <action android:name="android.intent.action.VIEW"/>
    <category android:name="android.intent.category.DEFAULT"/>
    <category android:name="android.intent.category.BROWSABLE"/>
    <data android:scheme="chemcal" android:host="i"/>
</intent-filter>
<intent-filter>
    <action android:name="android.intent.action.VIEW"/>
    <category android:name="android.intent.category.DEFAULT"/>
    <data android:scheme="content"/>
    <data android:scheme="file"/>
    <data android:mimeType="application/vnd.chemcal+json"/>
    <data android:mimeType="application/octet-stream"/>
    <data android:mimeType="application/json"/>
</intent-filter>
<intent-filter>
    <action android:name="android.intent.action.SEND"/>
    <category android:name="android.intent.category.DEFAULT"/>
    <data android:mimeType="text/plain"/>
    <data android:mimeType="application/vnd.chemcal+json"/>
    <data android:mimeType="application/octet-stream"/>
    <data android:mimeType="application/json"/>
</intent-filter>
```

`application/octet-stream` is needed because Gmail and WhatsApp usually deliver unknown files with that type. As a result, ChemCal appears in "Open with" for other unknown files too; opening one shows "not a ChemCal formula" (Review Focus 5).

- [ ] **Step 2: `MainActivity.kt`**

```kotlin
package com.chemcal.chemcal

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/// Hands shared ChemCal files and links to Dart. Reading happens here
/// because a content:// Uri from Gmail or WhatsApp can only be opened by the
/// receiving activity's ContentResolver.
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pending: Map<String, String>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Only a fresh launch carries a new share; a recreated activity
        // (rotation, dark-mode change) must not import the same file again.
        if (savedInstanceState == null) pending = readIncoming(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "takeInitial") {
                    result.success(pending)
                    pending = null
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        readIncoming(intent)?.let { channel?.invokeMethod("incoming", it) }
    }

    private fun readIncoming(intent: Intent?): Map<String, String>? {
        if (intent == null) return null
        return try {
            when (intent.action) {
                Intent.ACTION_VIEW -> {
                    val uri = intent.data ?: return null
                    if (uri.scheme == "chemcal") mapOf("text" to uri.toString())
                    else mapOf("text" to readText(uri))
                }
                Intent.ACTION_SEND -> {
                    val stream = streamExtra(intent)
                    val text = intent.getStringExtra(Intent.EXTRA_TEXT)
                    when {
                        stream != null -> mapOf("text" to readText(stream))
                        text != null -> mapOf("text" to text)
                        else -> null
                    }
                }
                else -> null
            }
        } catch (e: TooLarge) {
            mapOf("error" to "This file is too large to be a ChemCal formula.")
        } catch (e: Exception) {
            mapOf("error" to "The shared file could not be read.")
        }
    }

    @Suppress("DEPRECATION")
    private fun streamExtra(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        else intent.getParcelableExtra(Intent.EXTRA_STREAM)

    private fun readText(uri: Uri): String {
        val input = contentResolver.openInputStream(uri) ?: throw IllegalStateException("no stream")
        input.use {
            val out = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            while (true) {
                val n = it.read(buffer)
                if (n < 0) break
                out.write(buffer, 0, n)
                if (out.size() > MAX_BYTES) throw TooLarge()
            }
            return out.toString(Charsets.UTF_8.name())
        }
    }

    private class TooLarge : Exception()

    companion object {
        const val CHANNEL = "chemcal/incoming"
        const val MAX_BYTES = 256 * 1024
    }
}
```

- [ ] **Step 3: Write the failing Dart test** (`app/test/features/incoming_test.dart`). It mocks the channel to return an initial link, pumps `ChemCalApp`, and expects the import preview's title `Add shared formula?`. It then simulates an `incoming` call carrying an error payload and expects the error screen text `could not be read`.

```dart
import 'package:chemcal/app.dart';
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/core/share_codec.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_services.dart';

const channel = MethodChannel('chemcal/incoming');
const doc = FormulaDoc(id: 's', name: 'Doubling', expression: 'y = 2 * x',
    variables: [VariableDoc(symbol: 'y', unit: '1'), VariableDoc(symbol: 'x', unit: '1')]);

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a link that launched the app opens the import preview', (tester) async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final link = encodeShareLink(doc);
    messenger.setMockMethodCallHandler(channel, (call) async =>
        call.method == 'takeInitial' ? {'text': 'Look: $link'} : null);
    final services = memoryServices();
    await tester.pumpWidget(ChemCalApp(services: services));
    await settle(tester);
    expect(find.text('Add shared formula?'), findsOneWidget);
    expect(find.text('Doubling'), findsWidgets);

    // A later share while the app is open.
    await messenger.handlePlatformMessage('chemcal/incoming',
        const StandardMethodCodec().encodeMethodCall(
            const MethodCall('incoming', {'error': 'The shared file could not be read.'})), (_) {});
    await settle(tester);
    expect(find.textContaining('could not be read'), findsOneWidget);

    messenger.setMockMethodCallHandler(channel, null);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  });

  testWidgets('a normal launch shows the home screen', (tester) async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    final services = memoryServices();
    await tester.pumpWidget(ChemCalApp(services: services));
    await settle(tester);
    expect(find.text('No formulas yet'), findsOneWidget);
    messenger.setMockMethodCallHandler(channel, null);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  });
}
```

- [ ] **Step 4: Implement `incoming_shares.dart`**

```dart
import 'dart:async';

import 'package:flutter/services.dart';

class IncomingPayload {
  const IncomingPayload({this.text, this.error});
  factory IncomingPayload.fromMap(Object? raw) {
    final map = raw is Map ? raw : const {};
    return IncomingPayload(text: map['text'] as String?, error: map['error'] as String?);
  }
  final String? text;
  final String? error;
}

/// Shared files and links delivered by Android to MainActivity.
class IncomingShares {
  IncomingShares({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('chemcal/incoming');

  final MethodChannel _channel;
  final StreamController<IncomingPayload> _controller = StreamController.broadcast();

  Stream<IncomingPayload> get stream => _controller.stream;

  void start() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'incoming') _controller.add(IncomingPayload.fromMap(call.arguments));
    });
  }

  /// The share that launched the app, if any. Returns it once.
  Future<IncomingPayload?> takeInitial() async {
    try {
      final raw = await _channel.invokeMethod<Object?>('takeInitial');
      return raw == null ? null : IncomingPayload.fromMap(raw);
    } on MissingPluginException {
      return null;
    }
  }
}
```

- [ ] **Step 5: Implement `import_coordinator.dart`**

```dart
import 'package:flutter/material.dart';

import '../../core/share_codec.dart';
import 'import_screen.dart';
import 'incoming_shares.dart';

/// Turns any incoming text (file contents, link, chat message) into the
/// import preview, or its error page.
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
```

- [ ] **Step 6: Wire `AppServices` and `ChemCalApp`.** In `AppServices`, add the optional constructor parameters `IncomingShares? incoming, Sharer? sharer`, stored as `final IncomingShares incoming;` and `final Sharer sharer;`. The defaults are `IncomingShares()` and `SystemSharer()` from Task 5; until then, create a stub `Sharer` interface in `features/share/sharer.dart`. Make `ChemCalApp` stateful:

```dart
class ChemCalApp extends StatefulWidget {
  const ChemCalApp({super.key, required this.services});
  final AppServices services;
  @override
  State<ChemCalApp> createState() => _ChemCalAppState();
}

class _ChemCalAppState extends State<ChemCalApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late final ImportCoordinator _imports = ImportCoordinator(_navigator);
  StreamSubscription<IncomingPayload>? _subscription;

  @override
  void initState() {
    super.initState();
    final incoming = widget.services.incoming..start();
    _subscription = incoming.stream.listen(_imports.handle);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final initial = await incoming.takeInitial();
      if (initial != null && mounted) await _imports.handle(initial);
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
        services: widget.services,
        child: StreamBuilder<ThemeChoice>(
          stream: widget.services.settings.watchTheme(),
          initialData: ThemeChoice.dark,
          builder: (context, snapshot) => MaterialApp(
            navigatorKey: _navigator,
            title: 'ChemCal',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: themeModeFor(snapshot.data ?? ThemeChoice.dark),
            home: const FormulaListScreen(),
          ),
        ),
      );
}
```

The test passes once Task 4's `ImportScreen` exists. Implement Tasks 3 and 4 together, then run both test files.

---

## Task 4: Import preview screen

**Files:** Create `app/lib/features/share/import_screen.dart`; Test `app/test/features/import_screen_test.dart`

**Interfaces — Produces:** `ImportScreen({required SharedFormula shared})` and `ImportScreen.error(String message)`. Keys: `import-add`, `import-discard`, `clash-keepBoth`, `clash-replace`, `clash-rename`, `import-rename-field`, `import-error`.

**This task owns Review Focus 4 and 5.**

- [ ] **Step 1: Write the failing test**

```dart
import 'package:chemcal/app_scope.dart';
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/core/share_codec.dart';
import 'package:chemcal/features/share/import_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_services.dart';

const incoming = FormulaDoc(id: 'sender', name: 'Doubling', category: 'Test', expression: 'y = 2 * x',
    variables: [VariableDoc(symbol: 'y', name: 'Result', unit: 'm'), VariableDoc(symbol: 'x', unit: 'm')]);
final shared = SharedFormula(doc: incoming, exportedAt: DateTime.utc(2026, 11, 9), appVersion: '1.0.0');

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pumpAndSettle();
}

void main() {
  late AppServices services;
  Future<void> start(WidgetTester tester, Widget screen) async {
    services = memoryServices();
    await tester.pumpWidget(AppScope(services: services, child: MaterialApp(home: screen)));
    await settle(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  }

  testWidgets('shows what will be added before anything is saved', (tester) async {
    await start(tester, ImportScreen(shared: shared));
    expect(find.text('Add shared formula?'), findsOneWidget);
    expect(find.text('Doubling'), findsOneWidget);
    expect(find.text('y = 2 * x'), findsOneWidget);
    expect(find.textContaining('Result'), findsOneWidget);
    expect(await tester.runAsync(() => services.formulas.watchAll().first), isEmpty);
    await stop(tester);
  });

  testWidgets('Add saves it under a new id', (tester) async {
    await start(tester, ImportScreen(shared: shared));
    await tester.tap(find.byKey(const Key('import-add')));
    await settle(tester);
    final all = await tester.runAsync(() => services.formulas.watchAll().first);
    expect(all!.single.doc.name, 'Doubling');
    expect(all.single.doc.id, isNot('sender'));
    await stop(tester);
  });

  testWidgets('Discard saves nothing', (tester) async {
    await start(tester, ImportScreen(shared: shared));
    await tester.tap(find.byKey(const Key('import-discard')));
    await settle(tester);
    expect(await tester.runAsync(() => services.formulas.watchAll().first), isEmpty);
    await stop(tester);
  });

  testWidgets('a name clash offers the choices and defaults to keep both', (tester) async {
    services = memoryServices();
    await tester.runAsync(() => services.formulas.save(incoming.copyWith(id: 'mine', expression: 'y = 3 * x')));
    await tester.pumpWidget(AppScope(services: services, child: MaterialApp(home: ImportScreen(shared: shared))));
    await settle(tester);
    expect(find.textContaining('already have'), findsOneWidget);
    expect(find.byKey(const Key('clash-keepBoth')), findsOneWidget);
    expect(find.byKey(const Key('clash-replace')), findsOneWidget);
    expect(find.byKey(const Key('clash-rename')), findsOneWidget);
    await tester.tap(find.byKey(const Key('import-add')));
    await settle(tester);
    final names = (await tester.runAsync(() => services.formulas.watchAll().first))!.map((e) => e.doc.name);
    expect(names, containsAll(['Doubling', 'Doubling (2)']));
    await stop(tester);
  });

  testWidgets('rename needs a name before Add is enabled', (tester) async {
    services = memoryServices();
    await tester.runAsync(() => services.formulas.save(incoming.copyWith(id: 'mine')));
    await tester.pumpWidget(AppScope(services: services, child: MaterialApp(home: ImportScreen(shared: shared))));
    await settle(tester);
    await tester.tap(find.byKey(const Key('clash-rename')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('import-add'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('import-rename-field')), 'Their doubling');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('import-add')));
    await settle(tester);
    final names = (await tester.runAsync(() => services.formulas.watchAll().first))!.map((e) => e.doc.name);
    expect(names, contains('Their doubling'));
    await stop(tester);
  });

  testWidgets('an error page explains and offers only Close', (tester) async {
    await start(tester, const ImportScreen.error('This is not a ChemCal formula file or link.'));
    expect(find.byKey(const Key('import-error')), findsOneWidget);
    expect(find.textContaining('not a ChemCal formula'), findsOneWidget);
    expect(find.byKey(const Key('import-add')), findsNothing);
    await stop(tester);
  });
}
```

- [ ] **Step 2: Implement**

```dart
import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/share_codec.dart';
import '../../data/formula_repository.dart';
import 'import_service.dart';

/// Preview of a received formula: nothing is saved until the user taps Add.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key, required SharedFormula this.shared}) : error = null;
  const ImportScreen.error(String this.error, {super.key}) : shared = null;

  final SharedFormula? shared;
  final String? error;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  FormulaEntry? _clash;
  bool _checked = false;
  bool _saving = false;
  ClashChoice _choice = ClashChoice.keepBoth;
  final TextEditingController _rename = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shared = widget.shared;
    if (shared != null && !_checked) {
      _checked = true;
      ImportService(AppScope.of(context).formulas).clashFor(shared.doc).then((clash) {
        if (mounted) setState(() => _clash = clash);
      });
    }
  }

  @override
  void dispose() {
    _rename.dispose();
    super.dispose();
  }

  bool get _canAdd =>
      !_saving && (_clash == null || _choice != ClashChoice.rename || _rename.text.trim().isNotEmpty);

  Future<void> _add() async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final saved = await ImportService(AppScope.of(context).formulas)
          .add(widget.shared!.doc, choice: _choice, newName: _rename.text);
      messenger.showSnackBar(SnackBar(content: Text('Added "${saved.name}" to your formulas')));
      navigator.pop();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text('Could not add the formula: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = widget.error;
    if (error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text("Can't open this")),
        body: Padding(
          key: const Key('import-error'),
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
              const SizedBox(height: 16),
              Text(error, style: theme.textTheme.titleMedium),
              const SizedBox(height: 24),
              FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
            ],
          ),
        ),
      );
    }
    final shared = widget.shared!;
    final doc = shared.doc;
    final date = shared.exportedAt.toLocal();
    return Scaffold(
      appBar: AppBar(title: const Text('Add shared formula?')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('import-discard'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(64, 56)),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Discard'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('import-add'),
                  onPressed: _canAdd ? _add : null,
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              ),
            ],
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(doc.name, style: theme.textTheme.headlineSmall),
            if (doc.category.isNotEmpty) Text(doc.category, style: theme.textTheme.labelLarge),
            const SizedBox(height: 12),
            SelectableText(doc.expression, style: const TextStyle(fontFamily: 'monospace', fontSize: 18)),
            const SizedBox(height: 16),
            Text('Variables', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            for (final v in doc.variables)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text([
                  v.symbol,
                  if (v.name.isNotEmpty) '— ${v.name}',
                  '[${v.unit == '1' ? 'dimensionless' : v.unit}]',
                  if (v.defaultValue != null) 'default ${v.defaultValue}',
                ].join('  ')),
              ),
            const SizedBox(height: 12),
            Text('Shared from ChemCal ${shared.appVersion} on '
                '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
                style: theme.textTheme.bodySmall),
            if (_clash != null) ...[
              const SizedBox(height: 20),
              Text('You already have a formula called "${_clash!.doc.name}".',
                  style: theme.textTheme.titleMedium),
              for (final (choice, label) in [
                (ClashChoice.keepBoth, 'Keep both (adds "${doc.name} (2)")'),
                (ClashChoice.replace, 'Replace mine with this one'),
                (ClashChoice.rename, 'Add it under another name'),
              ])
                RadioListTile<ClashChoice>(
                  key: Key('clash-${choice.name}'),
                  value: choice,
                  groupValue: _choice,
                  title: Text(label),
                  onChanged: (c) => setState(() => _choice = c!),
                ),
              if (_choice == ClashChoice.rename)
                TextField(
                  key: const Key('import-rename-field'),
                  controller: _rename,
                  decoration: const InputDecoration(labelText: 'New name'),
                  onChanged: (_) => setState(() {}),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
```

If the `RadioListTile`/`groupValue` API is deprecated on Flutter 3.47 (Flutter moved radio grouping to `RadioGroup`), use the replacement the analyzer names. Keep the same keys and behaviour.

- [ ] **Step 3: GREEN for Tasks 3 and 4, then commit** `feat(app): receive shared formulas with a preview before adding`.

---

## Task 5: Sending and the Import button

**Files:** Create/complete `app/lib/features/share/sharer.dart`; Modify `calculator_screen.dart` (AppBar Share action, key `share-formula`), `formula_list_screen.dart` (menu item `Share`; AppBar Import action, key `import-file`), `app_scope.dart`; Test `app/test/features/share_actions_test.dart`

**Interfaces — Produces:** `abstract class Sharer { Future<void> shareFormula(FormulaDoc doc); Future<String?> pickFileText(); }` and `class SystemSharer implements Sharer`. Tests inject a `FakeSharer`.

- [ ] **Step 1: Write the failing test.** A `FakeSharer` records shared docs and returns preset text from `pickFileText`. The test checks that tapping `share-formula` in the calculator records that doc, and that the list menu's Share does the same. It also checks that tapping `import-file`, with the fake returning a valid file, opens `Add shared formula?`; with the fake returning `'junk'`, it opens the error page.

```dart
import 'package:chemcal/app.dart';
import 'package:chemcal/app_scope.dart';
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/core/share_codec.dart';
import 'package:chemcal/data/database.dart';
import 'package:chemcal/features/share/sharer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeSharer implements Sharer {
  final shared = <FormulaDoc>[];
  String? nextFile;
  @override
  Future<void> shareFormula(FormulaDoc doc) async => shared.add(doc);
  @override
  Future<String?> pickFileText() async => nextFile;
}

const doc = FormulaDoc(id: 'd', name: 'Doubling', expression: 'y = 2 * x',
    variables: [VariableDoc(symbol: 'y', unit: '1'), VariableDoc(symbol: 'x', unit: '1')]);

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pumpAndSettle();
}

void main() {
  late AppServices services;
  late FakeSharer sharer;

  Future<void> start(WidgetTester tester) async {
    sharer = FakeSharer();
    services = AppServices(database: AppDatabase.memory(), sharer: sharer);
    await tester.runAsync(() => services.formulas.save(doc));
    await tester.pumpWidget(ChemCalApp(services: services));
    await settle(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(services.database.close);
  }

  testWidgets('share from the calculator', (tester) async {
    await start(tester);
    await tester.tap(find.text('Doubling'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('share-formula')));
    await settle(tester);
    expect(sharer.shared.single.name, 'Doubling');
    await stop(tester);
  });

  testWidgets('share from the list menu', (tester) async {
    await start(tester);
    await tester.tap(find.byKey(const Key('menu-d')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share'));
    await settle(tester);
    expect(sharer.shared.single.id, 'd');
    await stop(tester);
  });

  testWidgets('import a picked file', (tester) async {
    await start(tester);
    sharer.nextFile = encodeShareFile(doc.copyWith(name: 'Tripling', expression: 'y = 3 * x'));
    await tester.tap(find.byKey(const Key('import-file')));
    await settle(tester);
    expect(find.text('Add shared formula?'), findsOneWidget);
    expect(find.text('Tripling'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a picked file that is not a formula explains why', (tester) async {
    await start(tester);
    sharer.nextFile = 'junk';
    await tester.tap(find.byKey(const Key('import-file')));
    await settle(tester);
    expect(find.textContaining('not a ChemCal formula'), findsOneWidget);
    await stop(tester);
  });
}
```

- [ ] **Step 2: Implement `sharer.dart`**

```dart
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/formula_doc.dart';
import '../../core/share_codec.dart';

abstract class Sharer {
  /// Opens the system share sheet with a .chemcal file and a message
  /// carrying the same formula as a link.
  Future<void> shareFormula(FormulaDoc doc);

  /// Lets the user pick a file and returns its text, or null if cancelled.
  Future<String?> pickFileText();
}

class SystemSharer implements Sharer {
  @override
  Future<void> shareFormula(FormulaDoc doc) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${safeFileName(doc.name)}.chemcal');
    await file.writeAsString(encodeShareFile(doc));
    await SharePlus.instance.share(ShareParams(
      text: shareMessage(doc, encodeShareLink(doc)),
      subject: 'ChemCal formula: ${doc.name}',
      files: [XFile(file.path, mimeType: chemcalMimeType)],
    ));
  }

  @override
  Future<String?> pickFileText() async {
    final picked = await FilePicker.pickFile(type: FileType.any);
    if (picked == null) return null;
    final length = await picked.length();
    if (length != null && length > maxShareBytes) return 'x' * (maxShareBytes + 1);
    return utf8.decode(await picked.readAsBytes(), allowMalformed: true);
  }
}
```

The `'x' * (maxShareBytes + 1)` return hands the codec an over-limit input, so the user sees the codec's "too large" message without the whole file being read. Implement this as `throw const ShareFormatException(...)` caught by the caller if that reads more clearly; the behaviour must stay the same.

- [ ] **Step 3: UI actions.**
  - In the calculator AppBar, add `IconButton(key: Key('share-formula'), tooltip: 'Share', icon: Icon(Icons.share), onPressed: () => AppScope.of(context).sharer.shareFormula(_doc))`.
  - In the list's `PopupMenuButton`, add `PopupMenuItem(value: 'share', child: Text('Share'))`, handled by `sharer.shareFormula(doc)`.
  - In the home AppBar, add `IconButton(key: Key('import-file'), tooltip: 'Import', icon: Icon(Icons.file_open_outlined))`. It calls `sharer.pickFileText()` and passes the text to an `ImportCoordinator` that uses the app's `Navigator`. Expose a function in `features/share/import_coordinator.dart` that takes `BuildContext` and pushes `ImportScreen` the same way `handle` does.

- [ ] **Step 4: Add the dependencies.** `flutter pub add share_plus file_picker`. Run all tests and the analyzer. Commit `feat(app): share formulas and import from a file`.

---

## Task 6: Device verification

- [ ] **Step 1:** Build the release APK and confirm `aapt dump permissions` still shows no INTERNET. `share_plus` and `file_picker` must not add it. If one does, remove it with `tools:node="remove"` in the main manifest.
- [ ] **Step 2:** On the emulator (headless, swiftshader):
  - `adb shell am start -a android.intent.action.VIEW -d "<link>" com.chemcal.chemcal` opens the preview.
  - `am start -a android.intent.action.SEND -t text/plain --es android.intent.extra.TEXT "<whole message>"` opens the preview.
  - A pushed `.chemcal` file opened via `ACTION_VIEW` with a `content://` URI and `--grant-read-uri-permission` opens the preview.
  - Rotate with `adb shell settings put system user_rotation 1` while the preview is open, then go back: the preview must not reappear.
  - Tap Share in the calculator: the Android share sheet appears.
  - Screenshot each step into `docs/screenshots/share-*.png`.
- [ ] **Step 3:** The WhatsApp and Gmail round trip needs two real phones and accounts, which an emulator cannot provide. Hand that step to the user with exact instructions.
- [ ] **Step 4:** Commit.
