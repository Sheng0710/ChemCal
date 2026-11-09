import 'package:chemcal_catalogue/chemcal_catalogue.dart';
import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

/// Feeds each worked example's expected answer back in as an input and
/// solves for every other variable in turn. The original input must come
/// back. The example test alone only exercises one unknown per entry; this
/// catches branch errors (a squared form picking the wrong root) and solver
/// gaps (a root next to a pole) for every variable a user might solve for.
void main() {
  for (final e in allCatalogueEntries) {
    group(e.id, () {
      final ex = e.example;
      for (final target in ex.inputs.keys) {
        test('solve for $target', () {
          final inputs = <String, InputValue>{
            for (final i in ex.inputs.entries)
              if (i.key != target) i.key: InputValue(i.value.value, unit: i.value.unit),
            ex.unknown: InputValue(ex.expected, unit: ex.unit),
          };
          final want = ex.inputs[target]!;
          final r = solveFormula(e.toFormula(), target, inputs, outputUnit: want.unit);
          expect(r.value, closeTo(want.value, want.value.abs() * 1e-6 + 1e-12),
              reason: '${e.id}: solved $target = ${r.value}, expected ${want.value}');
        });
      }
    });
  }
}
