import 'package:clock/clock.dart';
import 'package:fitness_planner/features/gyms/data/my_gym_repositories.dart';
import 'package:fitness_planner/features/gyms/domain/gym.dart';
import 'package:fitness_planner/features/gyms/presentation/gym_providers.dart';
import 'package:fitness_planner/features/program/presentation/program_providers.dart';
import 'package:fitness_planner/features/workout/data/in_memory_repositories.dart';
import 'package:fitness_planner/features/workout/domain/body.dart';
import 'package:fitness_planner/features/workout/domain/exercise.dart';
import 'package:fitness_planner/features/workout/domain/program.dart';
import 'package:fitness_planner/features/workout/domain/workout.dart';
import 'package:fitness_planner/features/workout/presentation/workout_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Правка пользователем ставит метку updatedAt (UTC) — по ней решается
/// конфликт при слиянии с облаком.
void main() {
  final now = DateTime(2026, 12, 11, 23, 15);
  final utc = now.toUtc();

  late InMemoryWorkoutRepository workouts;
  late InMemoryProgramRepository program;
  late InMemoryBodyRepository body;
  late InMemoryCustomExerciseRepository custom;
  late InMemoryMyGymRepository gym;
  late ProviderContainer c;

  setUp(() {
    workouts = InMemoryWorkoutRepository();
    program = InMemoryProgramRepository();
    body = InMemoryBodyRepository();
    custom = InMemoryCustomExerciseRepository();
    gym = InMemoryMyGymRepository();
    c = ProviderContainer.test(
      overrides: [
        workoutRepositoryProvider.overrideWithValue(workouts),
        programRepositoryProvider.overrideWithValue(program),
        bodyRepositoryProvider.overrideWithValue(body),
        customExerciseRepositoryProvider.overrideWithValue(custom),
        myGymRepositoryProvider.overrideWithValue(gym),
      ],
    );
  });

  Future<void> at(Future<void> Function() action) =>
      withClock(Clock.fixed(now), action);

  test('тренировка', () async {
    await at(
      () => c
          .read(workoutsProvider.notifier)
          .save(
            Workout(
              id: 'w',
              title: 't',
              startedAt: now,
              finishedAt: now,
              entries: const [],
            ),
          ),
    );
    expect((await workouts.all()).single.updatedAt, utc);
  });

  test('шаблон и порядок программы', () async {
    await at(
      () => c
          .read(templatesProvider.notifier)
          .save(const WorkoutTemplate(id: 't', name: 'n', exercises: [])),
    );
    await at(
      () => c
          .read(programProvider.notifier)
          .save(const Program(templateIds: ['t'])),
    );
    expect((await program.templates()).single.updatedAt, utc);
    expect((await program.program()).updatedAt, utc);
  });

  test('замер и своё упражнение', () async {
    await at(
      () => c
          .read(bodyEntriesProvider.notifier)
          .save(BodyEntry(id: 'b', date: now, weightKg: 80)),
    );
    await at(
      () => c
          .read(customExercisesProvider.notifier)
          .save(const Exercise(id: 'e', name: 'n', muscleGroup: 'm')),
    );
    expect((await body.all()).single.updatedAt, utc);
    expect((await custom.all()).single.updatedAt, utc);
  });

  test('мой зал', () async {
    await at(
      () => c
          .read(myGymProvider.notifier)
          .set(const Gym(id: 'g', name: 'n', lat: 1, lon: 2)),
    );
    expect((await gym.get())!.updatedAt, utc);
  });
}
