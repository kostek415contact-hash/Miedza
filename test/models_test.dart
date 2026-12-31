import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/domain/fields/models.dart';

Crop crop(
  String id,
  int area, {
  int season = 2027,
  DateTime? sown,
  DateTime? ended,
  CropKind kind = CropKind.main,
  String parcel = 'p',
}) => Crop(
  id: id,
  name: id,
  season: season,
  parts: [CropPart(parcel, area)],
  kind: kind,
  sownOn: sown,
  endedOn: ended,
  endKind: ended == null ? null : EndKind.harvest,
);

void main() {
  test('hectares are parsed into ares without rounding errors', () {
    expect(parseHectares('4,20'), 420);
    expect(parseHectares(' 4.2 '), 420);
    expect(parseHectares('8'), 800);
    expect(parseHectares('0'), isNull);
    expect(parseHectares('1,234'), isNull);
    expect(parseHectares('-1'), isNull);
    expect(parseHectares('abc'), isNull);
    expect(formatHectares(405), '4,05');
  });

  test('crops side by side add up', () {
    expect(
      peakUsage('p', [crop('a', 420), crop('b', 260), crop('c', 120)]),
      800,
    );
  });

  test('a catch crop after the harvest does not add to the main crop', () {
    final main = crop('a', 800, ended: DateTime(2027, 8, 1));
    final next = crop(
      'b',
      800,
      sown: DateTime(2027, 8, 1),
      kind: CropKind.catchCrop,
    );
    expect(peakUsage('p', [main, next]), 800);
  });

  test('overlapping crops are detected across seasons', () {
    final old = crop('a', 500, season: 2027);
    final winter = crop('b', 500, season: 2028, sown: DateTime(2027, 9, 20));
    expect(peakUsage('p', [old, winter]), 1000);
  });

  test('undersown crops and other parcels are not counted', () {
    expect(
      peakUsage('p', [
        crop('a', 500),
        crop('b', 500, kind: CropKind.undersown),
        crop('c', 500, parcel: 'q'),
      ]),
      500,
    );
  });

  test('a crop survives a round trip, also over two parcels', () {
    const original = Crop(
      id: 'x',
      name: 'kukurydza',
      season: 2027,
      parts: [CropPart('p', 260), CropPart('q', 100)],
      plotLabel: 'B',
      eppo: 'ZEAMX',
    );
    final ended = original.finish(
      DateTime(2027, 10, 5),
      EndKind.harvest,
      yieldPerHa: '9,5',
    );
    final copy = Crop.fromJson('x', ended.toJson());
    expect(copy.area, 360);
    expect(copy.areaOn('q'), 100);
    expect(copy.endedOn, DateTime(2027, 10, 5));
    expect(copy.yieldPerHa, '9,5');
    expect(copy.reopen().ended, isFalse);
  });
}
