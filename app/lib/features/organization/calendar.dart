import 'package:timezone/timezone.dart' as tz;

import '../academic/academic.dart';

DateTime localMinute(DateTime civil, int minute, String zone) {
  final location = tz.getLocation(zone);
  return tz.TZDateTime(
    location,
    civil.year,
    civil.month,
    civil.day,
    minute ~/ 60,
    minute % 60,
  );
}

DateTime addCivilDays(DateTime date, int days) =>
    DateTime.utc(date.year, date.month, date.day + days);

class Deadline {
  const Deadline({
    required this.value,
    required this.zone,
    required this.civil,
  });
  final String value;
  final String zone;
  final bool civil;

  DateTime get boundary {
    if (!civil) return DateTime.parse(value).toUtc();
    final date = addCivilDays(DateTime.parse(value), 1);
    return localMinute(date, 0, zone).toUtc();
  }

  bool passed(DateTime instant) {
    final comparison = instant.toUtc().compareTo(boundary);
    return civil ? comparison >= 0 : comparison > 0;
  }
}

class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.kind,
    required this.day,
    required this.minute,
    required this.duration,
    required this.allDay,
    required this.zone,
    this.until,
  });

  final int id;
  final String title;
  final String kind;
  final String day;
  final int minute;
  final int duration;
  final bool allDay;
  final String zone;
  final String? until;
}

class EventOverride {
  const EventOverride(
    this.originalDay,
    this.replacementDay,
    this.replacementMinute,
  );
  final String originalDay;
  final String? replacementDay;
  final int? replacementMinute;
}

class Occurrence {
  const Occurrence(this.event, this.key, this.start, this.end);
  final CalendarEvent event;
  final String key;
  final DateTime start;
  final DateTime end;
}

List<Occurrence> expandCalendar(
  CalendarEvent event,
  List<EventOverride> exceptions,
  DateTime from,
  DateTime to,
) {
  if (!to.isAfter(from) || to.difference(from).inDays > 366) {
    throw const AcademicInputException(
      'Consulta un intervalo de hasta un año.',
    );
  }
  final location = tz.getLocation(event.zone);
  final startInZone = tz.TZDateTime.from(from, location);
  final searchStart = addCivilDays(startInZone, -(event.duration ~/ 1440) - 2);
  final endInZone = tz.TZDateTime.from(to, location);
  final searchEnd = addCivilDays(endInZone, 1);
  final origin = DateTime.parse('${event.day}T00:00:00Z');
  final last = event.until == null
      ? origin
      : DateTime.parse('${event.until}T00:00:00Z');
  final overridden = {
    for (final exception in exceptions) exception.originalDay,
  };
  final results = <Occurrence>[];

  void append(String key, DateTime day, int minute) {
    final starts = localMinute(day, minute, event.zone);
    final ends = event.allDay
        ? localMinute(addCivilDays(day, event.duration ~/ 1440), 0, event.zone)
        : starts.add(Duration(minutes: event.duration));
    if (starts.isBefore(to) && ends.isAfter(from)) {
      results.add(Occurrence(event, key, starts, ends));
    }
  }

  if (event.until == null) {
    if (!overridden.contains(event.day)) {
      append(event.day, origin, event.minute);
    }
  } else {
    final elapsed = searchStart.difference(origin).inDays;
    var day = addCivilDays(origin, elapsed <= 0 ? 0 : (elapsed ~/ 7) * 7);
    while (!day.isAfter(last) && day.isBefore(searchEnd)) {
      final key = civilDate(day);
      if (!overridden.contains(key)) append(key, day, event.minute);
      day = addCivilDays(day, 7);
    }
  }

  for (final exception in exceptions) {
    final replacement = exception.replacementDay;
    if (replacement != null) {
      append(
        exception.originalDay,
        DateTime.parse(replacement),
        exception.replacementMinute!,
      );
    }
  }
  results.sort((a, b) => a.start.compareTo(b.start));
  return results;
}

bool overlaps(Occurrence first, Occurrence second) =>
    first.start.isBefore(second.end) && second.start.isBefore(first.end);
