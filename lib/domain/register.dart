/// A product from the ministry's register of plant protection products.
class RegisterProduct {
  const RegisterProduct(this.name, this.permitNo, this.type, this.useUntil);

  final String name;
  final String permitNo;
  final String type;

  /// Last day the product may be used; null when not given.
  final DateTime? useUntil;
}

/// One registered use of a product: crop, pest, dose and timing, in the words
/// of the register.
class RegisterUse {
  const RegisterUse(
    this.product,
    this.crops,
    this.pest,
    this.dose,
    this.timing,
  );

  final RegisterProduct product;
  final String crops;
  final String pest;
  final String dose;
  final String timing;

  /// Whether the use lists the crop [name].
  bool covers(String name) {
    final wanted = name.trim().toLowerCase();
    return crops.toLowerCase().split(',').any((c) => c.trim() == wanted);
  }

  /// The maximum single dose, when the text states it per hectare.
  ({double value, String unit})? get maxDose {
    final m = RegExp(
      r'maksymalna[^:]*:\s*(\d+(?:[.,]\d+)?)\s*(l|kg|g|ml)\s*/\s*ha',
      caseSensitive: false,
    ).firstMatch(dose);
    if (m == null) return null;
    return (
      value: double.parse(m[1]!.replaceAll(',', '.')),
      unit: '${m[2]!.toLowerCase()}/ha',
    );
  }
}

class Register {
  Register(this.date, this.products, this.uses);

  factory Register.fromJson(Map<String, Object?> j) {
    final strings = (j['strings'] as List).cast<String>();
    final products = [
      for (final p in j['products'] as List)
        RegisterProduct(
          (p as List)[0] as String,
          p[1] as String,
          strings[p[2] as int],
          DateTime.tryParse(p[3] as String),
        ),
    ];
    return Register(DateTime.parse(j['date'] as String), products, [
      for (final u in j['uses'] as List)
        RegisterUse(
          products[(u as List)[0] as int],
          strings[u[1] as int],
          strings[u[2] as int],
          strings[u[3] as int],
          strings[u[4] as int],
        ),
    ]);
  }

  static final empty = Register(null, const [], const []);

  /// Day the register was published.
  final DateTime? date;
  final List<RegisterProduct> products;
  final List<RegisterUse> uses;

  RegisterProduct? byName(String name) {
    final wanted = name.trim().toLowerCase();
    return products.where((p) => p.name.toLowerCase() == wanted).firstOrNull;
  }

  RegisterProduct? byPermit(String permitNo) =>
      products.where((p) => p.permitNo == permitNo.trim()).firstOrNull;

  /// Names containing [typed], those starting with it first.
  List<String> search(String typed, {int max = 20}) {
    final q = typed.trim().toLowerCase();
    if (q.length < 2) return const [];
    final starts = <String>[], contains = <String>[];
    for (final p in products) {
      final name = p.name.toLowerCase();
      if (name.startsWith(q)) {
        starts.add(p.name);
      } else if (name.contains(q)) {
        contains.add(p.name);
      }
    }
    return [...starts, ...contains].take(max).toList();
  }

  /// Uses on the crop [crop], optionally of one product only.
  List<RegisterUse> usesFor(String crop, {RegisterProduct? product}) => [
    for (final u in uses)
      if ((product == null || u.product == product) && u.covers(crop)) u,
  ];
}
