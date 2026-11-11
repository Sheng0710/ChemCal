import 'dart:convert';
import 'dart:math';

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter/foundation.dart';

/// 32 lowercase hex characters from a cryptographically secure source.
String newId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

String _string(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is String) return value;
  throw FormatException('the field "$key" is missing or is not text');
}

/// An optional text field: absent or null gives [fallback]; any other type
/// is a format error, never a type cast that escapes as a crash.
String? _optionalString(
  Map<String, Object?> json,
  String key, [
  String? fallback,
]) {
  final value = json[key];
  if (value == null) return fallback;
  if (value is String) return value;
  throw FormatException('the field "$key" must be text');
}

int? _optionalInt(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is int) return value;
  throw FormatException('the field "$key" must be a whole number');
}

double? _optionalDouble(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is num && value.isFinite) return value.toDouble();
  throw FormatException('the field "$key" must be a finite number');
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
    name: _optionalString(json, 'name', '')!,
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
  }) => VariableDoc(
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
  int get hashCode =>
      Object.hash(symbol, name, unit, defaultValue, defaultUncertainty);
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
      category: _optionalString(json, 'category', '')!,
      description: _optionalString(json, 'description', '')!,
      expression: _string(json, 'expression'),
      variables: [
        for (final v in rawVariables)
          if (v is Map<String, Object?>)
            VariableDoc.fromJson(v)
          else
            throw const FormatException('each variable must be an object'),
      ],
      catalogueId: _optionalString(json, 'catalogueId'),
      catalogueVersion: _optionalInt(json, 'catalogueVersion'),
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
  ///
  /// A formula made only of constants (`k_B = R / N_A`) has nothing to
  /// solve for, so it is refused here, where every path that stores or
  /// opens a formula passes.
  Formula toEngine({UnitRegistry? registry}) {
    if (variables.isEmpty) {
      throw const FormulaSyntaxError(
        'the formula needs at least one variable to solve for; it uses only '
        'constants',
      );
    }
    return Formula.parse(
      name: name,
      source: expression,
      variables: [for (final v in variables) v.toSpec()],
      registry: registry,
    );
  }

  FormulaDoc copyWith({
    String? id,
    String? name,
    String? category,
    String? description,
    String? expression,
    List<VariableDoc>? variables,
    String? catalogueId,
    int? catalogueVersion,
  }) => FormulaDoc(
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
  int get hashCode => Object.hash(
    id,
    name,
    category,
    description,
    expression,
    Object.hashAll(variables),
    catalogueId,
    catalogueVersion,
  );
}
