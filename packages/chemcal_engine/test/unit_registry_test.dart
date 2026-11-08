import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  final registry = UnitRegistry.standard();

  test('knows the SI base units', () {
    for (final symbol in ['kg', 'm', 's', 'mol', 'K', 'A', 'cd']) {
      final unit = registry.lookup(symbol);
      expect(unit, isNotNull, reason: 'missing $symbol');
      expect(unit!.factor, closeTo(1, 1e-15));
    }
  });

  test('knows the derived units engineers actually type', () {
    const expected = {
      'N': Dimension(mass: 2, length: 2, time: -4),
      'Pa': Dimension(mass: 2, length: -2, time: -4),
      'J': Dimension(mass: 2, length: 4, time: -4),
      'W': Dimension(mass: 2, length: 4, time: -6),
      'L': Dimension(length: 6),
      'bar': Dimension(mass: 2, length: -2, time: -4),
      'atm': Dimension(mass: 2, length: -2, time: -4),
      'psi': Dimension(mass: 2, length: -2, time: -4),
      'min': Dimension(time: 2),
      'h': Dimension(time: 2),
      'g': Dimension(mass: 2),
      't': Dimension(mass: 2),
      'cP': Dimension(mass: 2, length: -2, time: -2),
      'poise': Dimension(mass: 2, length: -2, time: -2),
    };
    expected.forEach((symbol, dimension) {
      final unit = registry.lookup(symbol);
      expect(unit, isNotNull, reason: 'missing $symbol');
      expect(unit!.dimension, dimension, reason: 'wrong dimension for $symbol');
    });
  });

  test('conversion factors are right for the pressure units', () {
    expect(registry.lookup('bar')!.toSi(1), closeTo(1e5, 1e-9));
    expect(registry.lookup('atm')!.toSi(1), closeTo(101325, 1e-9));
    expect(registry.lookup('psi')!.toSi(1), closeTo(6894.757293168361, 1e-6));
    expect(registry.lookup('kPa')!.toSi(1), closeTo(1000, 1e-9));
  });

  test('conversion factors are right for the volume and flow units', () {
    expect(registry.lookup('L')!.toSi(1), closeTo(1e-3, 1e-18));
    expect(registry.lookup('mL')!.toSi(1), closeTo(1e-6, 1e-21));
    expect(registry.parse('m3/h').toSi(3600), closeTo(1, 1e-12));
  });

  test('viscosity units convert correctly', () {
    // 1 cP = 1 mPa.s = 1e-3 Pa.s
    expect(registry.lookup('cP')!.toSi(1), closeTo(1e-3, 1e-18));
    expect(registry.lookup('poise')!.toSi(1), closeTo(0.1, 1e-15));
  });

  test('degrees convert to radians', () {
    expect(
        registry.lookup('deg')!.toSi(180), closeTo(3.141592653589793, 1e-12));
  });

  test('unitsFor offers every unit of a dimension, for a UI dropdown', () {
    final pressures = registry.unitsFor(
      const Dimension(mass: 2, length: -2, time: -4),
    );
    expect(pressures.map((u) => u.symbol), containsAll(['Pa', 'bar', 'psi']));
  });

  test('registering a unit makes it and its aliases findable', () {
    final r = UnitRegistry.standard()
      ..register(
        const Unit(
            symbol: 'bbl',
            dimension: Dimension(length: 6),
            factor: 0.158987294928),
        aliases: ['barrel'],
      );
    expect(r.lookup('bbl')!.factor, closeTo(0.158987294928, 1e-15));
    expect(r.lookup('barrel')!.symbol, 'bbl');
  });

  test('lookup returns null rather than throwing for an unknown symbol', () {
    expect(registry.lookup('flurbs'), isNull);
  });
}
