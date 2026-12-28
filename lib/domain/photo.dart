/// A photo of a field. The picture is a file next to the database, named
/// after the id; this record travels with the other records.
class FieldPhoto {
  const FieldPhoto({
    required this.id,
    required this.date,
    this.parcelId = '',
    this.lat,
    this.lon,
    this.note = '',
  });

  factory FieldPhoto.fromJson(String id, Map<String, Object?> j) => FieldPhoto(
    id: id,
    date: DateTime.parse(j['date'] as String),
    parcelId: j['parcel_id'] as String? ?? '',
    lat: (j['lat'] as num?)?.toDouble(),
    lon: (j['lon'] as num?)?.toDouble(),
    note: j['note'] as String? ?? '',
  );

  final String id;
  final DateTime date;
  final String parcelId;
  final double? lat, lon;
  final String note;

  String get fileName => '$id.jpg';

  Map<String, Object?> toJson() => {
    'date': date.toIso8601String(),
    'parcel_id': parcelId,
    'lat': lat,
    'lon': lon,
    'note': note,
  };
}
