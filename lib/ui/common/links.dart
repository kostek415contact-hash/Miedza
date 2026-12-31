import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/strings.dart';

/// Opens an address in the browser; when that fails it is copied instead.
Future<void> openLink(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  var opened = false;
  try {
    opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    // no browser to ask
  }
  if (opened) return;
  await Clipboard.setData(ClipboardData(text: url));
  messenger.showSnackBar(SnackBar(content: Text(t('link.copied'))));
}

class LinkButton extends StatelessWidget {
  const LinkButton({super.key, required this.label, required this.url});

  final String label, url;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.open_in_new),
    label: Text(label),
    onPressed: () => openLink(context, url),
  );
}
