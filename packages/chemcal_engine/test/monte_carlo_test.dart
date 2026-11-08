import 'dart:math' as math;

import 'package:chemcal_engine/chemcal_engine.dart';
import 'package:test/test.dart';

const int samples = 200000;

double _std(List<double> xs) {
  final mean = xs.reduce((a, b) => a + b) / xs.length;
  var sum = 0.0;
  for (final x in xs) {
    sum += (x - mean) * (x - mean);
  }
  return math.sqrt(sum / (xs.length - 1));
}

/// Checks the analytic uncertainty against a Monte Carlo estimate.
void verify(
  String label,
  Formula formula,
  String unknown,
  Map<String, InputValue> inputs, {
  int sampleCount = samples,
}) {
  test(label, () {
    final analytic = solveFormula(formula, unknown, inputs).uncertainty;
    final random = math.Random(42);
    double normal() {
      // Box–Muller.
      final u1 = 1 - random.nextDouble();
      final u2 = random.nextDouble();
      return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
    }

    final outputs = <double>[];
    for (var i = 0; i < sampleCount; i++) {
      final drawn = {
        for (final e in inputs.entries)
          e.key: InputValue(
            e.value.value + e.value.uncertainty * normal(),
            unit: e.value.unit,
          ),
      };
      outputs.add(solveFormula(formula, unknown, drawn).value);
    }
    final empirical = _std(outputs);
    expect(
      analytic,
      closeTo(empirical, empirical * 0.03),
      reason: 'analytic $analytic vs Monte Carlo $empirical',
    );
  });
}

void main() {
  verify(
    'Reynolds number',
    Formula.parse(
      name: 'Re',
      source: 'Re = rho * v * D / mu',
      variables: const [
        VariableSpec(symbol: 'Re', unit: '1'),
        VariableSpec(symbol: 'rho', unit: 'kg/m3'),
        VariableSpec(symbol: 'v', unit: 'm/s'),
        VariableSpec(symbol: 'D', unit: 'm'),
        VariableSpec(symbol: 'mu', unit: 'Pa*s'),
      ],
    ),
    'Re',
    const {
      'rho': InputValue(998, uncertainty: 2),
      'v': InputValue(2, uncertainty: 0.02),
      'D': InputValue(0.05, uncertainty: 0.0002),
      'mu': InputValue(0.001, uncertainty: 0.00001),
    },
  );

  verify(
    'repeated variable: x appears twice',
    Formula.parse(
      name: 'square',
      source: 'y = x * x + x',
      variables: const [
        VariableSpec(symbol: 'y', unit: '1'),
        VariableSpec(symbol: 'x', unit: '1'),
      ],
    ),
    'y',
    const {'x': InputValue(3, uncertainty: 0.03)},
  );

  verify(
    'logarithm and exponential',
    Formula.parse(
      name: 'Arrhenius',
      source: 'k = A * exp(-Ea / (R * T))',
      variables: const [
        VariableSpec(symbol: 'k', unit: 's^-1'),
        VariableSpec(symbol: 'A', unit: 's^-1'),
        VariableSpec(symbol: 'Ea', unit: 'J/mol'),
        VariableSpec(symbol: 'T', unit: 'K'),
      ],
    ),
    'k',
    const {
      'A': InputValue(1e10, uncertainty: 5e7),
      'Ea': InputValue(50000, uncertainty: 250),
      'T': InputValue(350, uncertainty: 1),
    },
  );

  verify(
    'temperature entered in degrees Celsius',
    Formula.parse(
      name: 'Ideal gas',
      source: 'P * V = n * R * T',
      variables: const [
        VariableSpec(symbol: 'P', unit: 'Pa'),
        VariableSpec(symbol: 'V', unit: 'm3'),
        VariableSpec(symbol: 'n', unit: 'mol'),
        VariableSpec(symbol: 'T', unit: 'K'),
      ],
    ),
    'P',
    const {
      'V': InputValue(0.0224, uncertainty: 0.0001),
      'n': InputValue(1, uncertainty: 0.005),
      'T': InputValue(25, uncertainty: 0.5, unit: '°C'),
    },
  );

  verify(
    'implicit equation solved numerically (Colebrook)',
    Formula.parse(
      name: 'Colebrook',
      source: '1/sqrt(f) = -2 * log10(eps/(3.7*D) + 2.51/(Re*sqrt(f)))',
      variables: const [
        VariableSpec(symbol: 'f', unit: '1', defaultValue: 0.02),
        VariableSpec(symbol: 'eps', unit: 'm'),
        VariableSpec(symbol: 'D', unit: 'm'),
        VariableSpec(symbol: 'Re', unit: '1'),
      ],
    ),
    'f',
    const {
      'eps': InputValue(4.5e-5, uncertainty: 4.5e-7),
      'D': InputValue(0.1, uncertainty: 0.0005),
      'Re': InputValue(1e5, uncertainty: 1000),
    },
    // Each sample runs a numeric solve; fewer samples keep the suite fast
    // while sampling error (about 0.5% here) stays well inside 3%.
    sampleCount: 20000,
  );
}
