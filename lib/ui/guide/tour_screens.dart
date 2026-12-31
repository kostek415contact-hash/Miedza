import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/core/sample.dart';
import '../animals/animal_card.dart';
import '../home/app.dart';
import '../office/deadline_pages.dart';
import '../money/documents_page.dart';
import '../fields/fields_page.dart';
import '../animals/herd_moves_page.dart';
import '../animals/herd_plan.dart';
import '../records/journal_page.dart';
import '../fields/map_page.dart';
import '../animals/milk_page.dart';
import '../home/more_page.dart';
import '../fields/parcel_form.dart';
import '../money/profit_page.dart';
import '../rotation/rotation_page.dart';
import '../fields/soil_pages.dart';
import '../records/treatment_form.dart';
import '../money/warehouse_page.dart';

typedef _Screen = Widget Function(Farm demo);

/// The screens which have a guide, as shown on the made-up farm.
final tourScreens = <String, _Screen>{
  'start': tourHome['start']!,
  'fields': (f) => FieldsPage(farm: f),
  'map': (f) => MapPage(farm: f),
  'rotation': (f) => RotationPage(farm: f),
  'journal': (f) => JournalPage(farm: f),
  'soil': (f) => SoilPage(farm: f),
  'parcel': (f) => ParcelForm(farm: f),
  'spray': (f) => TreatmentForm(farm: f, cropId: '${samplePrefix}c1'),
  'barn': (f) => HerdPlanPage(farm: f),
  'animal': (f) => AnimalCardPage(farm: f, id: '${samplePrefix}a0'),
  'milk': (f) => MilkPage(farm: f),
  'movelist': (f) => MovesPage(farm: f),
  'stock': (f) => WarehousePage(farm: f),
  'documents': (f) => DocumentsPage(farm: f),
  'profit': (f) => ProfitPage(farm: f),
  'deadlines': (f) => DeadlinesPage(farm: f),
  'more': (f) => MorePage.example(f),
};

/// The places of the menu are shown with the menu around them.
final tourHome = <String, _Screen>{
  for (final place in ['start', 'fields', 'barn', 'stock'])
    place: (f) => exampleHome(f, place),
};
