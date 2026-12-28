import 'field_work.dart';

enum FertiliserGroup {
  nitrogen,
  compound,
  phosphorusPotassium,
  magnesiumCalcium,
  natural,
}

/// A fertiliser with its usual composition: % for solid mineral ones, kg in
/// 100 l for liquid ones and kg per t or m³ for natural ones. A [name] starting
/// with `fertiliser.` is a translation key, other names are trade names.
///
/// Sources: product tables of Grupa Azoty (2024), annex 6 table 9 of the
/// nitrates programme (N of natural fertilisers) and IUNG instruction 251
/// (their P2O5 and K2O). The label or an analysis always wins.
class CatalogFertiliser {
  const CatalogFertiliser(
    this.name, {
    this.type = FertiliserType.mineral,
    this.n = 0,
    this.p2o5 = 0,
    this.k2o = 0,
    this.cao = 0,
    this.mgo = 0,
    this.so3 = 0,
  });

  final String name;
  final FertiliserType type;
  final double n, p2o5, k2o, cao, mgo, so3;

  /// What the fertiliser is mainly used for, told from its composition.
  FertiliserGroup get group {
    if (type.natural) return FertiliserGroup.natural;
    if (n > 0) {
      return p2o5 > 0 || k2o > 0
          ? FertiliserGroup.compound
          : FertiliserGroup.nitrogen;
    }
    return p2o5 > 0 || k2o > 0
        ? FertiliserGroup.phosphorusPotassium
        : FertiliserGroup.magnesiumCalcium;
  }

  Map<Nutrient, double> get others => {
    if (p2o5 > 0) Nutrient.p2o5: p2o5,
    if (k2o > 0) Nutrient.k2o: k2o,
    if (cao > 0) Nutrient.cao: cao,
    if (mgo > 0) Nutrient.mgo: mgo,
    if (so3 > 0) Nutrient.so3: so3,
  };
}

const _liquid = FertiliserType.mineralLiquid;
const _solidNatural = FertiliserType.naturalSolid;
const _liquidNatural = FertiliserType.naturalLiquid;

const fertiliserCatalog = <CatalogFertiliser>[
  // nitrogen
  CatalogFertiliser('fertiliser.ammonium_nitrate', n: 34),
  CatalogFertiliser('Pulan 34,4', n: 34.4),
  CatalogFertiliser('fertiliser.urea', n: 46),
  CatalogFertiliser('Saletrzak 27', n: 27, cao: 6.5, mgo: 4),
  CatalogFertiliser('Salmag z siarką', n: 27, cao: 9.4, so3: 12),
  CatalogFertiliser('Saletrosan 26', n: 26, so3: 32.5),
  CatalogFertiliser('Saletrosan 30', n: 30, so3: 17.5),
  CatalogFertiliser('Saletromag 25', n: 25, mgo: 6.5, so3: 17.5),
  CatalogFertiliser('fertiliser.ammonium_sulphate', n: 21, so3: 60),
  CatalogFertiliser('Polifoska 21', n: 21, mgo: 4, so3: 35),
  CatalogFertiliser('RSM 28', type: _liquid, n: 35.8),
  CatalogFertiliser('RSM 30', type: _liquid, n: 39),
  CatalogFertiliser('RSM 32', type: _liquid, n: 42.2),
  // compound
  CatalogFertiliser('Polidap 18-46', n: 18, p2o5: 46, so3: 5),
  CatalogFertiliser('Polifoska 6', n: 6, p2o5: 20, k2o: 30, so3: 7),
  CatalogFertiliser('Polifoska 8', n: 8, p2o5: 24, k2o: 24, so3: 9),
  CatalogFertiliser(
    'Amofoska 4-12-12',
    n: 4,
    p2o5: 12,
    k2o: 12,
    cao: 14,
    mgo: 2,
    so3: 20,
  ),
  CatalogFertiliser(
    'Amofoska 4-12-20',
    n: 4,
    p2o5: 12,
    k2o: 20,
    cao: 14,
    mgo: 14,
  ),
  // without nitrogen
  CatalogFertiliser('fertiliser.potash_salt', k2o: 60),
  CatalogFertiliser('fertiliser.superphosphate', p2o5: 40),
  CatalogFertiliser('fertiliser.kieserite', mgo: 25, so3: 50),
  CatalogFertiliser('fertiliser.lime', cao: 50),
  // natural
  CatalogFertiliser(
    'fertiliser.cattle_manure',
    type: _solidNatural,
    n: 2.7,
    p2o5: 2.25,
    k2o: 4.1,
  ),
  CatalogFertiliser(
    'fertiliser.pig_manure',
    type: _solidNatural,
    n: 4.3,
    p2o5: 2.73,
    k2o: 4.6,
  ),
  CatalogFertiliser(
    'fertiliser.cattle_urine',
    type: _liquidNatural,
    n: 2.6,
    p2o5: 0.2,
    k2o: 3.1,
  ),
  CatalogFertiliser(
    'fertiliser.pig_urine',
    type: _liquidNatural,
    n: 4.6,
    p2o5: 0.25,
    k2o: 2.3,
  ),
  CatalogFertiliser(
    'fertiliser.cattle_slurry',
    type: _liquidNatural,
    n: 3.3,
    p2o5: 1.4,
    k2o: 3.5,
  ),
  CatalogFertiliser(
    'fertiliser.pig_slurry',
    type: _liquidNatural,
    n: 4.2,
    p2o5: 1.4,
    k2o: 2.9,
  ),
];

/// Doses offered for one tap, in the unit of the type.
const commonDoses = <FertiliserType, List<String>>{
  FertiliserType.mineral: ['100', '150', '200', '250', '300', '400'],
  FertiliserType.mineralLiquid: ['100', '150', '200', '250'],
  FertiliserType.naturalSolid: ['20', '25', '30', '35'],
  FertiliserType.naturalLiquid: ['20', '30', '40', '45'],
};
