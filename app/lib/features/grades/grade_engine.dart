import '../academic/academic.dart';

enum GradeMode {
  points('Puntos'),
  weights('Ponderaciones'),
  qualitative('Cualitativa');

  const GradeMode(this.label);
  final String label;
}

enum GradeStatus {
  pending('Pendiente'),
  recorded('Registrada'),
  absent('Ausente'),
  exempt('Exenta');

  const GradeStatus(this.label);
  final String label;
}

class Exact implements Comparable<Exact> {
  factory Exact(BigInt numerator, BigInt denominator) {
    if (denominator == BigInt.zero) throw ArgumentError('Denominador cero');
    final divisor = numerator.gcd(denominator);
    final sign = BigInt.from(denominator.sign);
    return Exact._(numerator ~/ divisor * sign, denominator.abs() ~/ divisor);
  }

  Exact._(this.numerator, this.denominator);
  factory Exact.integer(int value) => Exact._(BigInt.from(value), BigInt.one);

  factory Exact.parse(String value) {
    final text = value.trim().replaceAll(',', '.');
    if (text.length > 64 || !RegExp(r'^-?\d+(\.\d+)?$').hasMatch(text)) {
      throw const AcademicInputException('Escribe un número decimal válido.');
    }
    final parts = text.split('.');
    return Exact(
      BigInt.parse(parts.join()),
      BigInt.from(10).pow(parts.length == 1 ? 0 : parts.last.length),
    );
  }

  final BigInt numerator;
  final BigInt denominator;

  Exact operator +(Exact other) => Exact(
    numerator * other.denominator + other.numerator * denominator,
    denominator * other.denominator,
  );
  Exact operator -(Exact other) => Exact(
    numerator * other.denominator - other.numerator * denominator,
    denominator * other.denominator,
  );
  Exact operator *(Exact other) =>
      Exact(numerator * other.numerator, denominator * other.denominator);
  Exact operator /(Exact other) =>
      Exact(numerator * other.denominator, denominator * other.numerator);

  @override
  int compareTo(Exact other) =>
      (numerator * other.denominator).compareTo(other.numerator * denominator);

  String format({int digits = 2}) {
    final scale = BigInt.from(10).pow(digits);
    final expanded = numerator.abs() * scale;
    final units = expanded ~/ denominator;
    final rounded = (expanded % denominator) * BigInt.two >= denominator
        ? units + BigInt.one
        : units;
    final sign = numerator.isNegative && rounded != BigInt.zero ? '-' : '';
    if (digits == 0) return '$sign$rounded';
    return '$sign${rounded ~/ scale}.${(rounded % scale).toString().padLeft(digits, '0')}';
  }
}

final _zero = Exact.integer(0);
final _one = Exact.integer(1);
final _hundred = Exact.integer(100);

class GradeInput {
  const GradeInput({
    required this.status,
    this.maximum,
    this.weight,
    this.value,
    this.label,
  });
  final GradeStatus status;
  final Exact? maximum;
  final int? weight;
  final Exact? value;
  final String? label;
}

class GradeSummary {
  const GradeSummary({
    this.total,
    this.accumulated,
    this.coverage,
    this.performance,
    this.finalGrade,
    this.remaining,
    this.error,
    this.absences = false,
  });
  final Exact? total;
  final Exact? accumulated;
  final Exact? coverage;
  final Exact? performance;
  final Exact? finalGrade;
  final Exact? remaining;
  final String? error;
  final bool absences;

  (Exact, bool, Exact?)? goal(Exact target) {
    final score = accumulated;
    final available = remaining;
    if (score == null ||
        available == null ||
        total == null ||
        target.compareTo(_zero) < 0 ||
        target.compareTo(total!) > 0) {
      return null;
    }
    final delta = target - score;
    final needed = delta.compareTo(_zero) < 0 ? _zero : delta;
    return (
      needed,
      needed.compareTo(available) <= 0,
      available.compareTo(_zero) > 0 ? needed / available * _hundred : null,
    );
  }
}

GradeSummary calculateGrades({
  required GradeMode mode,
  required List<GradeInput> inputs,
  Exact? minimum,
  Exact? maximum,
  bool pointsExempt = false,
}) {
  if (inputs.isEmpty) {
    return const GradeSummary(error: 'No hay componentes de evaluación.');
  }
  if (mode == GradeMode.qualitative) {
    final recorded = inputs
        .where((item) => item.status == GradeStatus.recorded)
        .length;
    return GradeSummary(
      coverage:
          Exact.integer(recorded) / Exact.integer(inputs.length) * _hundred,
    );
  }
  if (mode == GradeMode.weights &&
      (minimum == null ||
          maximum == null ||
          maximum.compareTo(minimum) <= 0 ||
          inputs.any((item) => item.weight == null || item.weight! <= 0) ||
          inputs.fold<int>(0, (sum, item) => sum + item.weight!) != 10000)) {
    return const GradeSummary(
      error: 'Completa los pesos hasta 100 % y revisa la escala.',
    );
  }
  if (inputs.any((item) => item.status == GradeStatus.exempt) &&
      (mode == GradeMode.weights || !pointsExempt)) {
    return const GradeSummary(
      error: 'La exención requiere una regla explícita.',
    );
  }
  var total = _zero;
  var evaluated = _zero;
  var accumulated = _zero;
  for (final item in inputs) {
    final cap = mode == GradeMode.points
        ? item.maximum
        : Exact.integer(item.weight!) / _hundred;
    if (cap == null || cap.compareTo(_zero) <= 0) {
      return const GradeSummary(
        error: 'Cada componente debe tener un máximo o peso positivo.',
      );
    }
    if (item.status == GradeStatus.exempt) continue;
    total += cap;
    if (item.status != GradeStatus.recorded) continue;
    final score = item.value;
    if (score == null) {
      return const GradeSummary(error: 'Falta un valor registrado.');
    }
    final fraction = mode == GradeMode.points
        ? score / cap
        : (score - minimum!) / (maximum! - minimum);
    if (fraction.compareTo(_zero) < 0 || fraction.compareTo(_one) > 0) {
      return const GradeSummary(error: 'Hay valores fuera de la escala.');
    }
    evaluated += cap;
    accumulated += fraction * cap;
  }
  if (total.compareTo(_zero) == 0) {
    return const GradeSummary(error: 'No hay un denominador válido.');
  }
  return GradeSummary(
    total: total,
    accumulated: accumulated,
    coverage: evaluated / total * _hundred,
    performance: evaluated.compareTo(_zero) == 0
        ? null
        : accumulated / evaluated * _hundred,
    finalGrade: evaluated.compareTo(total) == 0 ? accumulated : null,
    remaining: total - evaluated,
    absences: inputs.any((item) => item.status == GradeStatus.absent),
  );
}
