import 'package:material_ui/material_ui.dart';

import '../data/agency_crops.dart';
import '../data/farm.dart';
import '../l10n/strings.dart';
import 'widgets.dart';
import 'stage.dart';

/// The outside services the app asks, and the addresses which can be changed.
class IntegrationsPage extends StatefulWidget {
  const IntegrationsPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<IntegrationsPage> createState() => _IntegrationsPageState();
}

class _IntegrationsPageState extends State<IntegrationsPage> {
  Farm get farm => widget.farm;

  late final _address = TextEditingController(text: _current);
  String? _error;

  String get _current =>
      farm.agencyAddress.isEmpty ? agencyDefaultAddress : farm.agencyAddress;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  void _save(String typed) {
    if (typed.isNotEmpty && !usableAgencyAddress(typed)) {
      setState(() => _error = t('integrations.wrong'));
      return;
    }
    farm.setAgencyAddress(typed == agencyDefaultAddress ? '' : typed);
    _address.text = _current;
    setState(() => _error = null);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t('integrations.saved'))));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const FormFooter(),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t('integrations.title')),
    ),
    body: PageBody(
      children: [
        Text(
          t('integrations.arimr'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(t('integrations.arimr_info')),
        const SizedBox(height: 8),
        Text(
          t('integrations.warning'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _address,
          maxLines: null,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: t('integrations.address'),
            errorText: _error,
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () => _save(_address.text.trim()),
          child: Text(t('integrations.save')),
        ),
        TextButton(
          onPressed: () => _save(''),
          child: Text(t('integrations.default')),
        ),
      ],
    ),
  );
}
