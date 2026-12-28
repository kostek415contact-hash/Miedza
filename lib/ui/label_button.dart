import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../data/labels.dart';
import '../domain/register.dart';
import '../l10n/strings.dart';

/// Downloads and opens the label of a registered product.
class LabelButton extends StatefulWidget {
  const LabelButton({super.key, required this.product});

  final RegisterProduct product;

  @override
  State<LabelButton> createState() => _LabelButtonState();
}

class _LabelButtonState extends State<LabelButton> {
  bool _busy = false;

  Future<void> _open() async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) =>
        messenger.showSnackBar(SnackBar(content: Text(text)));
    setState(() => _busy = true);
    try {
      final dir = await getApplicationSupportDirectory();
      final file = await fetchLabel(widget.product, dir.path);
      if (file == null) {
        say(t('label.none'));
      } else {
        final result = await OpenFilex.open(file.path, type: 'application/pdf');
        if (result.type != ResultType.done) {
          say(t('file.error', {'error': result.message}));
        }
      }
    } catch (_) {
      say(t('label.offline'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: _busy ? null : _open,
    child: Text(t(_busy ? 'uldk.loading' : 'label.open')),
  );
}
