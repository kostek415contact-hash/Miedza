import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/fields/class_map.dart';
import 'package:miedza/domain/fields/geo.dart';

void main() {
  test('a newer reading names only the unnamed fields', () {
    List<List<GeoPoint>> box(double a, double b) =>
        parseOutline('POLYGON(($a 52,$b 52,$b 52.001,$a 52.001,$a 52))');
    final old = [
      ClassShape('', 100, box(17, 17.001)),
      ClassShape('RV', 100, box(17.001, 17.002)),
    ];
    final fresh = [
      ClassShape('RIVa', 100, box(17, 17.001)),
      ClassShape('RVI', 100, box(17.001, 17.002)),
    ];
    expect(fillNames(old, fresh).map((s) => s.name), ['RIVa', 'RV']);
    expect(fillNames(old, const []).first.name, '');
  });
}
