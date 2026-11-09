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
      for (final s in [
        '',
        ' ',
        '-',
        '+',
        '.',
        '1e',
        '1e-',
        'e5',
        '1.2.3',
        'abc',
      ]) {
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
      expect(
        formatWithUncertainty(0.0201203059, 0.0000245649),
        '0.020120 ± 0.000025',
      );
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
      expect(
        formatWithUncertainty(273.150371, 0, exactSigFigs: 9),
        '273.150371',
      );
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
