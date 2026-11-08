import 'dart:math' as math;

import 'dimension.dart';
import 'quantity.dart';

/// A named physical or mathematical constant.
class PhysicalConstant {
  const PhysicalConstant(this.symbol, this.name, this.value, this.unitText);
  final String symbol;
  final String name;
  final Quantity value;
  final String unitText;
}

/// CODATA 2022 values. Every constant listed here is exact by the 2019 SI
/// definitions, or derived only from exact constants, so each carries zero
/// uncertainty. The engine represents that honestly; it does not invent a
/// tolerance.
final Map<String, PhysicalConstant> physicalConstants = {
  for (final c in <PhysicalConstant>[
    PhysicalConstant(
      'R',
      'Molar gas constant',
      Quantity.exact(
        8.314462618,
        const Dimension(
            mass: 2, length: 4, time: -4, amount: -2, temperature: -2),
      ),
      'J/(mol·K)',
    ),
    PhysicalConstant(
      'N_A',
      'Avogadro constant',
      Quantity.exact(6.02214076e23, const Dimension(amount: -2)),
      'mol^-1',
    ),
    PhysicalConstant(
      'k_B',
      'Boltzmann constant',
      Quantity.exact(
        1.380649e-23,
        const Dimension(mass: 2, length: 4, time: -4, temperature: -2),
      ),
      'J/K',
    ),
    PhysicalConstant(
      'F',
      'Faraday constant',
      Quantity.exact(
        96485.33212331001,
        const Dimension(current: 2, time: 2, amount: -2),
      ),
      'C/mol',
    ),
    PhysicalConstant(
      'sigma_SB',
      'Stefan–Boltzmann constant',
      Quantity.exact(
        5.670374419e-8,
        const Dimension(mass: 2, time: -6, temperature: -8),
      ),
      'W/(m²·K⁴)',
    ),
    PhysicalConstant(
      'g0',
      'Standard acceleration of gravity',
      Quantity.exact(9.80665, const Dimension(length: 2, time: -4)),
      'm/s²',
    ),
    PhysicalConstant('pi', 'Pi', Quantity.exact(math.pi), '1'),
    PhysicalConstant('e', "Euler's number", Quantity.exact(math.e), '1'),
  ])
    c.symbol: c,
};
