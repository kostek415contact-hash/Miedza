import 'package:material_ui/material_ui.dart';

import '../../data/maps/crop_shapes.dart';
import '../../data/core/farm.dart';
import '../../domain/fields/models.dart';
import '../../domain/fields/shapes.dart';
import '../../l10n/strings.dart';
import '../common/widgets.dart';

/// Asks before the other crops give up the ground [shape] of [crop] covers.
/// Returns them as they are to be saved; null when the drawing is not to be
/// kept. [ask] shows the question also when nothing else changes.
Future<List<Crop>?> makeRoomFor(
  BuildContext context,
  Farm farm,
  Crop crop,
  Rings shape, {
  required String title,
  String question = '',
  bool ask = false,
}) async {
  final changed = <Crop>[];
  final list = <String>[];
  for (final (old, _) in farm.covered(crop, shape)) {
    final left = farm.giveUp(old, shape);
    if (left == null) {
      await confirm(
        context,
        title,
        t('overlap.whole', {'name': old.name}),
        t('action.ok'),
      );
      return null;
    }
    changed.add(left);
    list.add(
      '${old.name}: ${formatArea(old.area * 100)} → ${formatArea(left.area * 100)}',
    );
  }
  if (!ask && changed.isEmpty) return changed;
  final yes = await confirm(
    context,
    title,
    [
      if (question.isNotEmpty) question,
      if (list.isNotEmpty) t('cut.less', {'list': list.join('\n')}),
    ].join('\n\n'),
    t('action.save'),
  );
  return yes ? changed : null;
}
