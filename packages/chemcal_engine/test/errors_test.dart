import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

void main() {
  test('every engine error is a ChemCalError carrying its message', () {
    const errors = <ChemCalError>[
      DimensionError('cannot add kg to m'),
      UnitError('unknown unit "flurbs"'),
      FormulaSyntaxError('unexpected ")" at position 4'),
      UnknownElementError('unknown element "Xx" at position 0'),
      EvaluationError('ln of non-positive value'),
      SolverError('no sign change in bracket'),
      LimitExceededError('expression exceeds 2000 nodes'),
    ];
    for (final e in errors) {
      expect(e, isA<ChemCalError>());
      expect(e.message, isNotEmpty);
      expect(e.toString(), contains(e.message));
    }
  });

  test('toString names the error type', () {
    expect(
      const DimensionError('cannot add kg to m').toString(),
      'DimensionError: cannot add kg to m',
    );
  });
}
