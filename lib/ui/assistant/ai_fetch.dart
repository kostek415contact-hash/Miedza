import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../data/ai/ai_engine.dart';
import '../../l10n/strings.dart';

/// Keeps the screen on during long work on a phone.
Future<void> keepAwake(bool on) async {
  if (!AiEngine.instance.phone) return;
  try {
    await WakelockPlus.toggle(enable: on);
  } on Object {
    // only a comfort
  }
}

/// A download with its progress, shared by the pages of the assistant.
mixin AiFetch<T extends StatefulWidget> on State<T> {
  String? busy;
  double? progress;

  void report(String text);
  Future<void> look();

  Future<void> fetch(
    String label,
    Future<void> Function(Received onBytes) run,
  ) async {
    setState(() {
      busy = label;
      progress = null;
    });
    await keepAwake(true);
    var shown = -1;
    try {
      await run((got, total) {
        final percent = total == null ? got >> 20 : got * 100 ~/ total;
        if (percent == shown || !mounted) return;
        shown = percent;
        setState(() => progress = total == null ? null : got / total);
      });
    } on Object catch (e) {
      if (mounted) report(t('assistant.failed', {'error': e}));
    }
    await keepAwake(false);
    if (!mounted) return;
    setState(() {
      busy = null;
      progress = null;
    });
    await look();
  }

  Widget modelButton(AiModel model, bool has) {
    final gb = (model.megabytes / 1000).toStringAsFixed(1).replaceAll('.', ',');
    final engine = AiEngine.instance;
    return has
        ? OutlinedButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: Text(t('assistant.model.delete', {'size': gb})),
            onPressed: busy != null
                ? null
                : () async {
                    await engine.delete(model);
                    await look();
                  },
          )
        : FilledButton.icon(
            icon: const Icon(Icons.download),
            label: Text(t('assistant.model.get', {'size': gb})),
            onPressed: busy != null
                ? null
                : () => fetch(
                    t('assistant.model.loading'),
                    (on) => engine.downloadModel(model, on),
                  ),
          );
  }
}
