/// A farm held only in memory, for showing the screens with something on them.
library;

import '../../domain/office/business.dart';
import '../../domain/records/field_work.dart';
import '../../domain/animals/herd.dart';
import '../../domain/fields/soil.dart';
import 'farm.dart';
import 'husbandry.dart';
import 'sample.dart';
import 'store.dart';

/// Nothing written here reaches the user's records.
Farm demoFarm({DateTime Function()? clock}) {
  final f = Farm(Store.memory(), clock: clock);
  f.loadSample();
  // two made-up rectangles, one beside the other
  for (final (i, p) in f.allParcels.indexed.toList()) {
    final west = 19.0 + i * 0.004, east = west + (i == 0 ? 0.0032 : 0.0016);
    f.saveParcel(
      p.withOutline(
        'POLYGON(($west 52.0,$east 52.0,$east 52.0022,$west 52.0022,$west 52.0))',
      ),
    );
  }
  f.saveWork(
    Work(
      id: '${samplePrefix}w2',
      cropId: '${samplePrefix}c2',
      kind: WorkKind.harrowing,
      date: addDays(f.today, -20),
      done: true,
    ),
  );
  f.saveAnimal(
    const Animal(
      id: '${samplePrefix}a2',
      kind: HerdKind.heifer,
      name: 'Łaciata',
      tag: 'PL000000000002',
      building: '${samplePrefix}b1',
      place: 's0-2',
    ),
  );
  // a move waiting to be done
  final first = f.animals.firstWhere((a) => a.id == '${samplePrefix}a0');
  f.saveAnimal(
    first.change({'to_building': '${samplePrefix}b1', 'to_place': 's0-3'}),
  );
  for (final (i, litres) in [24.0, 17.5].indexed) {
    f.saveReading('milk', '${samplePrefix}a$i', addDays(f.today, -1), litres);
  }
  f.savePaper(
    Paper(
      id: '${samplePrefix}d1',
      kind: PaperKind.invoice,
      number: 'FV 1/1',
      party: 'Przykładowa hurtownia',
      date: addDays(f.today, -30),
      lines: const [
        Line(
          name: 'Mocznik',
          category: Category.fertiliser,
          quantity: 1000,
          unit: 'kg',
          value: 2400,
        ),
        Line(
          name: 'Olej napędowy',
          category: Category.fuel,
          quantity: 300,
          unit: 'l',
          value: 1900,
        ),
      ],
    ),
  );
  f.saveSoilTest(
    SoilTest(
      id: '${samplePrefix}s1',
      parcelId: f.allParcels.first.id,
      date: addDays(f.today, -200),
      category: SoilCategory.medium,
      ph: '5.8',
      p2o5: '14',
      k2o: '16',
      mg: '6',
    ),
  );
  f.saveMachine(
    Machine(
      id: '${samplePrefix}m1',
      name: 'Ciągnik (przykład)',
      inspection: addDays(f.today, 40),
    ),
  );
  return f;
}
