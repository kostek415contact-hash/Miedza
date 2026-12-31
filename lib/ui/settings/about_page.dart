import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';
import '../../version.dart';
import '../common/links.dart';
import '../common/stage.dart';
import 'terms_page.dart';
import '../common/widgets.dart';

var _added = false;

/// The licences the packages do not bring themselves.
void _addLicenses() {
  if (_added) return;
  _added = true;
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Barlow',
    ], await rootBundle.loadString('assets/barlow/OFL.txt'));
    yield LicenseEntryWithLineBreaks([
      'llama.cpp',
    ], await rootBundle.loadString('assets/llama/LICENSE'));
    yield LicenseEntryWithLineBreaks([
      'Miedza',
    ], await rootBundle.loadString('LICENSE'));
  });
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const FormFooter(),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t('about.title')),
    ),
    body: PageBody(
      children: [
        Text(
          t('settings.version', {'version': appVersion}),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        gap,
        Text(t('about.what')),
        gap,
        Text(t('about.license')),
        gap,
        Text(t('about.warning')),
        gap,
        Text(t('about.data')),
        gap,
        Text(t('about.sources')),
        gap,
        Text(t('about.ai')),
        const LinkButton(
          label: 'github.com/kostek415contact-hash/Miedza',
          url: 'https://github.com/kostek415contact-hash/Miedza',
        ),
        for (final privacy in [false, true])
          OutlinedButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => TermsPage(privacy: privacy),
              ),
            ),
            child: Text(t(privacy ? 'privacy.title' : 'terms.title')),
          ),
        gap,
        FilledButton.icon(
          icon: const Icon(Icons.article_outlined),
          label: Text(t('about.licenses')),
          onPressed: () {
            _addLicenses();
            showLicensePage(
              context: context,
              applicationName: 'Miedza',
              applicationVersion: appVersion,
              applicationLegalese: 'Copyright (c) 2026 kostek415contact-hash',
            );
          },
        ),
      ],
    ),
  );
}
