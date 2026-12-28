/// Seed to sow in kg/ha: [plants] per m² wanted, [tgw] the weight of a
/// thousand grains in grams, [germination] in percent.
double seedRate(double plants, double tgw, double germination) =>
    plants * tgw / germination;
