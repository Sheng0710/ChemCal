import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  test('base dimensions store exponent 1 as 2 half-units', () {
    expect(Dimension.mass.massHalf, 2);
    expect(Dimension.mass.lengthHalf, 0);
  });

  test('multiplication adds exponents', () {
    // force = mass * length / time^2
    final force = Dimension.mass * Dimension.length / Dimension.time.pow(2);
    expect(force.massHalf, 2);
    expect(force.lengthHalf, 2);
    expect(force.timeHalf, -4);
  });

  test('division subtracts exponents', () {
    final density = Dimension.mass / Dimension.length.pow(3);
    expect(density.massHalf, 2);
    expect(density.lengthHalf, -6);
  });

  test('dividing a dimension by itself is dimensionless', () {
    final ratio = Dimension.length / Dimension.length;
    expect(ratio.isDimensionless, isTrue);
    expect(ratio, Dimension.dimensionless);
  });

  test('half-integer powers are representable, for sqrt in correlations', () {
    final rootLength = Dimension.length.pow(0.5);
    expect(rootLength.lengthHalf, 1);
    expect(rootLength * rootLength, Dimension.length);
  });

  test('non-representable power on a dimensional quantity is rejected', () {
    expect(
      () => Dimension.length.pow(0.8),
      throwsA(isA<DimensionError>()
          .having((e) => e.message, 'message', contains('0.8'))),
    );
  });

  test('any power of a dimensionless quantity is allowed', () {
    // Re^0.8 in Dittus-Boelter: the base is dimensionless.
    expect(Dimension.dimensionless.pow(0.8), Dimension.dimensionless);
    expect(Dimension.dimensionless.pow(-1.37), Dimension.dimensionless);
  });

  test('equality is by value', () {
    expect(const Dimension(mass: 2, length: -6),
        const Dimension(mass: 2, length: -6));
    expect(const Dimension(mass: 2, length: -6).hashCode,
        const Dimension(mass: 2, length: -6).hashCode);
    expect(const Dimension(mass: 2), isNot(const Dimension(length: 2)));
  });

  test('symbolic rendering is readable', () {
    expect(Dimension.dimensionless.symbolic, '1');
    expect(Dimension.mass.symbolic, 'kg');
    expect((Dimension.mass / Dimension.length.pow(3)).symbolic, 'kg·m^-3');
    expect(Dimension.length.pow(0.5).symbolic, 'm^0.5');
  });
}
