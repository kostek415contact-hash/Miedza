import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/ai/assistant_facts.dart';
import 'package:miedza/data/core/farm.dart';
import 'package:miedza/data/core/sample.dart';
import 'package:miedza/data/core/store.dart';
import 'package:miedza/domain/records/field_work.dart';
import 'package:miedza/ui/assistant/said.dart';

Farm _farm() =>
    Farm(Store.memory(), clock: () => DateTime(2027, 4, 12))..loadSample();

void main() {
  test('the facts name the crops and what is missing', () {
    final farm = _farm();
    final facts = farmFacts(farm);
    expect(facts, contains('12.04.2027'));
    for (final crop in farm.crops) {
      expect(facts, contains(crop.name));
    }
    expect(missing(farm), isNotEmpty);
  });

  test('what the model read becomes entries for the right crops', () {
    final farm = _farm();
    const sentence = 'wczoraj zaorałem pod ziemniaki a dziś kosiłem 101';
    final made = prepare(farm, const [
      (
        kind: 'ploughing',
        text: 'wczoraj zaorałem pod ziemniaki',
        crop: 'ziemniaki',
        parcel: '',
        product: '',
      ),
      (
        kind: 'mowing',
        text: 'dziś kosiłem 101',
        crop: '',
        parcel: '101',
        product: '',
      ),
    ], sentence);
    String name(String? id) => farm.crops.firstWhere((c) => c.id == id).name;
    expect(made.first.choice, WorkKind.ploughing);
    expect(made.first.date, DateTime(2027, 4, 11));
    expect(name(made.first.cropId), 'Ziemniak');
    expect(made.last.date, DateTime(2027, 4, 12));
    expect(name(made.last.cropId), 'Pszenica ozima');
  });
}
