/// What an application says about the farm and its payments, kept per season.
library;

class ApplicationInfo {
  const ApplicationInfo({
    required this.season,
    this.document = '',
    this.status = '',
    this.producer = '',
    this.payments = const [],
    this.welfare = const [],
  });

  factory ApplicationInfo.fromJson(Map<String, Object?> j) => ApplicationInfo(
    season: j['season'] as int,
    document: j['document'] as String? ?? '',
    status: j['status'] as String? ?? '',
    producer: j['producer'] as String? ?? '',
    payments: [
      for (final p in j['payments'] as List? ?? const [])
        (name: '${(p as Map)['name']}', ares: p['ares'] as int),
    ],
    welfare: [for (final w in j['welfare'] as List? ?? const []) '$w'],
  );

  final int season;
  final String document, status, producer;

  /// The payments applied for with the ares declared to each.
  final List<({String name, int ares})> payments;

  /// Animal payments marked in the application.
  final List<String> welfare;

  String get id => '$season';

  bool get isEmpty => document.isEmpty && producer.isEmpty && payments.isEmpty;

  Map<String, Object?> toJson() => {
    'season': season,
    'document': document,
    'status': status,
    'producer': producer,
    'payments': [
      for (final p in payments) {'name': p.name, 'ares': p.ares},
    ],
    'welfare': welfare,
  };
}
