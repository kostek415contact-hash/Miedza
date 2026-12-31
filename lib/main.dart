import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'data/ai/ai_engine.dart';
import 'data/core/farm.dart';
import 'data/registers/register_asset.dart';
import 'data/core/store.dart';
import 'data/registers/vet_register.dart';
import 'l10n/strings.dart';
import 'ui/home/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // the model server must not stay behind after the window is closed
  AppLifecycleListener(
    onExitRequested: () async {
      AiEngine.instance.stop();
      return AppExitResponse.exit;
    },
  );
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
