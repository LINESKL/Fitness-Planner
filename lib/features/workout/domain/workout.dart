import 'exercise_log.dart';
import 'set_entry.dart';

/// Упражнение внутри завершённой тренировки.
class WorkoutEntry {
  const WorkoutEntry({required this.exercise, required this.sets});

  final String exercise;
  final List<SetEntry> sets;
}

/// Завершённая тренировка: день программы (или свободная), время и упражнения.
class Workout {
  const Workout({
    required this.id,
    required this.title,
    required this.startedAt,
    required this.finishedAt,
    required this.entries,
    this.templateId,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String? templateId;
  final DateTime startedAt;
  final DateTime finishedAt;
  final List<WorkoutEntry> entries;

  /// Когда изменено пользователем (UTC); при слиянии с облаком побеждает новее.
  final DateTime? updatedAt;

  Workout stamped(DateTime at) => Workout(
    id: id,
    title: title,
    templateId: templateId,
    startedAt: startedAt,
    finishedAt: finishedAt,
    entries: entries,
    updatedAt: at,
  );

  /// Плоские логи для функций истории (`lastTime`, `totalVolume`…).
  List<ExerciseLog> get logs => [
    for (final e in entries)
      ExerciseLog(exercise: e.exercise, date: startedAt, sets: e.sets),
  ];

  Duration get duration => finishedAt.difference(startedAt);

  double get volume => totalVolume(entries.expand((e) => e.sets));

  int get workingSets =>
      entries.expand((e) => e.sets).where((s) => !s.isWarmup).length;
}

/// Плоские логи старого формата → тренировки по календарным дням.
List<Workout> workoutsFromLogs(Iterable<ExerciseLog> logs) => [
  for (final day in workoutsByDay(logs))
    Workout(
      id: 'legacy-${day.first.date.toIso8601String()}',
      title: 'Тренировка',
      startedAt: day.map((l) => l.date).reduce((a, b) => a.isBefore(b) ? a : b),
      finishedAt: day.map((l) => l.date).reduce((a, b) => a.isAfter(b) ? a : b),
      entries: [
        for (final l in day) WorkoutEntry(exercise: l.exercise, sets: l.sets),
      ],
    ),
];
