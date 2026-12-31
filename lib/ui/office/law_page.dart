import 'package:material_ui/material_ui.dart';

import '../../data/registers/register_asset.dart';
import '../../l10n/strings.dart';
import '../common/links.dart';
import '../common/stage.dart';
import '../common/widgets.dart';

const _eli = 'https://api.sejm.gov.pl/eli/acts/DU';
const _eu = 'https://eur-lex.europa.eu/eli';

/// The rules by subject. Titles of legal acts are quoted as published, so
/// they stay in Polish.
const lawTopics = <String, List<(String, String)>>{
  'norms.sprays': [
    (
      'Ustawa o środkach ochrony roślin, Dz.U. 2026 poz. 624',
      '$_eli/2026/624/text.pdf',
    ),
    ('Rozporządzenie (WE) 1107/2009, art. 67', '$_eu/reg/2009/1107/oj'),
    ('Rozporządzenie (UE) 2023/564', '$_eu/reg_impl/2023/564/oj'),
    (
      'Warunki stosowania środków, Dz.U. 2026 poz. 353',
      'https://eli.gov.pl/api/acts/DU/2026/353/text/O/D20260353.pdf',
    ),
  ],
  'norms.nitrates': [
    ('Program azotanowy, Dz.U. 2023 poz. 244', '$_eli/2023/244/text.pdf'),
  ],
  'norms.water': [
    ('Program azotanowy, Dz.U. 2023 poz. 244', '$_eli/2023/244/text.pdf'),
  ],
  'norms.conditionality': [
    (
      'Ustawa o Planie Strategicznym WPR, Dz.U. 2026 poz. 1462',
      '$_eli/2026/1462/text.pdf',
    ),
  ],
  'norms.schemes': [
    (
      'Rozporządzenie o ekoschematach (tekst jednolity, Dz.U. 2026 poz. 1570)',
      'https://eli.gov.pl/api/acts/DU/2026/1570/text/I/D20261570.pdf',
    ),
    (
      'Ustawa o Planie Strategicznym WPR, Dz.U. 2026 poz. 1462',
      '$_eli/2026/1462/text.pdf',
    ),
  ],
  'norms.animals': [
    (
      'Ustawa o identyfikacji i rejestracji zwierząt, Dz.U. 2026 poz. 591',
      '$_eli/2026/591/text.pdf',
    ),
  ],
  'norms.treatment': [
    ('Rozporządzenie (UE) 2019/6, art. 108', '$_eu/reg/2019/6/oj'),
  ],
  'norms.fuel': [
    (
      'Ustawa o zwrocie podatku akcyzowego (tekst jednolity, Dz.U. 2026 poz. 546)',
      'https://isap.sejm.gov.pl/isap.nsf/download.xsp/WDU20260000546/O/D20260546.pdf',
    ),
  ],
};

/// Words of the trade, each explained under `term.<key>`.
const lawTerms = [
  'karencja',
  'prewencja',
  'zezwolenie',
  'eppo',
  'bbch',
  'djp',
  'ur',
  'tuz',
  'gaec',
  'smr',
  'ekoschemat',
  'ipm',
  'irz',
  'miedzyplon',
  'ksef',
  'kw',
];

class NormsPage extends StatefulWidget {
  const NormsPage({super.key});

  @override
  State<NormsPage> createState() => _NormsState();
}

class _NormsState extends State<NormsPage> {
  var _terms = false;
  var _find = '';

  bool _fits(Iterable<String> texts) =>
      texts.any((s) => s.toLowerCase().contains(_find));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget card(String title, List<Widget> children) => Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            ...children,
          ],
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('norms.title')),
      ),
      bottomNavigationBar: Navigator.canPop(context)
          ? const FormFooter()
          : null,
      body: PageBody(
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final terms in [false, true])
                ChoiceChip(
                  label: Text(t(terms ? 'norms.terms' : 'norms.rules')),
                  selected: _terms == terms,
                  onSelected: (_) => setState(() => _terms = terms),
                ),
            ],
          ),
          TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              labelText: t('norms.search'),
            ),
            onChanged: (v) => setState(() => _find = v.trim().toLowerCase()),
          ),
          gap,
          if (_terms)
            for (final term in lawTerms)
              if (_fits([t('term.$term.title'), t('term.$term')]))
                card(t('term.$term.title'), [Text(t('term.$term'))])
              else
                const SizedBox.shrink()
          else
            for (final MapEntry(key: key, value: acts) in lawTopics.entries)
              if (_fits([t(key), t('$key.plain'), for (final a in acts) a.$1]))
                card(t(key), [
                  Text(t('$key.plain')),
                  Text(t('$key.app'), style: theme.textTheme.bodySmall),
                  for (final (title, url) in acts)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: LinkButton(label: title, url: url),
                    ),
                ]),
          Text(t('norms.checked')),
          Text(t('norms.not_advice'), style: theme.textTheme.bodySmall),
          if (register.date != null)
            Text(t('norms.register', {'date': formatDate(register.date!)})),
        ],
      ),
    );
  }
}
