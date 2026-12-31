/// Areas are integers in ares (0.01 ha), so that sums stay exact.
typedef Ares = int;

/// Parses "4,20" or "4.2" hectares. Returns null unless the value is positive
/// and has at most two decimal places.
Ares? parseHectares(String text) {
  final match = RegExp(r'^(\d{1,6})(?:[.,](\d{1,2}))?$')
      .firstMatch(text.trim());
  if (match == null) return null;
  final ares =
      int.parse(match[1]!) * 100 + int.parse((match[2] ?? '').padRight(2, '0'));
  return ares > 0 ? ares : null;
}

String formatHectares(Ares ares) =>
    '${ares ~/ 100},${(ares % 100).toString().padLeft(2, '0')}';

/// An area as a farmer says it: square metres for the smallest ones, ares with
/// hectares beside them below a hectare, hectares above it.
String formatArea(double squareMetres) {
  final m2 = squareMetres.round();
  if (m2 < 100) return '$m2 m²';
  if (m2 >= 10000) return '${formatHectares((m2 / 100).round())} ha';
  var ares = (m2 / 100).toStringAsFixed(1).replaceAll('.', ',');
  if (ares.endsWith(',0')) ares = ares.substring(0, ares.length - 2);
  return '$ares a (${formatHectares((m2 / 100).round())} ha)';
}

/// A date as written in Poland.
String formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

String? _date(DateTime? d) => d?.toIso8601String().substring(0, 10);
DateTime? _parseDate(Object? v) => v == null ? null : DateTime.parse('$v');

/// Surface water next to a parcel, as far as it matters for fertiliser:
/// [near] ditches, canals, streams, lakes up to 50 ha; [large] lakes over
/// 50 ha, water intakes without a protection zone, the sea coast.
enum NearWater { none, near, large }

class Parcel {
  const Parcel({
    required this.id,
    required this.number,
    required this.area,
    this.precinct = '',
    this.province = '',
    this.county = '',
    this.commune = '',
    this.cadastralId = '',
    this.name = '',
    this.water = NearWater.none,
    this.slope = false,
    this.outline = '',
    this.soil = '',
    this.excluded = '',
    this.eligible = '',
    this.classMap = '',
    this.arable = 0,
    this.origin = const [],
    this.retired,
  });

  factory Parcel.fromJson(String id, Map<String, Object?> j) => Parcel(
    id: id,
    number: j['number'] as String,
    area: j['area'] as int,
    precinct: j['precinct'] as String? ?? '',
    province: j['province'] as String? ?? '',
    county: j['county'] as String? ?? '',
    commune: j['commune'] as String? ?? '',
    cadastralId: j['cadastral_id'] as String? ?? '',
    name: j['name'] as String? ?? '',
    water: NearWater.values.asNameMap()[j['water']] ?? NearWater.none,
    slope: j['slope'] as bool? ?? false,
    outline: j['outline'] as String? ?? '',
    soil: j['soil'] as String? ?? '',
    excluded: j['excluded'] as String? ?? '',
    eligible: j['eligible'] as String? ?? '',
    classMap: j['class_map'] as String? ?? '',
    arable: j['arable'] as int? ?? 0,
    origin: [for (final x in j['origin'] as List? ?? const []) '$x'],
    retired: j['retired'] as int?,
  );

  final String id;
  final String number;
  final Ares area;
  final String precinct;
  final String commune;

  /// Voivodeship and district, known from the application.
  final String province, county;
  final String cadastralId;
  final String name;
  final NearWater water;

  /// Steeper than 10% towards surface water.
  final bool slope;

  /// The border in WGS84 WKT, empty until fetched.
  final String outline;

  /// Land classes as the register writes them, e.g. "RIIIa, RIVa".
  final String soil;

  /// The ground on it that gets no payments, WKT in WGS84.
  final String excluded;

  /// The shape of what can be farmed, from the agency; empty when unknown.
  final String eligible;

  /// The fields of the land classes with their shapes and areas, as text.
  final String classMap;

  /// The ground on it which can be farmed, without buildings, ditches and
  /// trees; 0 when not known.
  final Ares arable;

  /// What the crops have to share.
  Ares get usable => arable > 0 && arable < area ? arable : area;

  /// What to say when the crops take [used]; null while they fit.
  String? overKey(Ares used) => used <= usable
      ? null
      : used > area
      ? 'parcel.over'
      : 'parcel.over_usable';

  /// Parcels this one was split from or merged out of.
  final List<String> origin;

  /// First season in which the parcel no longer exists; null while it does.
  final int? retired;

  Map<String, Object?> toJson() => {
    'number': number,
    'area': area,
    'precinct': precinct,
    if (province.isNotEmpty) 'province': province,
    if (county.isNotEmpty) 'county': county,
    'commune': commune,
    'cadastral_id': cadastralId,
    'name': name,
    'water': water.name,
    'slope': slope,
    'outline': outline,
    if (soil.isNotEmpty) 'soil': soil,
    if (excluded.isNotEmpty) 'excluded': excluded,
    if (eligible.isNotEmpty) 'eligible': eligible,
    if (classMap.isNotEmpty) 'class_map': classMap,
    if (arable > 0) 'arable': arable,
    if (origin.isNotEmpty) 'origin': origin,
    'retired': ?retired,
  };

  Parcel withOutline(String wkt) =>
      Parcel.fromJson(id, {...toJson(), 'outline': wkt});
}

/// The part of a crop that lies on one parcel.
class CropPart {
  const CropPart(this.parcelId, this.area);

  final String parcelId;
  final Ares area;

  Map<String, Object?> toJson() => {'parcel_id': parcelId, 'area': area};
}

enum CropKind { main, catchCrop, undersown }

enum EndKind { harvest, ploughedIn, liquidated }

class Crop {
  const Crop({
    required this.id,
    required this.name,
    required this.season,
    required this.parts,
    this.kind = CropKind.main,
    this.plotLabel = '',
    this.eppo = '',
    this.variety = '',
    this.sownOn,
    this.endedOn,
    this.endKind,
    this.yieldPerHa = '',
    this.residue = '',
    this.shape = '',
    this.origin = const [],
  });

  factory Crop.fromJson(String id, Map<String, Object?> j) => Crop(
    id: id,
    name: j['name'] as String,
    season: j['season'] as int,
    parts: [
      for (final p in j['parts'] as List)
        CropPart((p as Map)['parcel_id'] as String, p['area'] as int),
    ],
    kind: CropKind.values.byName(j['kind'] as String),
    plotLabel: j['plot_label'] as String? ?? '',
    eppo: j['eppo'] as String? ?? '',
    variety: j['variety'] as String? ?? '',
    sownOn: _parseDate(j['sown_on']),
    endedOn: _parseDate(j['ended_on']),
    endKind: j['end_kind'] == null
        ? null
        : EndKind.values.byName(j['end_kind'] as String),
    yieldPerHa: j['yield_t_ha'] as String? ?? '',
    residue: j['residue'] as String? ?? '',
    shape: j['shape'] as String? ?? '',
    origin: [...?(j['origin'] as List?)?.cast<String>()],
  );

  final String id;
  final String name;
  final int season;
  final List<CropPart> parts;
  final CropKind kind;
  final String plotLabel;
  final String eppo;
  final String variety;
  final DateTime? sownOn;
  final DateTime? endedOn;
  final EndKind? endKind;
  final String yieldPerHa;
  final String residue;

  /// The outline drawn for a piece cut out of parcels, in WKT.
  final String shape;

  /// Crops this one was split or merged from; their records cover it too.
  final List<String> origin;

  bool get ended => endedOn != null;
  Ares get area => parts.fold(0, (sum, p) => sum + p.area);

  Ares areaOn(String parcelId) => parts
      .where((p) => p.parcelId == parcelId)
      .fold(0, (sum, p) => sum + p.area);

  /// First day the crop occupies the ground. Without a sowing date: the start
  /// of the season.
  DateTime get from => sownOn ?? DateTime(season);

  /// First day the ground is free again. An unfinished crop is assumed to stay
  /// until the end of its season.
  DateTime get until => endedOn ?? DateTime(season + 1);

  Crop finish(
    DateTime on,
    EndKind how, {
    String yieldPerHa = '',
    String residue = '',
  }) => _withEnd(on, how, yieldPerHa, residue);

  Crop reopen() => _withEnd(null, null, '', '');

  Crop withParts(List<CropPart> other) => Crop.fromJson(id, {
    ...toJson(),
    'parts': [for (final p in other) p.toJson()],
  });

  Crop _withEnd(DateTime? on, EndKind? how, String y, String r) => Crop(
    id: id,
    name: name,
    season: season,
    parts: parts,
    kind: kind,
    plotLabel: plotLabel,
    eppo: eppo,
    variety: variety,
    sownOn: sownOn,
    endedOn: on,
    endKind: how,
    yieldPerHa: y,
    residue: r,
    shape: shape,
    origin: origin,
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'season': season,
    'parts': [for (final p in parts) p.toJson()],
    'kind': kind.name,
    'plot_label': plotLabel,
    'eppo': eppo,
    'variety': variety,
    'sown_on': _date(sownOn),
    'ended_on': _date(endedOn),
    'end_kind': endKind?.name,
    'yield_t_ha': yieldPerHa,
    'residue': residue,
    'shape': shape,
    'origin': origin,
  };
}

/// The largest area of [parcelId] occupied at one time by [crops].
/// Undersown crops share the ground with another crop, so they are not counted.
Ares peakUsage(String parcelId, Iterable<Crop> crops) {
  final relevant = [
    for (final c in crops)
      if (c.kind != CropKind.undersown && c.areaOn(parcelId) > 0) c,
  ];
  var peak = 0;
  for (final start in relevant.map((c) => c.from)) {
    final used = relevant
        .where((c) => !c.from.isAfter(start) && c.until.isAfter(start))
        .fold(0, (sum, c) => sum + c.areaOn(parcelId));
    if (used > peak) peak = used;
  }
  return peak;
}
