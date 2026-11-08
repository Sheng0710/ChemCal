/// Base class for every error the engine raises.
///
/// Every message names the offending symbol, unit or term so the UI can
/// show it to the user without reformatting.
abstract class ChemCalError implements Exception {
  const ChemCalError(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Dimensionally invalid operation, e.g. adding a mass to a length.
class DimensionError extends ChemCalError {
  const DimensionError(super.message);
}

/// Unknown or unparseable unit symbol.
class UnitError extends ChemCalError {
  const UnitError(super.message);
}

/// Malformed chemical or mathematical expression text.
class FormulaSyntaxError extends ChemCalError {
  const FormulaSyntaxError(super.message);
}

/// Element symbol not present in the element table.
class UnknownElementError extends ChemCalError {
  const UnknownElementError(super.message);
}

/// Runtime failure while evaluating a well-formed expression,
/// e.g. a domain error or division by zero.
class EvaluationError extends ChemCalError {
  const EvaluationError(super.message);
}

/// The numeric solver could not produce a trustworthy root.
class SolverError extends ChemCalError {
  const SolverError(super.message);
}

/// A structural or iteration guard was exceeded.
class LimitExceededError extends ChemCalError {
  const LimitExceededError(super.message);
}
