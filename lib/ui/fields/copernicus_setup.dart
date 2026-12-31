import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/device/device_security.dart';
import '../../data/core/farm.dart';
import '../../data/maps/outside.dart';
import '../../data/sync/updater.dart';
import '../../l10n/strings.dart';
import '../common/links.dart';
import '../common/widgets.dart';

/// Where the user makes the client whose id and secret are asked for here.
const copernicusPanel =
    'https://shapps.dataspace.copernicus.eu/dashboard/#/account/settings';

/// The saved account, empty when there is none. The secret is sealed.
Map<String, Object?> copernicusAccount(Farm farm) {
  final saved = farm.store.local('copernicus');
  return saved.isEmpty
      ? const {}
      : (jsonDecode(saved) as Map).cast<String, Object?>();
}

/// How to get the two values, step by step, and the place to paste them. They
/// are tried at once, so a mistake is seen here and not later.
class CopernicusSetup extends StatefulWidget {
  const CopernicusSetup({super.key, required this.farm, required this.onSaved});

  final Farm farm;
  final VoidCallback onSaved;

  @override
  State<CopernicusSetup> createState() => _CopernicusSetupState();
}

class _CopernicusSetupState extends State<CopernicusSetup> {
  final _id = TextEditingController(), _secret = TextEditingController();
  static const _security = DeviceSecurity();
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    _id.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _paste(TextEditingController into) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (mounted && data?.text != null) into.text = data!.text!.trim();
  }

  Future<void> _keep() async {
    final id = _id.text.trim(), secret = _secret.text.trim();
    if (id.isEmpty || secret.isEmpty) {
      setState(() => _error = 'ndvi.both');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? problem;
    try {
      await copernicusToken(id, secret);
    } on HttpStatusException catch (e) {
      problem = e.status == 400 || e.status == 401
          ? 'ndvi.wrong'
          : 'ndvi.no_answer';
    } catch (_) {
      problem = 'ndvi.no_answer';
    }
    if (problem == null) {
      final sealed = await _security.seal(
        secret,
        slot: 'copernicus-${widget.farm.store.device}',
      );
      widget.farm.store.setLocal(
        'copernicus',
        jsonEncode({'id': id, 'secret': sealed}),
      );
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = problem;
    });
    if (problem == null) {
      _secret.clear();
      widget.onSaved();
    }
  }

  Widget _field(TextEditingController c, String label, {bool hide = false}) =>
      TextField(
        controller: c,
        obscureText: hide,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: IconButton(
            tooltip: t('ndvi.paste'),
            icon: const Icon(Icons.content_paste),
            onPressed: () => _paste(c),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(t('ndvi.about')),
      gap,
      for (var n = 1; n <= 5; n++) ...[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            CircleAvatar(radius: 13, child: Text('$n')),
            Expanded(child: Text(t('ndvi.step$n'))),
          ],
        ),
        if (n == 1)
          LinkButton(
            label: t('outside.ndvi_account'),
            url: 'https://dataspace.copernicus.eu',
          )
        else if (n == 2)
          LinkButton(label: t('ndvi.panel'), url: copernicusPanel)
        else
          const SizedBox(height: 8),
      ],
      _field(_id, 'Client ID'),
      const SizedBox(height: 8),
      _field(_secret, 'Client secret', hide: true),
      if (_error case final e?)
        Text(
          t(e),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      gap,
      FilledButton(
        onPressed: _busy ? null : _keep,
        child: Text(t(_busy ? 'ndvi.checking' : 'ndvi.save')),
      ),
    ],
  );
}
