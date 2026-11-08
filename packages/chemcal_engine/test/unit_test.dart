import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  group('multiplicative units', () {
    test('convert a display value into SI', () {
      const km = Unit(
        symbol: 'km',
        dimension: Dimension.length,
        factor: 1000,
      );
      expect(km.toSi(2), closeTo(2000, 1e-12));
      expect(km.fromSi(2000), closeTo(2, 1e-12));
      expect(km.isAffine, isFalse);
    });

    test('scale uncertainty by the factor', () {
      const km = Unit(
        symbol: 'km',
        dimension: Dimension.length,
        factor: 1000,
      );
      expect(km.uncertaintyToSi(0.5), closeTo(500, 1e-12));
    });

    test('round-trip is lossless', () {
      const psi = Unit(
        symbol: 'psi',
        dimension: Dimension(mass: 2, length: -2, time: -4),
        factor: 6894.757293168361,
      );
      for (final v in [0.0, 1.0, 14.6959, 1e-6, 1e6]) {
        expect(psi.fromSi(psi.toSi(v)), closeTo(v, v.abs() * 1e-12 + 1e-15));
      }
    });
  });

  group('affine temperature', () {
    test('celsius converts by offset, not just factor', () {
      expect(Unit.celsius.toSi(25), closeTo(298.15, 1e-12));
      expect(Unit.celsius.toSi(0), closeTo(273.15, 1e-12));
      expect(Unit.celsius.fromSi(373.15), closeTo(100, 1e-12));
      expect(Unit.celsius.isAffine, isTrue);
    });

    test('fahrenheit converts correctly at both reference points', () {
      expect(Unit.fahrenheit.toSi(32), closeTo(273.15, 1e-10));
      expect(Unit.fahrenheit.toSi(212), closeTo(373.15, 1e-10));
      expect(Unit.fahrenheit.fromSi(273.15), closeTo(32, 1e-10));
    });

    test('an uncertainty in celsius is NOT shifted by the offset', () {
      // A reading of 25 +/- 1 degC is 298.15 +/- 1 K. Applying the offset
      // to the uncertainty would give 274.15 K, which is nonsense. This is
      // the single most common bug in engineering calculators.
      expect(Unit.celsius.uncertaintyToSi(1), closeTo(1, 1e-12));
      expect(Unit.fahrenheit.uncertaintyToSi(1.8), closeTo(1, 1e-10));
    });

    test('toQuantity converts value and uncertainty consistently', () {
      final q = Unit.celsius.toQuantity(25, id: 1, displayUncertainty: 0.5);
      expect(q.value, closeTo(298.15, 1e-12));
      expect(q.standardUncertainty, closeTo(0.5, 1e-12));
      expect(q.dimension, Dimension.temperature);
    });
  });

  group('delta temperature units', () {
    test('a delta unit ignores the offset', () {
      expect(Unit.deltaCelsius.toSi(10), closeTo(10, 1e-12));
      expect(Unit.deltaFahrenheit.toSi(9), closeTo(5, 1e-10));
      expect(Unit.deltaCelsius.isAffine, isFalse);
    });

    test('a delta unit is marked as such', () {
      expect(Unit.deltaCelsius.isDelta, isTrue);
      expect(Unit.celsius.isDelta, isFalse);
    });
  });

  group('affine units cannot be combined', () {
    test('multiplying by an affine unit is rejected by name', () {
      expect(
        () => Unit.celsius * Unit.one,
        throwsA(
          isA<UnitError>()
              .having((e) => e.message, 'message', contains('°C')),
        ),
      );
    });

    test('dividing by an affine unit is rejected', () {
      // kJ/(kg*degC) is a common but ill-formed way to write a specific
      // heat capacity; the correct compound unit uses delta degC.
      expect(() => Unit.one / Unit.celsius, throwsA(isA<UnitError>()));
    });

    test('raising an affine unit to a power is rejected', () {
      expect(() => Unit.celsius.pow(2), throwsA(isA<UnitError>()));
    });

    test('delta temperature units CAN be combined', () {
      final specificHeat = Unit.one / Unit.deltaCelsius;
      expect(specificHeat.dimension, Dimension.temperature.pow(-1));
    });
  });

  test('compound units multiply factors and dimensions', () {
    const km = Unit(symbol: 'km', dimension: Dimension.length, factor: 1000);
    const hour = Unit(symbol: 'h', dimension: Dimension.time, factor: 3600);
    final kmPerHour = km / hour;
    expect(kmPerHour.factor, closeTo(1000 / 3600, 1e-15));
    expect(kmPerHour.dimension, Dimension.length / Dimension.time);
    expect(kmPerHour.toSi(36), closeTo(10, 1e-12));
  });
}
