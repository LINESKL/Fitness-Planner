# Fitness Planner

[![CI](https://github.com/LINESKL/Fitness-Planner/actions/workflows/ci.yml/badge.svg)](https://github.com/LINESKL/Fitness-Planner/actions/workflows/ci.yml)

Дневник силовых тренировок на Flutter для Android и iOS. Записывает подходы, перед каждым упражнением
показывает прошлый результат, подсказывает прибавку веса и строит графики прогресса.

Скачать APK: [Releases](https://github.com/LINESKL/Fitness-Planner/releases/latest).

## Возможности

- Программа-сплит: дни с упражнениями, подходами и диапазоном повторов, идут по кругу.
- Тренировка по одному подходу: вес и повторы подставлены из прошлого раза, +2.5 кг, если в прошлый раз
  выполнен весь диапазон.
- Таймер отдыха, тип подхода (разминка, отказ, дроп-сет) и RPE, заметки к упражнениям.
- Личные рекорды по оценочному 1ПМ, итоги тренировки, календарь, серия недель, нагрузка по группам мышц.
- Вес тела, замеры и фото прогресса с камеры или из галереи.
- Каталог: встроенные упражнения на русском, каталог wger и свои упражнения.
- Работает офлайн; вход по email, через Google или гостем, синхронизация через Firestore.
- Карта фитнес-залов рядом, push-уведомления.

## Аналоги

| Приложение | Что хорошо | Чего не хватает |
|---|---|---|
| Strong | быстрая запись подходов | графики платные |
| Hevy | статистика, синхронизация | социальная лента |
| FitNotes | бесплатное, офлайн | только Android, старый интерфейс |

## Технологии

Flutter, Dart, Material 3, Riverpod, Provider, GoRouter, dio, freezed, Hive, SharedPreferences,
Firebase (Auth, Firestore, Cloud Messaging, Crashlytics), flutter_map + OpenStreetMap, geolocator,
image_picker, fl_chart, GitHub Actions.

## Архитектура

Код разделён по фичам (`lib/features/<фича>/`), внутри — три слоя:

- `domain/` — модели и правила на чистом Dart, интерфейсы репозиториев;
- `data/` — реализации: Hive, Firestore, wger API, Overpass API;
- `presentation/` — экраны и провайдеры Riverpod.

Реализации подставляются в `lib/main.dart` через `ProviderScope.overrides`, в тестах — версии в памяти.
Данные сначала пишутся в Hive, затем, если пользователь вошёл, в Firestore (`users/{uid}`).
Нативный канал на Kotlin (`MainActivity.kt`) держит экран включённым во время тренировки и сообщает заряд батареи.

```
lib/
  core/        роутер, тема, нативный канал, push, Crashlytics
  features/    auth, home, program, workout, progress, exercises, gyms, profile, settings
test/          unit- и widget-тесты
integration_test/   сценарии на эмуляторе и замер производительности
```

## Запуск

```bash
flutter pub get
flutter run
```

## Тесты

```bash
flutter test --coverage                # unit и widget
flutter test integration_test          # на эмуляторе или телефоне
```

CI (`.github/workflows/ci.yml`) на каждый push и pull request проверяет формат, запускает анализатор
и тесты с покрытием и собирает release APK.

## Производительность

Каталог упражнений грузится страницами по 50, картинки кэшируются на диске и уменьшаются в памяти.

| Прокрутка каталога | До | После |
|---|---|---|
| Растеризация кадра | 14–17 мс | 2–3 мс |
| Память Dart | 22.9 МБ | 15.9 МБ |

## Релиз

`tool/release.sh` собирает подписанные AAB и APK с обфускацией и загружает символы в Crashlytics.
Ключ подписи в репозиторий не попадает; без него release подписывается debug-ключом (так собирает CI).

[Политика конфиденциальности](https://lineskl.github.io/Fitness-Planner/privacy-policy.html)
