class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    required this.muscleGroup,
    this.imageUrl,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String muscleGroup;
  final String? imageUrl;

  /// Когда изменено пользователем (UTC); при слиянии с облаком побеждает новее.
  final DateTime? updatedAt;

  Exercise stamped(DateTime at) => Exercise(
    id: id,
    name: name,
    muscleGroup: muscleGroup,
    imageUrl: imageUrl,
    updatedAt: at,
  );
}
