import 'package:material_ui/material_ui.dart';

import '../../domain/office/application_info.dart';
import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';

/// Numbers and payments of the application of one season.
class ApplicationSummary extends StatelessWidget {
  const ApplicationSummary(this.info, {super.key});

  final ApplicationInfo info;

  Widget _row(String name, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(name)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t('application.title', {'season': info.season}),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (info.document.isNotEmpty)
            _row(t('application.document'), info.document),
          if (info.status.isNotEmpty)
            _row(t('application.status'), info.status),
          if (info.producer.isNotEmpty)
            _row(t('application.producer'), info.producer),
          if (info.payments.isNotEmpty) const Divider(),
          for (final p in info.payments)
            _row(p.name, '${formatHectares(p.ares)} ha'),
          for (final w in info.welfare) Text(w),
        ],
      ),
    ),
  );
}
