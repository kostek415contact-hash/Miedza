import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/sample.dart';
import 'animal_card.dart';
import 'app.dart';
import 'deadline_pages.dart';
import 'documents_page.dart';
import 'fields_page.dart';
import 'herd_moves_page.dart';
import 'herd_plan.dart';
import 'journal_page.dart';
import 'map_page.dart';
import 'milk_page.dart';
import 'more_page.dart';
import 'parcel_form.dart';
import 'profit_page.dart';
import 'rotation_page.dart';
import 'soil_pages.dart';
import 'treatment_form.dart';
import 'warehouse_page.dart';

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
