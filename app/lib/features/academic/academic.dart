String civilDate(DateTime value) {
  final year = value.year.toString().padLeft(4, '0');
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

class AcademicInputException implements Exception {
  const AcademicInputException(this.message);
  final String message;
}

String requiredText(String value, String label) {
  final text = value.trim();
  if (text.isEmpty) throw AcademicInputException('Completa $label.');
  return text;
}

String? optionalText(String? value) {
  final text = value?.trim();
  return text == null || text.isEmpty ? null : text;
}

class Program {
  const Program({
    required this.id,
    required this.name,
    this.institution,
    this.regime,
    this.modality,
    this.shift,
  });

  final String id;
  final String name;
  final String? institution;
  final String? regime;
  final String? modality;
  final String? shift;
}

class Period {
  const Period({
    required this.id,
    required this.programId,
    required this.name,
    required this.kind,
    required this.start,
    required this.end,
    required this.archived,
  });

  final String id;
  final String programId;
  final String name;
  final String kind;
  final String start;
  final String end;
  final bool archived;
}

class CourseDefinition {
  const CourseDefinition({
    required this.id,
    required this.title,
    this.code,
    this.credits,
  });

  final String id;
  final String title;
  final String? code;
  final String? credits;
}

class Enrollment {
  const Enrollment({
    required this.id,
    required this.course,
    required this.periodId,
    required this.attempt,
    required this.state,
    this.teacher,
    this.contact,
  });

  final String id;
  final CourseDefinition course;
  final String periodId;
  final int attempt;
  final String state;
  final String? teacher;
  final String? contact;
}

class StudyWindow {
  StudyWindow(this.weekday, this.start, this.end) {
    if (weekday < 1 || weekday > 7 || start < 0 || start >= end || end > 1440) {
      throw const AcademicInputException(
        'Revisa el día y las horas del intervalo.',
      );
    }
  }

  final int weekday;
  final int start;
  final int end;
}

class AcademicSnapshot {
  const AcademicSnapshot({
    required this.programs,
    required this.periods,
    required this.courses,
    required this.enrollments,
    required this.activeProgram,
    required this.activePeriod,
    required this.profileName,
    required this.methods,
    required this.availability,
  });

  final List<Program> programs;
  final List<Period> periods;
  final List<CourseDefinition> courses;
  final List<Enrollment> enrollments;
  final Program? activeProgram;
  final Period? activePeriod;
  final String? profileName;
  final List<String> methods;
  final List<StudyWindow> availability;
}
