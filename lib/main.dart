import 'data/vet_register.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'data/farm.dart';
import 'data/register_asset.dart';
import 'data/store.dart';
import 'l10n/strings.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    final store = Store.open(p.join(dir.path, 'miedza.db'));
    // forms use it once it is ready
    unawaited(loadRegister(dir.path));
    unawaited(loadVetRegister(dir.path));
    final farm = Farm(store);
    runApp(MiedzaApp(farm: farm, checkUpdates: true));
    unawaited(farm.refreshSchedule());
  } catch (error) {
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(child: Text(t('error.storage', {'error': error}))),
        ),
      ),
    );
  }
}
