// Обёртки над запечатанными типами Firestore нужны только для имитации зависшей записи.
// ignore_for_file: subtype_of_sealed_class

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:fitness_planner/features/auth/domain/auth_repository.dart';
import 'package:fitness_planner/features/auth/presentation/auth_providers.dart';
import 'package:fitness_planner/features/gyms/data/my_gym_repositories.dart';
import 'package:fitness_planner/features/gyms/domain/gym.dart';
import 'package:fitness_planner/features/workout/data/cloud/cloud_sync.dart';
import 'package:fitness_planner/features/workout/data/cloud/user_cloud.dart';
import 'package:fitness_planner/features/workout/data/in_memory_repositories.dart';
import 'package:fitness_planner/features/workout/data/json_mappers.dart';
import 'package:fitness_planner/features/workout/domain/body.dart';
import 'package:fitness_planner/features/workout/domain/program.dart';
import 'package:fitness_planner/features/workout/domain/workout.dart';
import 'package:fitness_planner/features/workout/presentation/workout_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Workout _w(String id, String title) => Workout(
  id: id,
  title: title,
  startedAt: DateTime(2026, 1, 1, 10),
  finishedAt: DateTime(2026, 1, 1, 11),
  entries: const [],
);

class _Auth implements AuthRepository {
  _Auth([this.current = const Guest()]);

  final controller = StreamController<AuthState>();
  @override
  final AuthState current;
  @override
  Stream<AuthState> changes() => controller.stream;
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  late FakeFirebaseFirestore fs;
  late UserCloud cloud;
  late LocalData local;
  late InMemoryWorkoutRepository workouts;
  late InMemoryProgramRepository program;
  late InMemoryBodyRepository body;
  late InMemoryNoteRepository notes;
  late InMemoryFavoriteRepository favorites;
  late InMemoryMyGymRepository myGym;

  setUp(() {
    fs = FakeFirebaseFirestore();
    cloud = UserCloud(fs.collection('users').doc('u1'));
    workouts = InMemoryWorkoutRepository();
    program = InMemoryProgramRepository();
    body = InMemoryBodyRepository();
    notes = InMemoryNoteRepository();
    favorites = InMemoryFavoriteRepository();
    myGym = InMemoryMyGymRepository();
    local = LocalData(
      workouts: workouts,
      program: program,
      body: body,
      customExercises: InMemoryCustomExerciseRepository(),
      notes: notes,
      favorites: favorites,
      myGym: myGym,
    );
  });

  Future<Map<String, dynamic>?> doc(String path) async =>
      (await fs.doc('users/u1/$path').get()).data();

  Future<void> merge() => CloudSync(local, cloud).merge();

  test('тренировки: облако и телефон объединяются в обе стороны', () async {
    await cloud
        .collection('workouts')
        .doc('w1')
        .set(workoutToJson(_w('w1', 'A')));
    await workouts.save(_w('w2', 'B'));
    await merge();
    expect((await workouts.all()).map((w) => w.id).toSet(), {'w1', 'w2'});
    expect(await doc('workouts/w1'), isNotNull);
    expect(await doc('workouts/w2'), workoutToJson(_w('w2', 'B')));
  });

  test('одинаковый id: локальная копия заменена облачной', () async {
    await cloud
        .collection('workouts')
        .doc('w1')
        .set(workoutToJson(_w('w1', 'Облако')));
    await workouts.save(_w('w1', 'Телефон'));
    await merge();
    expect((await workouts.all()).single.title, 'Облако');
    expect((await doc('workouts/w1'))!['title'], 'Облако');
  });

  group('побеждает более новая версия (updatedAt)', () {
    final old = DateTime.utc(2026, 1, 1);
    final fresh = DateTime.utc(2026, 1, 2);

    Workout stamped(String title, DateTime? at) => Workout(
      id: 'w1',
      title: title,
      startedAt: DateTime(2026, 1, 1, 10),
      finishedAt: DateTime(2026, 1, 1, 11),
      entries: const [],
      updatedAt: at,
    );

    test('телефон новее — остаётся и уходит в облако', () async {
      await cloud
          .collection('workouts')
          .doc('w1')
          .set(workoutToJson(stamped('Облако', old)));
      await workouts.save(stamped('Телефон', fresh));
      await merge();
      expect((await workouts.all()).single.title, 'Телефон');
      expect((await doc('workouts/w1'))!['title'], 'Телефон');
    });

    test('облако новее — заменяет телефон', () async {
      await cloud
          .collection('workouts')
          .doc('w1')
          .set(workoutToJson(stamped('Облако', fresh)));
      await workouts.save(stamped('Телефон', old));
      await merge();
      expect((await workouts.all()).single.title, 'Облако');
    });

    test('метка только у телефона — побеждает телефон', () async {
      await cloud
          .collection('workouts')
          .doc('w1')
          .set(workoutToJson(stamped('Облако', null)));
      await workouts.save(stamped('Телефон', old));
      await merge();
      expect((await workouts.all()).single.title, 'Телефон');
      expect((await doc('workouts/w1'))!['title'], 'Телефон');
    });

    test('замер: телефон новее — его вес и фото остаются', () async {
      final date = DateTime(2026, 1, 1);
      await cloud
          .collection('body')
          .doc('b1')
          .set(
            bodyToCloudJson(
              BodyEntry(id: 'b1', date: date, weightKg: 79, updatedAt: old),
            ),
          );
      await body.save(
        BodyEntry(
          id: 'b1',
          date: date,
          weightKg: 80,
          photoPath: '/p.jpg',
          updatedAt: fresh,
        ),
      );
      await merge();
      final e = (await body.all()).single;
      expect((e.weightKg, e.photoPath), (80.0, '/p.jpg'));
      expect((await doc('body/b1'))!['weightKg'], 80);
    });

    test('замер: облако новее — сохраняет свою метку', () async {
      final date = DateTime(2026, 1, 1);
      await cloud
          .collection('body')
          .doc('b1')
          .set(
            bodyToCloudJson(
              BodyEntry(id: 'b1', date: date, weightKg: 79, updatedAt: fresh),
            ),
          );
      await body.save(
        BodyEntry(id: 'b1', date: date, weightKg: 80, updatedAt: old),
      );
      await merge();
      expect((await body.all()).single.updatedAt, fresh);
    });

    test('программа: телефон новее — его порядок уходит в облако', () async {
      await cloud
          .meta('program')
          .set(programToJson(Program(templateIds: ['t2'], updatedAt: old)));
      await program.saveProgram(Program(templateIds: ['t1'], updatedAt: fresh));
      await merge();
      expect((await program.program()).templateIds, ['t1']);
      expect((await doc('meta/program'))!['templateIds'], ['t1']);
    });

    test('мой зал: телефон новее — остаётся и уходит в облако', () async {
      await cloud
          .meta('gym')
          .set(
            const Gym(
              id: 'osm-node-1',
              name: 'Облачный',
              lat: 1,
              lon: 2,
            ).stamped(old).toJson(),
          );
      await myGym.set(
        const Gym(
          id: 'osm-node-2',
          name: 'Локальный',
          lat: 3,
          lon: 4,
        ).stamped(fresh),
      );
      await merge();
      expect((await myGym.get())!.id, 'osm-node-2');
      expect((await doc('meta/gym'))!['id'], 'osm-node-2');
    });
  });

  test('избранное: объединение попадает в оба места', () async {
    await cloud.meta('favorites').set({
      'ids': ['a'],
    });
    await favorites.toggle('b');
    await merge();
    expect(await favorites.all(), {'a', 'b'});
    expect((await doc('meta/favorites'))!['ids'], ['a', 'b']);
  });

  const gymA = Gym(id: 'osm-node-1', name: 'Облачный', lat: 1, lon: 2);
  const gymB = Gym(id: 'osm-node-2', name: 'Локальный', lat: 3, lon: 4);

  test('мой зал: облачный заменяет локальный', () async {
    await cloud.meta('gym').set(gymA.toJson());
    await myGym.set(gymB);
    await merge();
    expect((await myGym.get())!.id, gymA.id);
  });

  test(
    'мой зал: в облаке нет или {gym: null} — локальный загружается',
    () async {
      await myGym.set(gymB);
      await merge();
      expect(await doc('meta/gym'), gymB.toJson());

      await cloud.meta('gym').set({'gym': null});
      await merge();
      expect(await doc('meta/gym'), gymB.toJson());
      expect((await myGym.get())!.id, gymB.id);
    },
  );

  test('программа: есть облачная — берётся её порядок', () async {
    await cloud
        .meta('program')
        .set(programToJson(const Program(templateIds: ['t2', 't1'])));
    await program.saveProgram(const Program(templateIds: ['t1']));
    await merge();
    expect((await program.program()).templateIds, ['t2', 't1']);
  });

  test('программа: облачной нет — локальная загружается', () async {
    await program.saveProgram(const Program(templateIds: ['t1', 't3']));
    await merge();
    expect((await doc('meta/program'))!['templateIds'], ['t1', 't3']);
  });

  test('заметки идут в обе стороны, облако побеждает', () async {
    await cloud.collection('notes').doc(noteDocId('Жим')).set({
      'exercise': 'Жим',
      'text': 'облако',
    });
    await notes.setNote('Жим', 'телефон');
    await notes.setNote('Тяга/косая', 'локально');
    await merge();
    expect(await notes.note('Жим'), 'облако');
    expect(
      (await doc('notes/${noteDocId('Тяга/косая')}'))!['text'],
      'локально',
    );
  });

  test('замер из облака сохраняет локальный photoPath', () async {
    final date = DateTime(2026, 1, 1);
    await cloud
        .collection('body')
        .doc('b1')
        .set(bodyToCloudJson(BodyEntry(id: 'b1', date: date, weightKg: 79)));
    await body.save(
      BodyEntry(id: 'b1', date: date, weightKg: 80, photoPath: '/p.jpg'),
    );
    await merge();
    final e = (await body.all()).single;
    expect(e.weightKg, 79);
    expect(e.photoPath, '/p.jpg');
  });

  test('сбой облака не роняет и не трогает локальные данные', () async {
    await workouts.save(_w('w2', 'B'));
    await CloudSync(
      local,
      _BrokenCloud(fs.collection('users').doc('u1')),
    ).merge();
    expect((await workouts.all()).single.id, 'w2');
  });

  test('cloudSyncProvider: Guest → SignedIn запускает merge', () async {
    await cloud
        .collection('workouts')
        .doc('w1')
        .set(workoutToJson(_w('w1', 'A')));
    final auth = _Auth();
    final container = ProviderContainer.test(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        firestoreProvider.overrideWithValue(fs),
        localDataProvider.overrideWithValue(local),
      ],
    );
    container.listen(cloudSyncProvider, (_, _) {});
    container.read(authProvider);
    auth.controller.add(const SignedIn(uid: 'u1'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect((await workouts.all()).single.id, 'w1');
  });

  ProviderContainer containerFor(_Auth auth, LocalData data) {
    final container = ProviderContainer.test(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        firestoreProvider.overrideWithValue(fs),
        localDataProvider.overrideWithValue(data),
      ],
    );
    container.listen(cloudSyncProvider, (_, _) {});
    container.read(authProvider);
    return container;
  }

  test(
    'cloudSyncProvider: сохранённый сеанс при запуске тоже сливается',
    () async {
      await cloud
          .collection('workouts')
          .doc('w1')
          .set(workoutToJson(_w('w1', 'A')));
      containerFor(_Auth(const SignedIn(uid: 'u1')), local);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect((await workouts.all()).single.id, 'w1');
    },
  );

  test(
    'cloudSyncProvider: быстрые входы идут по очереди, избранное не мигает',
    () async {
      await cloud.meta('favorites').set({
        'ids': ['a'],
      });
      final auth = _Auth();
      containerFor(auth, local);
      auth.controller
        ..add(const SignedIn(uid: 'u1'))
        ..add(const Guest())
        ..add(const SignedIn(uid: 'u1'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(await favorites.all(), {'a'});
    },
  );

  test(
    'cloudSyncProvider: выход посреди слияния — остальное не пишется',
    () async {
      await cloud
          .collection('workouts')
          .doc('w1')
          .set(workoutToJson(_w('w1', 'A')));
      await cloud.collection('notes').doc('Жим').set({
        'exercise': 'Жим',
        'text': 'облако',
      });
      final auth = _Auth();
      final leaving = LocalData(
        workouts: _LeavingWorkouts(auth),
        program: program,
        body: body,
        customExercises: InMemoryCustomExerciseRepository(),
        notes: notes,
        favorites: favorites,
        myGym: myGym,
      );
      containerFor(auth, leaving);
      auth.controller.add(const SignedIn(uid: 'u1'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(await notes.all(), isEmpty);
    },
  );
  test(
    'офлайн: записи в облако не подтверждаются, слияние всё равно кончается',
    () async {
      await workouts.save(_w('w1', 'A'));
      await notes.setNote('Жим', 'сиденье 4');
      await favorites.toggle('x');
      await CloudSync(
        local,
        _HangingCloud(fs.collection('users').doc('u1')),
      ).merge().timeout(const Duration(seconds: 2));
    },
  );
}

class _BrokenCloud extends UserCloud {
  _BrokenCloud(super.user);
  @override
  CollectionReference<Map<String, dynamic>> collection(String name) =>
      throw StateError('облако недоступно');
  @override
  DocumentReference<Map<String, dynamic>> meta(String name) =>
      throw StateError('облако недоступно');
}

/// После первой записи тренировки пользователь выходит из аккаунта.
class _LeavingWorkouts extends InMemoryWorkoutRepository {
  _LeavingWorkouts(this.auth);
  final _Auth auth;
  @override
  Future<void> save(Workout workout) async {
    await super.save(workout);
    auth.controller.add(const Guest());
    await Future<void>.delayed(Duration.zero);
  }
}

/// Документ, чья запись не заканчивается (офлайн: сервер не подтверждает).
class _HangingDoc implements DocumentReference<Map<String, dynamic>> {
  _HangingDoc(this.real);
  final DocumentReference<Map<String, dynamic>> real;
  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      real.get(options);
  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) =>
      Completer<void>().future;
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _HangingCollection implements CollectionReference<Map<String, dynamic>> {
  _HangingCollection(this.real);
  final CollectionReference<Map<String, dynamic>> real;
  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      real.get(options);
  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _HangingDoc(real.doc(path));
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _HangingCloud extends UserCloud {
  _HangingCloud(super.user);
  @override
  CollectionReference<Map<String, dynamic>> collection(String name) =>
      _HangingCollection(super.collection(name));
  @override
  DocumentReference<Map<String, dynamic>> meta(String name) =>
      _HangingDoc(super.meta(name));
}
