import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/data/imports/field_list_save.dart';
import 'package:miedza/data/maps/crop_shapes.dart';
import 'package:miedza/domain/assistant/assistant.dart';
import 'package:miedza/domain/assistant/command.dart';
import 'package:miedza/domain/fields/geo.dart';
import 'package:miedza/domain/fields/models.dart';
import 'package:miedza/domain/fields/shapes.dart';
import 'package:miedza/domain/office/field_list.dart';
import 'package:miedza/l10n/strings.dart';

const parcel = 'POLYGON((17 52, 17.002 52, 17.002 52.001, 17 52.001, 17 52))';
const west = 'POLYGON((17 52, 17.001 52, 17.001 52.001, 17 52.001, 17 52))';

void main() {
  Farm farm() {
    final farm = Farm(Store.memory(), clock: () => DateTime(2027, 5, 1));
    farm.saveParcel(
      const Parcel(id: 'p', number: '7', area: 152, outline: parcel),
    );
    return farm;
  }

  Crop crop(String id, String name, int area, {String shape = ''}) => Crop(
    id: id,
    name: name,
    season: 2027,
    plotLabel: id,
    shape: shape,
    parts: [CropPart('p', area)],
  );

  ListRow row(String label, String name) => ListRow(
    line: 2,
    season: 2027,
    parcel: '7',
    label: label,
    date: DateTime(2027, 4, 1),
    ares: 152,
    crop: name,
    kind: ListKind.work,
    action: 'Bronowanie',
  );

  test('a crop from a list does not hide a drawing', () {
    final f = farm()..saveCrop(crop('A', 'Jęczmień', 76, shape: west));
    saveFieldList(f, [row('B', 'Owies')]);
    final added = f.crops.firstWhere((c) => c.name == 'Owies');
    final whole = areaOf(parseOutline(parcel));
    expect(areaOf(f.geometryOf(added)!), closeTo(whole / 2, whole / 50));
    expect(f.crops.firstWhere((c) => c.id == 'A').shape, west);
  });

  test('a list names a drawn crop under another letter or a fuller name', () {
    final f = farm()..saveCrop(crop('A', 'Pszenica ozima', 76, shape: west));
    saveFieldList(f, [row('A', 'Pszenica')]);
    expect(f.crops, hasLength(1));
    saveFieldList(f, [row('C', 'Pszenica ozima')]);
    expect(f.crops, hasLength(1));
    expect(f.crops.single.shape, west);
  });

  test('a question without its mark is still a question', () {
    bool asks(String s) => asksAbout(
      s,
      t('say.ask.first').split(','),
      t('say.ask.any').split(','),
    );
    expect(asks('kiedy mogę zebrać pszenicę'), isTrue);
    expect(asks('co się zbliża'), isTrue);
    expect(asks('skosiłem łąkę'), isFalse);
    expect(asks('po orce posiałem owies'), isFalse);
  });

  test('a work the farmer did not name is left out', () {
    Said said(String kind, String text) =>
        (kind: kind, text: text, crop: '', parcel: '', product: '');
    const sentence = 'wczoraj zaorałem pod ziemniaki, a dziś opryskałem';
    bool named(String kind, String s) =>
        entryOf(s, {kind: t('say.words.$kind').split(',')}) != null;
    final kept = onlyNamed(
      [
        said('ploughing', 'zaorałem pod ziemniaki'),
        said('harrowing', 'pod ziemniaki'),
        said('cultivation', ''),
        said('spray', 'dziś opryskałem'),
      ],
      named,
      sentence,
    );
    expect([for (final s in kept) s.kind], ['ploughing', 'spray']);
  });
}
