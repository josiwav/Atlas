import 'calendar.dart';

enum WorkState {
  pending('Pendiente'),
  inProgress('En curso'),
  ready('Lista');

  const WorkState(this.label);
  final String label;
}

enum Delivery {
  delivered('Entregada'),
  returned('Devuelta');

  const Delivery(this.label);
  final String label;
}

class Activity {
  const Activity({
    required this.id,
    required this.enrollmentId,
    required this.course,
    required this.title,
    required this.instructions,
    required this.deadline,
    required this.type,
    required this.priority,
    required this.estimate,
    required this.state,
    required this.canceled,
    required this.delivery,
  });

  final int id;
  final String enrollmentId;
  final String course;
  final String title;
  final String? instructions;
  final Deadline? deadline;
  final String type;
  final int priority;
  final int? estimate;
  final WorkState state;
  final bool canceled;
  final Delivery? delivery;

  bool overdue(DateTime now) =>
      !canceled &&
      delivery != Delivery.delivered &&
      (deadline?.passed(now) ?? false);
}

class Submission {
  const Submission(this.kind, this.occurredAt, this.note, this.late);
  final Delivery kind;
  final DateTime occurredAt;
  final String? note;
  final bool late;
}

class Subtask {
  const Subtask(this.id, this.title, this.complete);
  final int id;
  final String title;
  final bool complete;
}

class InboxItem {
  const InboxItem(this.id, this.text, this.classified, this.archived);
  final int id;
  final String text;
  final bool classified;
  final bool archived;
}
