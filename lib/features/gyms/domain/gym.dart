/// Спортзал из OpenStreetMap; [id] — `osm-<type>-<id>`.
class Gym {
  const Gym({
    required this.id,
    required this.name,
    this.address,
    required this.lat,
    required this.lon,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String? address;
  final double lat;
  final double lon;

  /// Когда изменено пользователем (UTC); при слиянии с облаком побеждает новее.
  final DateTime? updatedAt;

  Gym stamped(DateTime at) => Gym(
    id: id,
    name: name,
    address: address,
    lat: lat,
    lon: lon,
    updatedAt: at,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'address': address,
    'lat': lat,
    'lon': lon,
    'updatedAt': ?updatedAt?.toIso8601String(),
  };

  static Gym fromJson(Map<String, Object?> json) => Gym(
    id: json['id']! as String,
    name: json['name']! as String,
    address: json['address'] as String?,
    lat: (json['lat']! as num).toDouble(),
    lon: (json['lon']! as num).toDouble(),
    updatedAt: parseUpdatedAt(json['updatedAt']),
  );
}

/// Метка `updatedAt` из JSON; у старых данных её нет.
DateTime? parseUpdatedAt(Object? v) => v is String ? DateTime.parse(v) : null;

class GymLoadException implements Exception {
  const GymLoadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Поиск залов вокруг точки, ближайшие первыми.
abstract interface class GymSearch {
  Future<List<Gym>> nearby(double lat, double lon);
}
