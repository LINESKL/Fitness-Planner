import 'dart:async';

import '../../../gyms/domain/gym.dart';
import '../../../gyms/domain/my_gym_repository.dart';
import '../../domain/body.dart';
import '../../domain/exercise.dart';
import '../../domain/program.dart';
import '../../domain/repositories.dart';
import '../../domain/workout.dart';
import '../json_mappers.dart';
import 'user_cloud.dart';

/// Локальные (не обёрнутые облаком) репозитории — то, что сливается с облаком.
class LocalData {
  const LocalData({
    required this.workouts,
    required this.program,
    required this.body,
    required this.customExercises,
    required this.notes,
    required this.favorites,
    required this.myGym,
  });

  final WorkoutRepository workouts;
  final ProgramRepository program;
  final BodyRepository body;
  final CustomExerciseRepository customExercises;
  final NoteRepository notes;
  final FavoriteRepository favorites;
  final MyGymRepository myGym;
}

/// Разовое слияние при входе: при одинаковом id побеждает более новая версия
/// (`updatedAt`; без метки — старше любой с меткой, при равенстве — облако).
/// Чего нет в облаке — загружается. Запись идёт в локальные репозитории напрямую, не через обёртки.
class CloudSync {
  CloudSync(this.local, this.cloud, {this.stillCurrent = _always});

  final LocalData local;
  final UserCloud cloud;

  /// Пока false — аккаунт сменился (выход), и в локальные данные писать нельзя.
  final bool Function() stillCurrent;

  static bool _always() => true;

  void _check() {
    if (!stillCurrent()) throw const _Aborted();
  }

  /// Сбой одного раздела (нет сети, правила) не мешает остальным и не роняет.
  Future<void> merge() async {
    for (final step in [
      _workouts,
      _templates,
      _program,
      _body,
      _customExercises,
      _notes,
      _favorites,
      _myGym,
    ]) {
      if (!stillCurrent()) return;
      try {
        await step();
      } on _Aborted {
        return;
      } on Object {
        // Локальные данные остаются как есть.
      }
    }
  }

  /// Запись в облако без ожидания сервера: офлайн подтверждение не приходит,
  /// а слияние (и выход из аккаунта) не должно на нём зависать. Очередь Firestore
  /// доставит запись сама.
  static void _fire(Future<void> write) =>
      unawaited(write.then((_) {}, onError: (Object _) {}));

  Future<Map<String, Map<String, dynamic>>> _cloudDocs(String name) async {
    final snap = await cloud.collection(name).get();
    return {for (final d in snap.docs) d.id: d.data()};
  }

  /// Локальная версия новее облачной [cloudJson]?
  static bool _localNewer(DateTime? local, Map<String, dynamic>? cloudJson) {
    final remote = parseUpdatedAt(cloudJson?['updatedAt']);
    return local != null && (remote == null || local.isAfter(remote));
  }

  /// Общий ход: более новая версия побеждает, локальные без пары → в облако.
  Future<void> _mergeCollection<T>({
    required String name,
    required List<T> localItems,
    required String Function(T) id,
    required DateTime? Function(T) updatedAt,
    required Map<String, Object?> Function(T) toJson,
    required Future<void> Function(Map<String, dynamic> json) saveFromCloud,
  }) async {
    final remote = await _cloudDocs(name);
    final mine = {for (final i in localItems) id(i): i};
    for (final MapEntry(key: docId, value: json) in remote.entries) {
      _check();
      final local = mine[docId];
      if (local == null || !_localNewer(updatedAt(local), json)) {
        await saveFromCloud(json);
      }
    }
    for (final item in localItems) {
      final json = remote[id(item)];
      if (json == null || _localNewer(updatedAt(item), json)) {
        _fire(cloud.collection(name).doc(id(item)).set(toJson(item)));
      }
    }
  }

  Future<void> _workouts() async => _mergeCollection<Workout>(
    name: 'workouts',
    localItems: await local.workouts.all(),
    id: (w) => w.id,
    updatedAt: (w) => w.updatedAt,
    toJson: workoutToJson,
    saveFromCloud: (j) => local.workouts.save(workoutFromJson(j)),
  );

  Future<void> _templates() async => _mergeCollection<WorkoutTemplate>(
    name: 'templates',
    localItems: await local.program.templates(),
    id: (t) => t.id,
    updatedAt: (t) => t.updatedAt,
    toJson: templateToJson,
    saveFromCloud: (j) => local.program.saveTemplate(templateFromJson(j)),
  );

  /// Порядок программы: более новый; облачного нет — локальный уходит в облако.
  Future<void> _program() async {
    final remote = (await cloud.meta('program').get()).data();
    final mine = await local.program.program();
    if (remote != null && !_localNewer(mine.updatedAt, remote)) {
      _check();
      await local.program.saveProgram(programFromJson(remote));
    } else {
      _fire(cloud.meta('program').set(programToJson(mine)));
    }
  }

  /// Фото живёт только на телефоне — при совпадении id берём локальное.
  Future<void> _body() async {
    final photos = {for (final b in await local.body.all()) b.id: b.photoPath};
    await _mergeCollection<BodyEntry>(
      name: 'body',
      localItems: await local.body.all(),
      id: (b) => b.id,
      updatedAt: (b) => b.updatedAt,
      toJson: bodyToCloudJson,
      saveFromCloud: (j) {
        final b = bodyFromJson(j);
        return local.body.save(b.withPhoto(photos[b.id]));
      },
    );
  }

  Future<void> _customExercises() async => _mergeCollection<Exercise>(
    name: 'customExercises',
    localItems: await local.customExercises.all(),
    id: (e) => e.id,
    updatedAt: (e) => e.updatedAt,
    toJson: exerciseToJson,
    saveFromCloud: (j) => local.customExercises.save(exerciseFromJson(j)),
  );

  Future<void> _notes() async {
    final remote = await _cloudDocs('notes');
    final cloudNotes = {
      for (final j in remote.values)
        j['exercise'] as String: j['text'] as String,
    };
    for (final e in cloudNotes.entries) {
      _check();
      await local.notes.setNote(e.key, e.value);
    }
    for (final e in (await local.notes.all()).entries) {
      if (cloudNotes.containsKey(e.key)) continue;
      _fire(
        cloud
            .collection('notes')
            .doc(noteDocId(e.key))
            .set(noteToCloudJson(e.key, e.value)),
      );
    }
  }

  /// Избранное — объединение, записывается в оба места.
  Future<void> _favorites() async {
    final remote = await cloud.meta('favorites').get();
    final cloudIds = {...?(remote.data()?['ids'] as List?)?.cast<String>()};
    final localIds = await local.favorites.all();
    for (final id in cloudIds.difference(localIds)) {
      _check();
      await local.favorites.toggle(id);
    }
    final union = {...cloudIds, ...localIds};
    if (union.length != cloudIds.length) {
      _fire(cloud.meta('favorites').set(favoritesToCloudJson(union)));
    }
  }

  /// Зал: более новый; в облаке нет (или `{gym: null}`) — локальный уходит туда.
  Future<void> _myGym() async {
    final data = (await cloud.meta('gym').get()).data();
    final remote = data != null && data['id'] != null ? data : null;
    final mine = await local.myGym.get();
    if (remote != null && !_localNewer(mine?.updatedAt, remote)) {
      _check();
      await local.myGym.set(Gym.fromJson(remote));
      return;
    }
    if (mine != null) _fire(cloud.meta('gym').set(mine.toJson()));
  }
}

class _Aborted implements Exception {
  const _Aborted();
}
