/// Area eco-schemes as of the 2026 and 2027 campaigns. Names and conditions are texts
/// under `scheme.<name>` and `scheme.<name>.rules`.
enum EcoScheme {
  extensiveGrass,
  catchCrop,
  nutrientPlan,
  nutrientPlanLime,
  cropStructure,
  manure12h,
  slurryApplied,
  simplifiedTillage,
  straw,
  pollinators,
  integratedProduction,
  biological,
  waterRetention,
  fallow,
  certifiedSeed,
}

/// What is declared for one parcel in one season.
class Declaration {
  const Declaration({
    required this.season,
    required this.parcelId,
    required this.schemes,
  });

  factory Declaration.fromJson(Map<String, Object?> j) => Declaration(
    season: j['season'] as int,
    parcelId: j['parcel_id'] as String,
    schemes: {
      for (final name in j['schemes'] as List)
        ?EcoScheme.values.asNameMap()[name],
    },
  );

  final int season;
  final String parcelId;
  final Set<EcoScheme> schemes;

  String get id => '$season-$parcelId';

  Map<String, Object?> toJson() => {
    'season': season,
    'parcel_id': parcelId,
    'schemes': [for (final s in schemes) s.name],
  };
}

/// Things with a date of expiry. [sprayer] counts from the last test,
/// [newSprayer] from the purchase, [training] from the certificate; [other]
/// is its own deadline.
enum CertificateKind { sprayer, newSprayer, training, other }

class Certificate {
  const Certificate({
    required this.id,
    required this.kind,
    required this.date,
    this.name = '',
  });

  factory Certificate.fromJson(String id, Map<String, Object?> j) =>
      Certificate(
        id: id,
        kind:
            CertificateKind.values.asNameMap()[j['kind']] ??
            CertificateKind.other,
        date: DateTime.parse(j['date'] as String),
        name: j['name'] as String? ?? '',
      );

  final String id;
  final CertificateKind kind;
  final DateTime date;
  final String name;

  /// A sprayer is tested every 3 years, a new one within 5 years of purchase;
  /// the training certificate is valid for 5 years.
  DateTime get due {
    final years = switch (kind) {
      CertificateKind.sprayer => 3,
      CertificateKind.newSprayer || CertificateKind.training => 5,
      CertificateKind.other => 0,
    };
    return DateTime(date.year + years, date.month, date.day);
  }

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'date': date.toIso8601String().substring(0, 10),
    'name': name,
  };
}
