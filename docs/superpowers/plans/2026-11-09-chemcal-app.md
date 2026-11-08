# ChemCal App Shell & Calculator Implementation Plan (Plan 2 of 4)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Tasks 6–11 continue in `2026-11-09-chemcal-app-part2.md`.

**Goal:** An installable Android app in which an engineer can write a formula, run it with units and uncertainties, solve for any variable, and save the result to history.

**Architecture:** A Flutter app in `app/` depends on `packages/chemcal_engine` by path and imports only its public barrel. Storage is Drift (SQLite). Formulas are stored as versioned JSON documents (`FormulaDoc`) so the same shape serves storage now and sharing in Plan 4. Screen logic lives in plain `ChangeNotifier` controllers that are unit-tested without widgets; widgets are thin. Repositories reach widgets through one `InheritedWidget` (`AppScope`).

**Tech Stack:** Flutter 3.47 stable, Dart 3, drift 2.35 + drift_dev + build_runner, drift_flutter, path_provider, flutter_test.

**Spec:** `docs/superpowers/specs/2026-11-09-chemcal-design.md` (§7 data, §8 UI, §10 build). Engine API reference: `packages/chemcal_engine/README.md`.

## Global Constraints

- Android only. `minSdkVersion 24`, `targetSdkVersion 36`.
- The **main** `AndroidManifest.xml` declares **no `INTERNET` permission** (spec §10). Flutter's debug/profile manifests add it for hot reload; the release merged manifest must not contain it.
- The app imports the engine only via `package:chemcal_engine/chemcal_engine.dart`.
- No state-management framework. `ChangeNotifier` + `InheritedWidget` + `StreamBuilder`.
- History stores a **snapshot** of the formula as run, never a reference (spec §7).
- Results display per GUM convention: uncertainty to 2 significant figures, value rounded to the same decimal place (spec §2, §8).
- Touch targets on calculator controls are at least 56 dp; dark theme is the default (spec §8).
- Every user-visible error message comes from `ChemCalError.message` or is written in this plan; no stack traces or `Exception:` prefixes reach the screen.

## Review Focus

1. **Decimal comma** — a phone with a European keyboard types `1,5`. With no `.` present and a single comma, it means 1.5. `1,000.5` must not be misread. (Task 2)
2. **Half-typed numbers** — `-`, `.`, `1e`, `1e-` while the user is typing. These show "incomplete", never an error banner and never a crash. (Tasks 2, 6)
3. **Extreme magnitudes on screen** — `6.02214076e23 ± 1e20`, `1e-30`, `u ≪ value` (relative 1e-20). Formatting must not throw (`toStringAsFixed` throws above 20 digits). (Task 2)
4. **Editing or deleting a formula after saving history** — the history record must still show exactly what was computed. (Task 5)
5. **Absolute vs difference temperature in unit pickers** — a variable declared in `K`/`°C` must not offer `Δ°C`, and a `Δ°C` variable must not offer `°C`. (Task 6)

---

## Task 1: Flutter app scaffold

**Files:**
- Create: `app/` via `flutter create`
- Modify: `app/pubspec.yaml`, `app/android/app/build.gradle.kts` (or `build.gradle`), `app/android/app/src/main/AndroidManifest.xml`, `app/lib/main.dart`
- Test: `app/test/smoke_test.dart`

**Interfaces:**
- Produces: a Flutter project named `chemcal`, application id `com.chemcal.chemcal`, depending on `chemcal_engine` by path.

- [ ] **Step 1: Create the project**

Run from the repository root:
```bash
flutter create --org com.chemcal --project-name chemcal --platforms android --empty app
```

- [ ] **Step 2: Add dependencies**

```bash
cd app
flutter pub add chemcal_engine --path ../packages/chemcal_engine
flutter pub add drift drift_flutter path_provider meta
flutter pub add dev:drift_dev dev:build_runner
```

- [ ] **Step 3: Set SDK levels**

In `app/android/app/build.gradle.kts` (Kotlin DSL; the template on Flutter 3.47 uses it), inside `defaultConfig`, set:
```kotlin
minSdk = 24
targetSdk = 36
```
If the template writes `minSdk = flutter.minSdkVersion`, replace it — Flutter's default may be lower than 24.

- [ ] **Step 4: Set the label and confirm no INTERNET permission**

`app/android/app/src/main/AndroidManifest.xml`: set `android:label="ChemCal"` on `<application>`. Confirm the file contains no `<uses-permission android:name="android.permission.INTERNET"/>`. (Only `src/debug` and `src/profile` manifests should have it.)

- [ ] **Step 5: Write the failing smoke test**

`app/test/smoke_test.dart`:
```dart
import 'package:chemcal/app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the app boots to a screen titled ChemCal', (tester) async {
    await tester.pumpWidget(const ChemCalBootstrapPreview());
    expect(find.text('ChemCal'), findsWidgets);
  });
}
```

- [ ] **Step 6: Run it to make sure it fails**

Run: `cd app && flutter test test/smoke_test.dart`
Expected: FAIL — `package:chemcal/app.dart` not found.

- [ ] **Step 7: Minimal app**

`app/lib/app.dart`:
```dart
import 'package:flutter/material.dart';

/// Placeholder root used only until Task 8 replaces it with the real
/// application widget. Kept so the scaffold has a testable entry point.
class ChemCalBootstrapPreview extends StatelessWidget {
  const ChemCalBootstrapPreview({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
        title: 'ChemCal',
        home: Scaffold(body: Center(child: Text('ChemCal'))),
      );
}
```

`app/lib/main.dart`:
```dart
import 'package:flutter/material.dart';

import 'app.dart';

void main() => runApp(const ChemCalBootstrapPreview());
```

- [ ] **Step 8: Run the test and the analyzer**

Run: `cd app && flutter test && flutter analyze`
Expected: PASS, `No issues found!`

- [ ] **Step 9: Build a debug APK to prove the toolchain**

Run: `cd app && flutter build apk --debug`
Expected: `✓ Built build/app/outputs/flutter-apk/app-debug.apk`.

- [ ] **Step 10: Commit**

```bash
git add -A
git commit -m "feat(app): scaffold Flutter Android app depending on chemcal_engine"
```

---

## Task 2: Number parsing and display formatting

**Files:**
- Create: `app/lib/core/numbers.dart`
- Test: `app/test/core/numbers_test.dart`

**Interfaces:**
- Produces:
  - `double? parseUserNumber(String text)` — null for empty, partial or invalid text
  - `String formatValue(double x, {int sigFigs = 6, bool plain = false})` — trailing zeros trimmed (an exact value implies no precision)
  - `String formatWithUncertainty(double value, double uncertainty, {int exactSigFigs = 6, bool plain = false})` — GUM style; `plain` uses `e` notation for copy/paste, otherwise `× 10ⁿ`
- Fixed notation when the reference magnitude is in `[1e-3, 1e6)` and needs at most 12 decimals; scientific otherwise.

**This task owns Review Focus 1, 2 and 3.**

- [ ] **Step 1: Write the failing test**

`app/test/core/numbers_test.dart`:
```dart
import 'package:chemcal/core/numbers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseUserNumber', () {
    test('plain, signed and engineering notation', () {
      expect(parseUserNumber('42'), 42);
      expect(parseUserNumber('-3.5'), -3.5);
      expect(parseUserNumber('+2'), 2);
      expect(parseUserNumber('3.2e-5'), 3.2e-5);
      expect(parseUserNumber('1E3'), 1000);
      expect(parseUserNumber('.5'), 0.5);
      expect(parseUserNumber('5.'), 5);
    });

    test('tolerates spaces and the Unicode minus', () {
      expect(parseUserNumber('  7 '), 7);
      expect(parseUserNumber('1 000'), 1000);
      expect(parseUserNumber('−4'), -4);
    });

    test('a single comma with no point is a decimal comma', () {
      expect(parseUserNumber('1,5'), 1.5);
      expect(parseUserNumber('-0,25'), -0.25);
    });

    test('a comma alongside a point is not guessed at', () {
      expect(parseUserNumber('1,000.5'), isNull);
      expect(parseUserNumber('1,2,3'), isNull);
    });

    test('half-typed input is incomplete, not an error', () {
      for (final s in ['', ' ', '-', '+', '.', '1e', '1e-', 'e5', '1.2.3', 'abc']) {
        expect(parseUserNumber(s), isNull, reason: '"$s"');
      }
    });

    test('overflow is not a number', () {
      expect(parseUserNumber('1e999'), isNull);
    });
  });

  group('formatValue', () {
    test('rounds to significant figures and trims trailing zeros', () {
      expect(formatValue(98.07204, sigFigs: 4), '98.07');
      expect(formatValue(2), '2');
      expect(formatValue(273.15), '273.15');
      expect(formatValue(0.1 + 0.2), '0.3');
    });

    test('negative values and zero', () {
      expect(formatValue(-5.5), '-5.5');
      expect(formatValue(0), '0');
    });

    test('rounding that carries into a new digit', () {
      expect(formatValue(9.9999999, sigFigs: 3), '10');
      expect(formatValue(999999.7, sigFigs: 6), '1 × 10⁶');
    });

    test('scientific outside [1e-3, 1e6)', () {
      expect(formatValue(6.02214076e23), '6.02214 × 10²³');
      expect(formatValue(6.02214076e23, plain: true), '6.02214e23');
      expect(formatValue(1.5e-30), '1.5 × 10⁻³⁰');
      expect(formatValue(0.000123456, sigFigs: 3), '1.23 × 10⁻⁴');
    });

    test('fixed inside the range', () {
      expect(formatValue(0.00123), '0.00123');
      expect(formatValue(99800), '99800');
    });

    test('non-finite values never throw', () {
      expect(formatValue(double.nan), '—');
      expect(formatValue(double.infinity), '—');
    });
  });

  group('formatWithUncertainty', () {
    test('uncertainty to two figures, value to the same place', () {
      expect(formatWithUncertainty(49.036, 0.0981), '49.036 ± 0.098');
      expect(formatWithUncertainty(0.0201203059, 0.0000245649), '0.020120 ± 0.000025');
      expect(formatWithUncertainty(-5, 0.5), '-5.00 ± 0.50');
    });

    test('a large uncertainty on a large value', () {
      expect(formatWithUncertainty(99800, 1017.84), '99800 ± 1000');
    });

    test('scientific shares one exponent', () {
      expect(
        formatWithUncertainty(6.02214076e23, 1e20),
        '(6.0221 ± 0.0010) × 10²³',
      );
      expect(
        formatWithUncertainty(6.02214076e23, 1e20, plain: true),
        '(6.0221 ± 0.0010)e23',
      );
    });

    test('uncertainty larger than the value', () {
      expect(formatWithUncertainty(0.1, 2.3), '0.1 ± 2.3');
    });

    test('a zero value with an uncertainty', () {
      expect(formatWithUncertainty(0, 0.012), '0.000 ± 0.012');
    });

    test('an exact value falls back to formatValue', () {
      expect(formatWithUncertainty(273.150371, 0), '273.15');
      expect(formatWithUncertainty(273.150371, 0, exactSigFigs: 9), '273.150371');
    });

    test('an uncertainty below double resolution never throws', () {
      expect(() => formatWithUncertainty(1, 1e-25), returnsNormally);
      expect(() => formatWithUncertainty(1e30, 1e-10), returnsNormally);
    });

    test('rounding of the uncertainty that carries', () {
      // 0.0996 to two figures is 0.10, so the value goes to 2 decimals.
      expect(formatWithUncertainty(1.23456, 0.0996), '1.23 ± 0.10');
    });

    test('non-finite input never throws', () {
      expect(formatWithUncertainty(double.nan, 1), '—');
      expect(formatWithUncertainty(1, double.infinity), '—');
    });
  });
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd app && flutter test test/core/numbers_test.dart`
Expected: FAIL — `numbers.dart` not found.

- [ ] **Step 3: Implement**

`app/lib/core/numbers.dart`:
```dart
import 'dart:math' as math;

final RegExp _number = RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$');

/// Parses a number as a user types it.
///
/// Accepts engineering notation, a leading or trailing point, spaces used
/// as digit grouping, the Unicode minus, and a single comma as the decimal
/// separator when no point is present (European keyboards). Returns null
/// for empty, half-typed or ambiguous text so the caller can show
/// "incomplete" rather than an error while the user is still typing.
double? parseUserNumber(String text) {
  var s = text.trim().replaceAll('−', '-').replaceAll(' ', '');
  if (s.isEmpty) return null;
  if (!s.contains('.') && ','.allMatches(s).length == 1) {
    s = s.replaceAll(',', '.');
  }
  if (!_number.hasMatch(s)) return null;
  final value = double.tryParse(s);
  if (value == null || !value.isFinite) return null;
  return value;
}

const Map<String, String> _superscript = {
  '0': '⁰', '1': '¹', '2': '²', '3': '³', '4': '⁴',
  '5': '⁵', '6': '⁶', '7': '⁷', '8': '⁸', '9': '⁹', '-': '⁻',
};

String _pow10(int exponent, bool plain) => plain
    ? 'e$exponent'
    : ' × 10${exponent.toString().split('').map((c) => _superscript[c]).join()}';

int _exponentOf(double x) => (math.log(x.abs()) / math.ln10).floor();

double _roundToSigFigs(double x, int sigFigs) {
  if (x == 0) return 0;
  final e = _exponentOf(x);
  final scale = math.pow(10.0, sigFigs - 1 - e).toDouble();
  return (x * scale).roundToDouble() / scale;
}

String _trimZeros(String s) {
  if (!s.contains('.')) return s;
  s = s.replaceFirst(RegExp(r'0+$'), '');
  return s.endsWith('.') ? s.substring(0, s.length - 1) : s;
}

bool _fixedRange(double ref) => ref == 0 || (ref >= 1e-3 && ref < 1e6);

/// Formats an exact value to [sigFigs] significant figures, trimming
/// trailing zeros: an exact value implies no measurement precision.
String formatValue(double x, {int sigFigs = 6, bool plain = false}) {
  if (!x.isFinite) return '—';
  if (x == 0) return '0';
  final rounded = _roundToSigFigs(x, sigFigs);
  final e = _exponentOf(rounded);
  if (_fixedRange(rounded.abs())) {
    final decimals = math.max(0, sigFigs - 1 - e);
    return _trimZeros(rounded.toStringAsFixed(math.min(decimals, 20)));
  }
  final mantissa = rounded / math.pow(10.0, e);
  return '${_trimZeros(mantissa.toStringAsFixed(sigFigs - 1))}${_pow10(e, plain)}';
}

/// Formats `value ± uncertainty` per GUM convention: the uncertainty to two
/// significant figures, the value rounded to the same decimal place.
String formatWithUncertainty(
  double value,
  double uncertainty, {
  int exactSigFigs = 6,
  bool plain = false,
}) {
  if (!value.isFinite || !uncertainty.isFinite) return '—';
  if (uncertainty <= 0) return formatValue(value, sigFigs: exactSigFigs, plain: plain);
  // Below double resolution the uncertainty carries no information that
  // the digits of the value can express.
  if (value != 0 && uncertainty < value.abs() * 1e-14) {
    return '${formatValue(value, sigFigs: 15, plain: plain)} ± '
        '${formatValue(uncertainty, sigFigs: 2, plain: plain)}';
  }

  final u = _roundToSigFigs(uncertainty, 2);
  final place = _exponentOf(u) - 1; // power of ten of u's last digit
  final step = math.pow(10.0, place).toDouble();
  final v = (value / step).roundToDouble() * step;
  final ref = math.max(v.abs(), u);

  if (_fixedRange(ref) && -place <= 12) {
    final decimals = math.max(0, -place);
    return '${v.toStringAsFixed(decimals)} ± ${u.toStringAsFixed(decimals)}';
  }
  final e = _exponentOf(ref);
  final scale = math.pow(10.0, e).toDouble();
  final decimals = math.min(math.max(0, e - place), 20);
  final body = '${(v / scale).toStringAsFixed(decimals)} ± '
      '${(u / scale).toStringAsFixed(decimals)}';
  return '($body)${_pow10(e, plain)}';
}
```

- [ ] **Step 4: Run the tests and the analyzer**

Run: `cd app && flutter test test/core/numbers_test.dart && flutter analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(app): add user number parsing and GUM result formatting"
```

---

## Task 3: FormulaDoc — the stored and shared formula shape

**Files:**
- Create: `app/lib/core/formula_doc.dart`
- Test: `app/test/core/formula_doc_test.dart`

**Interfaces:**
- Consumes: engine `Formula`, `VariableSpec`, `UnitRegistry`, `ChemCalError`
- Produces:
  - `class VariableDoc({required String symbol, String name = '', required String unit, double? defaultValue, double defaultUncertainty = 0})` with `toJson()`, `VariableDoc.fromJson(Map<String, Object?>)`, `VariableSpec toSpec()`, `copyWith(...)`
  - `class FormulaDoc({required String id, required String name, String category = '', String description = '', required String expression, required List<VariableDoc> variables, String? catalogueId, int? catalogueVersion})`
    - `static const int schemaVersion = 1`
    - `Map<String, Object?> toJson()` (includes `"schema": 1`), `FormulaDoc.fromJson(Map<String, Object?>)` — throws `FormatException` naming the bad field; rejects `schema` newer than supported
    - `String encode()` / `static FormulaDoc decode(String json)`
    - `Formula toEngine({UnitRegistry? registry})` — throws `ChemCalError` when invalid
    - `FormulaDoc copyWith(...)`, value equality
  - `String newId()` — 32 lowercase hex chars from `Random.secure()`

- [ ] **Step 1: Write the failing test**

`app/test/core/formula_doc_test.dart`:
```dart
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter_test/flutter_test.dart';

FormulaDoc reynolds() => const FormulaDoc(
      id: 'abc',
      name: 'Reynolds number',
      category: 'Fluids',
      expression: 'Re = rho * v * D / mu',
      variables: [
        VariableDoc(symbol: 'Re', unit: '1'),
        VariableDoc(symbol: 'rho', name: 'Density', unit: 'kg/m3', defaultValue: 998),
        VariableDoc(symbol: 'v', unit: 'm/s', defaultUncertainty: 0.02),
        VariableDoc(symbol: 'D', unit: 'm'),
        VariableDoc(symbol: 'mu', unit: 'Pa*s'),
      ],
    );

void main() {
  test('JSON round-trip is lossless', () {
    final doc = reynolds();
    expect(FormulaDoc.decode(doc.encode()), doc);
  });

  test('JSON carries the schema version', () {
    expect(reynolds().toJson()['schema'], 1);
  });

  test('catalogue provenance survives the round-trip', () {
    final doc = reynolds().copyWith(catalogueId: 'fluids.reynolds', catalogueVersion: 2);
    final back = FormulaDoc.decode(doc.encode());
    expect(back.catalogueId, 'fluids.reynolds');
    expect(back.catalogueVersion, 2);
  });

  test('a document from a newer app version is refused clearly', () {
    final json = reynolds().toJson()..['schema'] = 99;
    expect(
      () => FormulaDoc.fromJson(json),
      throwsA(isA<FormatException>()
          .having((e) => e.message, 'message', contains('newer'))),
    );
  });

  test('a missing or mistyped field is named', () {
    final json = reynolds().toJson()..remove('expression');
    expect(
      () => FormulaDoc.fromJson(json),
      throwsA(isA<FormatException>()
          .having((e) => e.message, 'message', contains('expression'))),
    );
    final bad = reynolds().toJson()..['variables'] = 'nope';
    expect(() => FormulaDoc.fromJson(bad), throwsA(isA<FormatException>()));
  });

  test('converts to a working engine formula', () {
    final formula = reynolds().toEngine();
    final r = solveFormula(formula, 'Re', const {
      'rho': InputValue(998),
      'v': InputValue(2),
      'D': InputValue(0.05),
      'mu': InputValue(0.001),
    });
    expect(r.value, closeTo(99800, 1e-6));
  });

  test('an invalid document surfaces the engine error', () {
    final broken = reynolds().copyWith(expression: 'Re = rho * v * D');
    expect(() => broken.toEngine(), throwsA(isA<ChemCalError>()));
  });

  test('newId is 32 hex characters and unique', () {
    final ids = {for (var i = 0; i < 1000; i++) newId()};
    expect(ids.length, 1000);
    expect(ids.first, matches(RegExp(r'^[0-9a-f]{32}$')));
  });
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd app && flutter test test/core/formula_doc_test.dart`
Expected: FAIL — `formula_doc.dart` not found.

- [ ] **Step 3: Implement**

`app/lib/core/formula_doc.dart`:
```dart
import 'dart:convert';
import 'dart:math';

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter/foundation.dart';

/// 32 lowercase hex characters from a cryptographically secure source.
String newId() {
  final random = Random.secure();
  return List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
      .join();
}

String _string(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is String) return value;
  throw FormatException('the field "$key" is missing or is not text');
}

double? _optionalDouble(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is num) return value.toDouble();
  throw FormatException('the field "$key" must be a number');
}

@immutable
class VariableDoc {
  const VariableDoc({
    required this.symbol,
    this.name = '',
    required this.unit,
    this.defaultValue,
    this.defaultUncertainty = 0,
  });

  factory VariableDoc.fromJson(Map<String, Object?> json) => VariableDoc(
        symbol: _string(json, 'symbol'),
        name: (json['name'] as String?) ?? '',
        unit: _string(json, 'unit'),
        defaultValue: _optionalDouble(json, 'default'),
        defaultUncertainty: _optionalDouble(json, 'uncertainty') ?? 0,
      );

  final String symbol;
  final String name;
  final String unit;
  final double? defaultValue;
  final double defaultUncertainty;

  Map<String, Object?> toJson() => {
        'symbol': symbol,
        'name': name,
        'unit': unit,
        'default': defaultValue,
        'uncertainty': defaultUncertainty,
      };

  VariableSpec toSpec() => VariableSpec(
        symbol: symbol,
        name: name,
        unit: unit,
        defaultValue: defaultValue,
        defaultUncertainty: defaultUncertainty,
      );

  VariableDoc copyWith({
    String? name,
    String? unit,
    double? Function()? defaultValue,
    double? defaultUncertainty,
  }) =>
      VariableDoc(
        symbol: symbol,
        name: name ?? this.name,
        unit: unit ?? this.unit,
        defaultValue: defaultValue == null ? this.defaultValue : defaultValue(),
        defaultUncertainty: defaultUncertainty ?? this.defaultUncertainty,
      );

  @override
  bool operator ==(Object other) =>
      other is VariableDoc &&
      other.symbol == symbol &&
      other.name == name &&
      other.unit == unit &&
      other.defaultValue == defaultValue &&
      other.defaultUncertainty == defaultUncertainty;

  @override
  int get hashCode => Object.hash(symbol, name, unit, defaultValue, defaultUncertainty);
}

/// A formula as stored on the device and as shared between devices.
///
/// Versioned JSON: [schemaVersion] increases whenever the shape changes,
/// and a document from a newer app is refused with a clear message rather
/// than half-read.
@immutable
class FormulaDoc {
  const FormulaDoc({
    required this.id,
    required this.name,
    this.category = '',
    this.description = '',
    required this.expression,
    required this.variables,
    this.catalogueId,
    this.catalogueVersion,
  });

  static const int schemaVersion = 1;

  factory FormulaDoc.fromJson(Map<String, Object?> json) {
    final schema = json['schema'];
    if (schema is! int) {
      throw const FormatException('the field "schema" is missing');
    }
    if (schema > schemaVersion) {
      throw FormatException(
        'this formula was made by a newer version of ChemCal (format $schema); '
        'update the app to open it',
      );
    }
    final rawVariables = json['variables'];
    if (rawVariables is! List) {
      throw const FormatException('the field "variables" must be a list');
    }
    return FormulaDoc(
      id: _string(json, 'id'),
      name: _string(json, 'name'),
      category: (json['category'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      expression: _string(json, 'expression'),
      variables: [
        for (final v in rawVariables)
          if (v is Map<String, Object?>)
            VariableDoc.fromJson(v)
          else
            throw const FormatException('each variable must be an object'),
      ],
      catalogueId: json['catalogueId'] as String?,
      catalogueVersion: json['catalogueVersion'] as int?,
    );
  }

  static FormulaDoc decode(String text) {
    final json = jsonDecode(text);
    if (json is! Map<String, Object?>) {
      throw const FormatException('a formula must be a JSON object');
    }
    return FormulaDoc.fromJson(json);
  }

  final String id;
  final String name;
  final String category;
  final String description;
  final String expression;
  final List<VariableDoc> variables;
  final String? catalogueId;
  final int? catalogueVersion;

  Map<String, Object?> toJson() => {
        'schema': schemaVersion,
        'id': id,
        'name': name,
        'category': category,
        'description': description,
        'expression': expression,
        'variables': [for (final v in variables) v.toJson()],
        'catalogueId': catalogueId,
        'catalogueVersion': catalogueVersion,
      };

  String encode() => jsonEncode(toJson());

  /// Validates and converts to an engine [Formula]. Throws [ChemCalError].
  Formula toEngine({UnitRegistry? registry}) => Formula.parse(
        name: name,
        source: expression,
        variables: [for (final v in variables) v.toSpec()],
        registry: registry,
      );

  FormulaDoc copyWith({
    String? id,
    String? name,
    String? category,
    String? description,
    String? expression,
    List<VariableDoc>? variables,
    String? catalogueId,
    int? catalogueVersion,
  }) =>
      FormulaDoc(
        id: id ?? this.id,
        name: name ?? this.name,
        category: category ?? this.category,
        description: description ?? this.description,
        expression: expression ?? this.expression,
        variables: variables ?? this.variables,
        catalogueId: catalogueId ?? this.catalogueId,
        catalogueVersion: catalogueVersion ?? this.catalogueVersion,
      );

  @override
  bool operator ==(Object other) =>
      other is FormulaDoc &&
      other.id == id &&
      other.name == name &&
      other.category == category &&
      other.description == description &&
      other.expression == expression &&
      listEquals(other.variables, variables) &&
      other.catalogueId == catalogueId &&
      other.catalogueVersion == catalogueVersion;

  @override
  int get hashCode => Object.hash(id, name, category, description, expression,
      Object.hashAll(variables), catalogueId, catalogueVersion);
}
```

- [ ] **Step 4: Run the tests and the analyzer**

Run: `cd app && flutter test test/core/formula_doc_test.dart && flutter analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(app): add versioned FormulaDoc model with JSON codec"
```

---

## Task 4: Database and formula repository

**Files:**
- Create: `app/lib/data/database.dart` (+ generated `database.g.dart`, committed)
- Create: `app/lib/data/formula_repository.dart`
- Test: `app/test/data/formula_repository_test.dart`

**Interfaces:**
- Consumes: `FormulaDoc` (Task 3)
- Produces:
  - `class AppDatabase extends _$AppDatabase` with `AppDatabase(QueryExecutor e)`, `AppDatabase.memory()`, tables `Formulas` (data class `FormulaRow`), `HistoryEntries` (`HistoryRow`), `Settings` (`SettingRow`); `schemaVersion => 1`
  - `class FormulaEntry({required FormulaDoc doc, required bool favourite, required DateTime createdAt, required DateTime updatedAt})`
  - `class FormulaRepository(AppDatabase db, {DateTime Function()? clock})`:
    - `Stream<List<FormulaEntry>> watchAll({String query = ''})` — favourites first, then name case-insensitively; `query` matches name, category or expression, case-insensitively
    - `Future<FormulaEntry?> byId(String id)`
    - `Future<void> save(FormulaDoc doc)` — validates with `doc.toEngine()` first and throws `ChemCalError` without writing if invalid; inserts or updates, preserving `createdAt` and `favourite` on update
    - `Future<void> delete(String id)`
    - `Future<void> setFavourite(String id, bool favourite)`

Data classes are renamed (`@DataClassName`) because Drift would otherwise generate a class called `Formula`, which collides with the engine's `Formula`.

- [ ] **Step 1: Write the failing test**

`app/test/data/formula_repository_test.dart`:
```dart
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/data/database.dart';
import 'package:chemcal/data/formula_repository.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter_test/flutter_test.dart';

FormulaDoc doc(String id, String name, {String expression = 'y = a * b'}) => FormulaDoc(
      id: id,
      name: name,
      expression: expression,
      variables: const [
        VariableDoc(symbol: 'y', unit: '1'),
        VariableDoc(symbol: 'a', unit: '1'),
        VariableDoc(symbol: 'b', unit: '1'),
      ],
    );

void main() {
  late AppDatabase db;
  late FormulaRepository repo;
  var now = DateTime.utc(2026, 11, 9, 12);

  setUp(() {
    db = AppDatabase.memory();
    repo = FormulaRepository(db, clock: () => now);
  });
  tearDown(() => db.close());

  test('a saved formula can be read back exactly', () async {
    await repo.save(doc('1', 'Product'));
    final entry = await repo.byId('1');
    expect(entry!.doc, doc('1', 'Product'));
    expect(entry.favourite, isFalse);
  });

  test('an invalid formula is refused and nothing is written', () async {
    final broken = doc('2', 'Broken', expression: 'y = a * c');
    await expectLater(repo.save(broken), throwsA(isA<ChemCalError>()));
    expect(await repo.byId('2'), isNull);
  });

  test('updating keeps createdAt and favourite, bumps updatedAt', () async {
    await repo.save(doc('1', 'Product'));
    await repo.setFavourite('1', true);
    now = now.add(const Duration(hours: 1));
    await repo.save(doc('1', 'Product renamed'));
    final entry = await repo.byId('1');
    expect(entry!.doc.name, 'Product renamed');
    expect(entry.favourite, isTrue);
    expect(entry.createdAt, DateTime.utc(2026, 11, 9, 12));
    expect(entry.updatedAt, DateTime.utc(2026, 11, 9, 13));
  });

  test('the list puts favourites first, then sorts by name ignoring case', () async {
    await repo.save(doc('1', 'beta'));
    await repo.save(doc('2', 'Alpha'));
    await repo.save(doc('3', 'gamma'));
    await repo.setFavourite('3', true);
    final names = (await repo.watchAll().first).map((e) => e.doc.name).toList();
    expect(names, ['gamma', 'Alpha', 'beta']);
  });

  test('search matches name, category and expression, ignoring case', () async {
    await repo.save(doc('1', 'Reynolds number').copyWith(category: 'Fluids'));
    await repo.save(doc('2', 'Ideal gas', expression: 'y = a * b'));
    expect((await repo.watchAll(query: 'reyn').first).single.doc.id, '1');
    expect((await repo.watchAll(query: 'FLUID').first).single.doc.id, '1');
    expect((await repo.watchAll(query: 'a * b').first).length, 2);
  });

  test('the list stream updates after a change', () async {
    final stream = repo.watchAll();
    expect(await stream.first, isEmpty);
    await repo.save(doc('1', 'Product'));
    expect((await stream.first).length, 1);
  });

  test('delete removes the formula', () async {
    await repo.save(doc('1', 'Product'));
    await repo.delete('1');
    expect(await repo.byId('1'), isNull);
  });
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `cd app && flutter test test/data/formula_repository_test.dart`
Expected: FAIL — `database.dart` not found.

- [ ] **Step 3: Write the schema**

`app/lib/data/database.dart`:
```dart
import 'package:drift/drift.dart';
import 'package:drift/native.dart';

part 'database.g.dart';

/// The user's workspace: custom formulas and ones added from the
/// catalogue. The full [FormulaDoc] lives in [payload] as JSON; the other
/// columns exist for ordering and search.
@DataClassName('FormulaRow')
class Formulas extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get category => text().withDefault(const Constant(''))();
  TextColumn get payload => text()();
  BoolColumn get favourite => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// One saved calculation. [snapshot] is the formula exactly as it was run,
/// so later edits or deletion of the formula never change what this record
/// claims to have computed.
@DataClassName('HistoryRow')
class HistoryEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get formulaId => text().nullable()();
  TextColumn get formulaName => text()();
  TextColumn get snapshot => text()();
  TextColumn get unknown => text()();
  TextColumn get inputs => text()();
  RealColumn get resultValue => real()();
  RealColumn get resultUncertainty => real()();
  TextColumn get resultUnit => text()();
  TextColumn get method => text()();
  DateTimeColumn get createdAt => dateTime()();
}

@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(tables: [Formulas, HistoryEntries, Settings])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// An in-memory database for tests.
  AppDatabase.memory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;
}
```

- [ ] **Step 4: Generate the Drift code**

Run: `cd app && dart run build_runner build --delete-conflicting-outputs`
Expected: `database.g.dart` written. Commit it with the source, so a fresh checkout builds without running codegen.

- [ ] **Step 5: Implement the repository**

`app/lib/data/formula_repository.dart`:
```dart
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../core/formula_doc.dart';
import 'database.dart';

@immutable
class FormulaEntry {
  const FormulaEntry({
    required this.doc,
    required this.favourite,
    required this.createdAt,
    required this.updatedAt,
  });

  final FormulaDoc doc;
  final bool favourite;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class FormulaRepository {
  FormulaRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  FormulaEntry _toEntry(FormulaRow row) => FormulaEntry(
        doc: FormulaDoc.decode(row.payload),
        favourite: row.favourite,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
      );

  /// Favourites first, then by name ignoring case. [query] matches name,
  /// category or expression, ignoring case. The workspace is small, so
  /// filtering happens in Dart where it can see the expression text.
  Stream<List<FormulaEntry>> watchAll({String query = ''}) {
    final needle = query.trim().toLowerCase();
    return _db.select(_db.formulas).watch().map((rows) {
      final entries = rows.map(_toEntry).where((e) {
        if (needle.isEmpty) return true;
        return e.doc.name.toLowerCase().contains(needle) ||
            e.doc.category.toLowerCase().contains(needle) ||
            e.doc.expression.toLowerCase().contains(needle);
      }).toList()
        ..sort((a, b) {
          if (a.favourite != b.favourite) return a.favourite ? -1 : 1;
          return a.doc.name.toLowerCase().compareTo(b.doc.name.toLowerCase());
        });
      return entries;
    });
  }

  Future<FormulaEntry?> byId(String id) async {
    final row = await (_db.select(_db.formulas)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _toEntry(row);
  }

  /// Validates [doc] with the engine before writing, so the workspace can
  /// never hold a formula that would fail when opened.
  Future<void> save(FormulaDoc doc) async {
    doc.toEngine();
    final now = _clock();
    final existing = await byId(doc.id);
    await _db.into(_db.formulas).insertOnConflictUpdate(
          FormulasCompanion.insert(
            id: doc.id,
            name: doc.name,
            category: Value(doc.category),
            payload: doc.encode(),
            favourite: Value(existing?.favourite ?? false),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
          ),
        );
  }

  Future<void> delete(String id) =>
      (_db.delete(_db.formulas)..where((t) => t.id.equals(id))).go();

  Future<void> setFavourite(String id, bool favourite) =>
      (_db.update(_db.formulas)..where((t) => t.id.equals(id)))
          .write(FormulasCompanion(favourite: Value(favourite)));
}
```

Drift stores `DateTime` as Unix seconds by default and reads it back in **local** time. The test compares against UTC instants; `DateTime ==` compares the instant and the `isUtc` flag, so convert on read: in `_toEntry`, use `row.createdAt.toUtc()` and `row.updatedAt.toUtc()`, and have callers format for display with `.toLocal()`.

- [ ] **Step 6: Run the tests and the analyzer**

Run: `cd app && flutter test test/data/formula_repository_test.dart && flutter analyze`
Expected: all PASS, `No issues found!`

If the test cannot open SQLite on the host, the cause is the `sqlite3` native library: Drift's `sqlite3` dependency bundles SQLite through Dart build hooks, which `flutter test` runs on Flutter 3.47. Confirm `flutter --version` reports the stable 3.47 channel before investigating further.

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "feat(app): add Drift database and validated formula repository"
```

---

## Task 5: History and settings repositories

**Files:**
- Create: `app/lib/data/history_repository.dart`
- Create: `app/lib/data/settings_repository.dart`
- Test: `app/test/data/history_repository_test.dart`
- Test: `app/test/data/settings_repository_test.dart`

**Interfaces:**
- Consumes: `AppDatabase` (Task 4), `FormulaDoc` (Task 3), engine `InputValue`, `SolveResult`, `SolveMethod`
- Produces:
  - `class HistoryRecord` with `int id`, `String? formulaId`, `String formulaName`, `FormulaDoc snapshot`, `String unknown`, `Map<String, InputValue> inputs`, `double value`, `double uncertainty`, `String unit`, `SolveMethod method`, `DateTime createdAt`
  - `class HistoryRepository(AppDatabase db, {DateTime Function()? clock})`: `Future<int> record({required FormulaDoc formula, required String unknown, required Map<String, InputValue> inputs, required SolveResult result})`, `Stream<List<HistoryRecord>> watchRecent({int limit = 200})` (newest first), `Future<HistoryRecord?> byId(int id)`, `Future<void> delete(int id)`, `Future<void> clear()`
  - `Map<String, Object?> inputValueToJson(InputValue v)`, `InputValue inputValueFromJson(Map<String, Object?> json)`
  - `class SettingsRepository(AppDatabase db)`: `Stream<int> watchSigFigs()` / `Future<void> setSigFigs(int)` (default 6, clamped 2–12); `Stream<ThemeChoice> watchTheme()` / `Future<void> setTheme(ThemeChoice)` (default `ThemeChoice.dark`)
  - `enum ThemeChoice { dark, light, system }`

**This task owns Review Focus 4.**

- [ ] **Step 1: Write the failing tests**

`app/test/data/history_repository_test.dart`:
```dart
import 'package:chemcal/core/formula_doc.dart';
import 'package:chemcal/data/database.dart';
import 'package:chemcal/data/formula_repository.dart';
import 'package:chemcal/data/history_repository.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter_test/flutter_test.dart';

const doubling = FormulaDoc(
  id: 'f1',
  name: 'Doubling',
  expression: 'y = 2 * x',
  variables: [
    VariableDoc(symbol: 'y', unit: 'm'),
    VariableDoc(symbol: 'x', unit: 'm'),
  ],
);

void main() {
  late AppDatabase db;
  late HistoryRepository history;
  late FormulaRepository formulas;
  var now = DateTime.utc(2026, 11, 9, 12);

  setUp(() {
    db = AppDatabase.memory();
    history = HistoryRepository(db, clock: () => now);
    formulas = FormulaRepository(db, clock: () => now);
  });
  tearDown(() => db.close());

  Future<int> run(FormulaDoc doc, double x) {
    const inputs = <String, InputValue>{};
    final withX = {...inputs, 'x': InputValue(x, uncertainty: 0.1, unit: 'cm')};
    final result = solveFormula(doc.toEngine(), 'y', withX);
    return history.record(formula: doc, unknown: 'y', inputs: withX, result: result);
  }

  test('a record keeps inputs, units, result and method', () async {
    final id = await run(doubling, 3);
    final r = (await history.byId(id))!;
    expect(r.formulaName, 'Doubling');
    expect(r.unknown, 'y');
    expect(r.inputs['x']!.value, 3);
    expect(r.inputs['x']!.uncertainty, 0.1);
    expect(r.inputs['x']!.unit, 'cm');
    expect(r.value, closeTo(0.06, 1e-12));
    expect(r.uncertainty, closeTo(0.002, 1e-12));
    expect(r.unit, 'm');
    expect(r.method, SolveMethod.isolated);
    expect(r.createdAt, now);
  });

  test('editing the formula afterwards does not change the record', () async {
    await formulas.save(doubling);
    final id = await run(doubling, 3);
    await formulas.save(doubling.copyWith(name: 'Tripling', expression: 'y = 3 * x'));
    final r = (await history.byId(id))!;
    expect(r.snapshot.expression, 'y = 2 * x');
    expect(r.formulaName, 'Doubling');
  });

  test('deleting the formula leaves the record readable', () async {
    await formulas.save(doubling);
    final id = await run(doubling, 3);
    await formulas.delete('f1');
    final r = (await history.byId(id))!;
    expect(r.snapshot, doubling);
    expect(r.value, closeTo(0.06, 1e-12));
  });

  test('recent records come newest first', () async {
    await run(doubling, 1);
    now = now.add(const Duration(minutes: 1));
    await run(doubling, 2);
    final list = await history.watchRecent().first;
    expect(list.map((r) => r.inputs['x']!.value), [2, 1]);
  });

  test('delete and clear', () async {
    final a = await run(doubling, 1);
    await run(doubling, 2);
    await history.delete(a);
    expect((await history.watchRecent().first).length, 1);
    await history.clear();
    expect(await history.watchRecent().first, isEmpty);
  });

  test('input JSON round-trips, including a missing unit', () {
    const v = InputValue(1.5, uncertainty: 0.01);
    final back = inputValueFromJson(inputValueToJson(v));
    expect(back.value, 1.5);
    expect(back.uncertainty, 0.01);
    expect(back.unit, isNull);
  });
}
```

`app/test/data/settings_repository_test.dart`:
```dart
import 'package:chemcal/data/database.dart';
import 'package:chemcal/data/settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SettingsRepository settings;

  setUp(() {
    db = AppDatabase.memory();
    settings = SettingsRepository(db);
  });
  tearDown(() => db.close());

  test('defaults: 6 significant figures, dark theme', () async {
    expect(await settings.watchSigFigs().first, 6);
    expect(await settings.watchTheme().first, ThemeChoice.dark);
  });

  test('values persist', () async {
    await settings.setSigFigs(4);
    await settings.setTheme(ThemeChoice.light);
    expect(await settings.watchSigFigs().first, 4);
    expect(await settings.watchTheme().first, ThemeChoice.light);
  });

  test('significant figures are clamped to a sensible range', () async {
    await settings.setSigFigs(0);
    expect(await settings.watchSigFigs().first, 2);
    await settings.setSigFigs(50);
    expect(await settings.watchSigFigs().first, 12);
  });

  test('an unreadable stored value falls back to the default', () async {
    await db.into(db.settings).insertOnConflictUpdate(
          SettingsCompanion.insert(key: 'theme', value: 'purple'),
        );
    expect(await settings.watchTheme().first, ThemeChoice.dark);
  });
}
```

- [ ] **Step 2: Run them to make sure they fail**

Run: `cd app && flutter test test/data/history_repository_test.dart test/data/settings_repository_test.dart`
Expected: FAIL — repository files not found.

- [ ] **Step 3: Implement the history repository**

`app/lib/data/history_repository.dart`:
```dart
import 'dart:convert';

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../core/formula_doc.dart';
import 'database.dart';

Map<String, Object?> inputValueToJson(InputValue v) => {
      'value': v.value,
      'uncertainty': v.uncertainty,
      'unit': v.unit,
    };

InputValue inputValueFromJson(Map<String, Object?> json) => InputValue(
      (json['value']! as num).toDouble(),
      uncertainty: ((json['uncertainty'] as num?) ?? 0).toDouble(),
      unit: json['unit'] as String?,
    );

@immutable
class HistoryRecord {
  const HistoryRecord({
    required this.id,
    required this.formulaId,
    required this.formulaName,
    required this.snapshot,
    required this.unknown,
    required this.inputs,
    required this.value,
    required this.uncertainty,
    required this.unit,
    required this.method,
    required this.createdAt,
  });

  final int id;
  final String? formulaId;
  final String formulaName;

  /// The formula exactly as it was run.
  final FormulaDoc snapshot;
  final String unknown;
  final Map<String, InputValue> inputs;

  /// Result in [unit], as displayed when it was computed.
  final double value;
  final double uncertainty;
  final String unit;
  final SolveMethod method;
  final DateTime createdAt;
}

class HistoryRepository {
  HistoryRepository(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  Future<int> record({
    required FormulaDoc formula,
    required String unknown,
    required Map<String, InputValue> inputs,
    required SolveResult result,
  }) =>
      _db.into(_db.historyEntries).insert(
            HistoryEntriesCompanion.insert(
              formulaId: Value(formula.id),
              formulaName: formula.name,
              snapshot: formula.encode(),
              unknown: unknown,
              inputs: jsonEncode({
                for (final e in inputs.entries) e.key: inputValueToJson(e.value),
              }),
              resultValue: result.value,
              resultUncertainty: result.uncertainty,
              resultUnit: result.unit.symbol,
              method: result.method.name,
              createdAt: _clock(),
            ),
          );

  HistoryRecord _toRecord(HistoryRow row) {
    final raw = jsonDecode(row.inputs) as Map<String, Object?>;
    return HistoryRecord(
      id: row.id,
      formulaId: row.formulaId,
      formulaName: row.formulaName,
      snapshot: FormulaDoc.decode(row.snapshot),
      unknown: row.unknown,
      inputs: {
        for (final e in raw.entries)
          e.key: inputValueFromJson(e.value! as Map<String, Object?>),
      },
      value: row.resultValue,
      uncertainty: row.resultUncertainty,
      unit: row.resultUnit,
      method: SolveMethod.values.byName(row.method),
      createdAt: row.createdAt.toUtc(),
    );
  }

  Stream<List<HistoryRecord>> watchRecent({int limit = 200}) {
    final query = _db.select(_db.historyEntries)
      ..orderBy([
        (t) => OrderingTerm.desc(t.createdAt),
        (t) => OrderingTerm.desc(t.id),
      ])
      ..limit(limit);
    return query.watch().map((rows) => rows.map(_toRecord).toList());
  }

  Future<HistoryRecord?> byId(int id) async {
    final row = await (_db.select(_db.historyEntries)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _toRecord(row);
  }

  Future<void> delete(int id) =>
      (_db.delete(_db.historyEntries)..where((t) => t.id.equals(id))).go();

  Future<void> clear() => _db.delete(_db.historyEntries).go();
}
```

- [ ] **Step 4: Implement the settings repository**

`app/lib/data/settings_repository.dart`:
```dart
import 'package:drift/drift.dart';

import 'database.dart';

enum ThemeChoice { dark, light, system }

class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  static const _sigFigsKey = 'sigFigs';
  static const _themeKey = 'theme';

  Stream<String?> _watch(String key) =>
      (_db.select(_db.settings)..where((t) => t.key.equals(key)))
          .watchSingleOrNull()
          .map((row) => row?.value);

  Future<void> _set(String key, String value) =>
      _db.into(_db.settings).insertOnConflictUpdate(
            SettingsCompanion.insert(key: key, value: value),
          );

  Stream<int> watchSigFigs() =>
      _watch(_sigFigsKey).map((v) => int.tryParse(v ?? '') ?? 6);

  Future<void> setSigFigs(int value) =>
      _set(_sigFigsKey, value.clamp(2, 12).toString());

  Stream<ThemeChoice> watchTheme() => _watch(_themeKey).map(
        (v) => ThemeChoice.values.asNameMap()[v] ?? ThemeChoice.dark,
      );

  Future<void> setTheme(ThemeChoice choice) => _set(_themeKey, choice.name);
}
```

- [ ] **Step 5: Run the tests and the analyzer**

Run: `cd app && flutter test test/data && flutter analyze`
Expected: all PASS, `No issues found!`

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat(app): add snapshot history and settings repositories"
```
