import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  final registry = UnitRegistry.standard();

  Unit parse(String s) => parseUnitExpression(s, registry);

  test('parses a bare symbol', () {
    expect(parse('kg').dimension, Dimension.mass);
    expect(parse('kg').factor, closeTo(1, 1e-15));
  });

  test('parses an SI prefix', () {
    expect(parse('km').factor, closeTo(1000, 1e-12));
    expect(parse('mm').factor, closeTo(1e-3, 1e-18));
    expect(parse('MPa').factor, closeTo(1e6, 1e-6));
    expect(parse('kJ').factor, closeTo(1000, 1e-9));
  });

  test('parses a trailing digit as an exponent, as engineers write it', () {
    final density = parse('kg/m3');
    expect(density.dimension, Dimension.mass / Dimension.length.pow(3));
    expect(density.toSi(1000), closeTo(1000, 1e-9));
  });

  test('parses an explicit caret exponent', () {
    expect(parse('m^3').dimension, Dimension.length.pow(3));
    expect(parse('s^-1').dimension, Dimension.time.pow(-1));
  });

  test('parses a product with either separator', () {
    expect(parse('Pa*s').dimension, parse('Pa·s').dimension);
  });

  test('parses a parenthesised denominator', () {
    // specific heat capacity
    final cp = parse('kJ/(kg*K)');
    expect(
      cp.dimension,
      Dimension.length.pow(2) / Dimension.time.pow(2) / Dimension.temperature,
    );
    expect(cp.toSi(4.18), closeTo(4180, 1e-6));
  });

  test('treats successive divisions left-associatively', () {
    // W/m/K must equal W/(m*K)
    expect(parse('W/m/K').dimension, parse('W/(m*K)').dimension);
    expect(parse('W/m/K').factor, closeTo(parse('W/(m*K)').factor, 1e-15));
  });

  test('parses dimensionless 1', () {
    expect(parse('1').dimension.isDimensionless, isTrue);
    expect(parse('-').dimension.isDimensionless, isTrue);
  });

  test('names an unknown unit in the error', () {
    expect(
      () => parse('kg/flurbs'),
      throwsA(
        isA<UnitError>()
            .having((e) => e.message, 'message', contains('flurbs')),
      ),
    );
  });

  test('reports an unbalanced parenthesis', () {
    expect(() => parse('kJ/(kg*K'), throwsA(isA<UnitError>()));
  });

  test('rejects an affine unit inside a compound expression', () {
    // kJ/(kg*degC) is ill-formed; the delta form is the correct one.
    expect(() => parse('kJ/(kg*°C)'), throwsA(isA<UnitError>()));
    expect(parse('kJ/(kg*Δ°C)').dimension, parse('kJ/(kg*K)').dimension);
  });

  test('an affine unit alone is fine', () {
    expect(parse('°C').isAffine, isTrue);
  });

  test('longer prefixes win over shorter ones', () {
    expect(parse('dam').factor, closeTo(10, 1e-12));
    expect(parse('dm').factor, closeTo(0.1, 1e-12));
  });

  test('a prefix is never stripped when the whole symbol is known', () {
    // `min` must stay minutes, `cd` candela, `t` tonne.
    expect(parse('min').dimension, Dimension.time);
    expect(parse('min').factor, closeTo(60, 1e-12));
    expect(parse('cd').dimension, Dimension.luminous);
    expect(parse('t').factor, closeTo(1000, 1e-12));
  });
}
