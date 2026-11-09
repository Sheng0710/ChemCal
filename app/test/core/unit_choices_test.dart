import 'package:chemcal/core/unit_choices.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final registry = UnitRegistry.standard();
  List<String> choices(String declared) => unitChoicesFor(declared, registry);

  test('the declared unit comes first, even when not in the common list', () {
    expect(choices('kJ/(kg*K)').first, 'kJ/(kg*K)');
  });

  test('pressure offers the units engineers use', () {
    expect(
      choices('Pa'),
      containsAll(['Pa', 'kPa', 'MPa', 'bar', 'atm', 'psi']),
    );
  });

  test('every choice has the declared dimension', () {
    final base = registry.parse('kg/m3').dimension;
    for (final c in choices('kg/m3')) {
      expect(registry.parse(c).dimension, base, reason: c);
    }
  });

  test('choices are unique', () {
    final list = choices('m');
    expect(list.toSet().length, list.length);
  });

  test('an absolute temperature never offers a difference unit', () {
    final list = choices('K');
    expect(list, containsAll(['K', '°C', '°F']));
    expect(list.where((c) => c.contains('Δ')), isEmpty);
  });

  test('a temperature difference never offers an absolute affine unit', () {
    final list = choices('Δ°C');
    expect(list, containsAll(['Δ°C', 'ΔK', 'Δ°F']));
    expect(list, isNot(contains('°C')));
    expect(list, isNot(contains('°F')));
  });

  test('a dimensionless variable offers no angle units', () {
    expect(choices('1'), ['1']);
  });

  test('an angle offers degrees and radians', () {
    expect(choices('deg'), containsAll(['deg', 'rad']));
  });
}
