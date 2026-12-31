import 'package:material_ui/material_ui.dart';

import '../data/farm.dart';
import '../data/sample.dart';
import 'animal_card.dart';
import 'fields_page.dart';
import 'herd_plan.dart';
import 'milk_page.dart';
import 'parcel_form.dart';
import 'start_page.dart';
import 'treatment_form.dart';
import 'warehouse_page.dart';

/// The screens which have a guide, as shown on the made-up farm.
final tourScreens = <String, Widget Function(Farm demo)>{
  'start': (f) => StartPage(farm: f),
  'fields': (f) => FieldsPage(farm: f),
  'parcel': (f) => ParcelForm(farm: f),
  'spray': (f) => TreatmentForm(farm: f, cropId: '${samplePrefix}c1'),
  'barn': (f) => HerdPlanPage(farm: f),
  'animal': (f) => AnimalCardPage(farm: f, id: '${samplePrefix}a0'),
  'milk': (f) => MilkPage(farm: f),
  'stock': (f) => WarehousePage(farm: f),
};
