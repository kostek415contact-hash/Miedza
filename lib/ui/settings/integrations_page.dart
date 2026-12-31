import 'package:material_ui/material_ui.dart';

import '../../data/imports/agency_crops.dart';
import '../../data/core/farm.dart';
import '../../data/core/store.dart';
import '../../domain/records/preset.dart';
import '../../l10n/strings.dart';
import '../fields/agency_crops_page.dart';
import '../office/application_import.dart';
import '../fields/copernicus_setup.dart';
import '../office/deadline_pages.dart';
import '../common/kit.dart';
import '../common/links.dart';
import '../fields/map_page.dart';
import '../common/mock.dart';
import '../fields/outside_page.dart';
import '../records/spray_window_page.dart';
import '../common/stage.dart';
import '../common/widgets.dart';

/// Sites of the offices and services, opened in the browser.
const officeSites = <(String, String)>[
  ('pue', 'https://www.gov.pl/web/arimr/platforma-uslug-elektronicznych'),
  ('irz', 'https://irz.arimr.gov.pl'),
  ('ksef', 'https://ksef.podatki.gov.pl'),
  ('tax', 'https://www.podatki.gov.pl/e-urzad-skarbowy/'),
  ('krus', 'https://www.gov.pl/web/krus'),
  ('piorin', 'https://piorin.gov.pl'),
  ('edwin', 'https://www.edwin.gov.pl'),
  ('agrofagi', 'https://www.agrofagi.com.pl'),
  ('geoportal', 'https://mapy.geoportal.gov.pl'),
  ('drought', 'https://susza.iung.pulawy.pl'),
  ('weather', 'https://meteo.imgw.pl'),
];

/// The outside services: what the app fetches by itself, the sites of the
/// offices and the user's own links.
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

  Future<void> _open(Widget page) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => page),
    );
    if (mounted) setState(() {});
  }

  /// One thing the app does with an outside service.
  Widget _feature(
    String id,
    IconData icon, {
    VoidCallback? onTap,
    bool ready = false,
  }) => InfoCard(
    leading: Icon(icon, size: 30),
    title: t('integrations.$id'),
    sub: [
      if (ready) t('integrations.ready'),
      t('integrations.${id}_info'),
    ].join(' · '),
    onTap: onTap,
  );

  Future<void> _addLink() async {
    var name = '', url = 'https://';
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(t('integrations.add_link')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              decoration: InputDecoration(labelText: t('integrations.name')),
              onChanged: (v) => name = v,
            ),
            TextFormField(
              initialValue: url,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: t('integrations.address')),
              onChanged: (v) => url = v,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t('action.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t('action.save')),
          ),
        ],
      ),
    );
    if (yes != true) return;
    final address = Uri.tryParse(url.trim());
    if (name.trim().isEmpty ||
        address == null ||
        !(address.isScheme('https') || address.isScheme('http')) ||
        address.host.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('integrations.bad_link'))));
      }
      return;
    }
    farm.savePreset(
      Preset(
        id: Store.newId(),
        form: 'link',
        name: name.trim(),
        data: {'url': url.trim()},
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final account = copernicusAccount(farm);
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('integrations.title')),
      ),
      body: PageBody(
        maxWidth: 1100,
        children: split(
          context,
          [
            Group(
              title: t('integrations.in_app'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _feature(
                    'parcels',
                    Icons.map_outlined,
                    onTap: () => _open(MapPage(farm: farm)),
                  ),
                  _feature(
                    'crops',
                    Icons.travel_explore,
                    onTap: () => _open(AgencyCropsPage(farm: farm)),
                  ),
                  _feature(
                    'application',
                    Icons.upload_file,
                    onTap: () async {
                      await importApplication(context, farm);
                    },
                  ),
                  _feature(
                    'dates',
                    Icons.event_available,
                    onTap: () => _open(DeadlinesPage(farm: farm)),
                  ),
                  _feature(
                    'spray_weather',
                    Icons.air,
                    onTap: () => _open(SprayWindowPage(farm: farm)),
                  ),
                  _feature(
                    'warnings',
                    Icons.warning_amber,
                    onTap: () => _open(OutsidePage(farm: farm)),
                  ),
                  _feature('registers', Icons.menu_book_outlined),
                  _feature('updates', Icons.system_update),
                  _feature('server', Icons.sync),
                ],
              ),
            ),
            Group(
              title: t('integrations.ndvi'),
              child: account.isEmpty
                  ? Fold(
                      title: t('integrations.ndvi_connect'),
                      children: [
                        CopernicusSetup(
                          farm: farm,
                          onSaved: () => setState(() {}),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _feature(
                          'satellite',
                          Icons.satellite_alt_outlined,
                          ready: true,
                          onTap: () => _open(OutsidePage(farm: farm)),
                        ),
                        TextButton(
                          onPressed: () {
                            farm.store.setLocal('copernicus', '');
                            setState(() {});
                          },
                          child: Text(t('outside.forget')),
                        ),
                      ],
                    ),
            ),
          ],
          [
            Group(
              title: t('integrations.sites'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (id, url) in officeSites)
                    InfoCard(
                      leading: const Icon(Icons.open_in_new),
                      title: t('integrations.site.$id'),
                      sub: t('integrations.site.${id}_info'),
                      onTap: () => openLink(context, url),
                    ),
                ],
              ),
            ),
            Group(
              title: t('integrations.own'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final link in farm.presets('link'))
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.link),
                        title: Text(link.name),
                        subtitle: Text('${link.data['url']}'),
                        onTap: () => openLink(context, '${link.data['url']}'),
                        trailing: farm.mayRemove('preset')
                            ? IconButton(
                                tooltip: t('action.delete'),
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () {
                                  farm.deletePreset(link.id);
                                  setState(() {});
                                },
                              )
                            : null,
                      ),
                    ),
                  if (farm.can('preset'))
                    OutlinedButton.icon(
                      icon: const Icon(Icons.add_link),
                      label: Text(t('integrations.add_link')),
                      onPressed: _addLink,
                    ),
                ],
              ),
            ),
            Fold(
              title: t('integrations.arimr'),
              children: [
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
          ],
        ),
      ),
    );
  }
}
