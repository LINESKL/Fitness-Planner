/// Замер тела: вес обязателен, талия и грудь — по желанию.
class BodyEntry {
  const BodyEntry({
    required this.id,
    required this.date,
    required this.weightKg,
    this.waistCm,
    this.chestCm,
    this.photoPath,
    this.updatedAt,
  });

  final String id;
  final DateTime date;
  final double weightKg;
  final double? waistCm;
  final double? chestCm;

  /// Фото прогресса — файл в папке приложения.
  final String? photoPath;

  /// Когда изменено пользователем (UTC); при слиянии с облаком побеждает новее.
  final DateTime? updatedAt;

  BodyEntry stamped(DateTime at) => withPhoto(photoPath, updatedAt: at);

  /// Копия с другим фото (и меткой).
  BodyEntry withPhoto(String? photo, {DateTime? updatedAt}) => BodyEntry(
    id: id,
    date: date,
    weightKg: weightKg,
    waistCm: waistCm,
    chestCm: chestCm,
    photoPath: photo,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}
