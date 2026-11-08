import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  String round(String s) => parseExpression(s).toSource();

  group('literals and names', () {
    test('numbers, including engineering notation', () {
      expect((parseExpression('3.2e-5') as NumberLit).value, 3.2e-5);
      expect((parseExpression('.5') as NumberLit).value, 0.5);
      expect((parseExpression('1E3') as NumberLit).value, 1000);
    });

    test('identifiers allow underscores, digits and Greek letters', () {
      expect((parseExpression('N_A') as VarRef).name, 'N_A');
      expect((parseExpression('T2') as VarRef).name, 'T2');
      expect((parseExpression('ρ') as VarRef).name, 'ρ');
    });

    test('string literals in either quote style', () {
      expect((parseExpression('"H2SO4"') as StringLit).value, 'H2SO4');
      expect((parseExpression("'NaCl'") as StringLit).value, 'NaCl');
    });
  });

  group('precedence and associativity', () {
    test('multiplication binds tighter than addition', () {
      expect(round('a + b * c'), '(a + (b * c))');
    });

    test('subtraction and division are left-associative', () {
      expect(round('a - b - c'), '((a - b) - c)');
      expect(round('a / b / c'), '((a / b) / c)');
    });

    test('exponentiation is right-associative', () {
      expect(round('a ^ b ^ c'), '(a ^ (b ^ c))');
    });

    test('unary minus binds looser than exponentiation', () {
      expect(round('-x ^ 2'), '(-(x ^ 2))');
    });

    test('a negative exponent parses', () {
      expect(round('x ^ -1'), '(x ^ (-1))');
    });

    test('parentheses override precedence', () {
      expect(round('(a + b) * c'), '((a + b) * c)');
    });

    test('unary plus is accepted and dropped', () {
      expect(round('+a'), 'a');
    });
  });

  group('calls', () {
    test('a function call with arguments', () {
      final call = parseExpression('max(a, b)') as Call;
      expect(call.name, 'max');
      expect(call.args, hasLength(2));
    });

    test('a chemistry call with a string argument', () {
      final call = parseExpression('MW("H2SO4")') as Call;
      expect(call.name, 'MW');
      expect((call.args.single as StringLit).value, 'H2SO4');
    });

    test('a call with no arguments', () {
      expect((parseExpression('f()') as Call).args, isEmpty);
    });
  });

  group('characters pasted from documents', () {
    test('× and · multiply; the Unicode minus subtracts', () {
      expect(round('a × b'), '(a * b)');
      expect(round('a · b'), '(a * b)');
      expect(round('a − b'), '(a - b)');
    });
  });

  group('equations', () {
    test('split on a single equals sign', () {
      final eq = parseEquation('Re = rho * v * D / mu');
      expect(eq.lhs.toSource(), 'Re');
      expect(eq.identifiers, {'Re', 'rho', 'v', 'D', 'mu'});
    });

    test('count occurrences of a name on both sides', () {
      final eq =
          parseEquation('1/sqrt(f) = -2*log10(e/3.7 + 2.51/(Re*sqrt(f)))');
      expect(eq.occurrences('f'), 2);
      expect(eq.occurrences('Re'), 1);
    });

    test('an equation needs exactly one equals sign', () {
      expect(() => parseEquation('a + b'), throwsA(isA<FormulaSyntaxError>()));
      expect(
          () => parseEquation('a = b = c'), throwsA(isA<FormulaSyntaxError>()));
    });

    test('a bare expression may not contain an equals sign', () {
      expect(
          () => parseExpression('a = b'), throwsA(isA<FormulaSyntaxError>()));
    });
  });

  group('malformed input names the problem and its position', () {
    test('a missing closing parenthesis', () {
      expect(
        () => parseExpression('(a + b'),
        throwsA(isA<FormulaSyntaxError>()
            .having((e) => e.message, 'message', contains(')'))),
      );
    });

    test('a dangling operator', () {
      expect(() => parseExpression('a +'), throwsA(isA<FormulaSyntaxError>()));
    });

    test('two operands with no operator between them', () {
      // Implicit multiplication is refused: `2x` is ambiguous with
      // identifiers such as `x2`, and guessing is how wrong numbers happen.
      expect(
        () => parseExpression('2 x'),
        throwsA(isA<FormulaSyntaxError>()
            .having((e) => e.message, 'message', contains('operator'))),
      );
    });

    test('an unknown character', () {
      expect(
        () => parseExpression('a # b'),
        throwsA(isA<FormulaSyntaxError>()
            .having((e) => e.message, 'message', contains('#'))),
      );
    });

    test('an unterminated string', () {
      expect(() => parseExpression('MW("H2O)'),
          throwsA(isA<FormulaSyntaxError>()));
    });

    test('an empty expression', () {
      expect(() => parseExpression('   '), throwsA(isA<FormulaSyntaxError>()));
    });
  });

  group('limits', () {
    test('runaway nesting is refused before the stack overflows', () {
      final deep = '${'(' * 500}x${')' * 500}';
      expect(() => parseExpression(deep), throwsA(isA<LimitExceededError>()));
    });

    test('an enormous expression is refused', () {
      final huge = List.filled(3000, 'x').join(' + ');
      expect(() => parseExpression(huge), throwsA(isA<LimitExceededError>()));
    });

    test('a long but reasonable expression is accepted', () {
      final ok = List.filled(500, 'x').join(' + ');
      expect(parseExpression(ok).size, 999);
    });
  });
}
