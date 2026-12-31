import 'package:material_ui/material_ui.dart';

import '../../data/sync/sync_status.dart';
import '../../l10n/strings.dart';
import '../settings/sync_page.dart';

/// One line with the state of synchronisation; a tap opens the details.
class SyncBar extends StatelessWidget {
  const SyncBar({super.key, required this.status});

  final SyncStatus status;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: status,
    builder: (context, _) {
      final sync = status.sync;
      // without a server there is nothing to say
      if (sync.server.isEmpty) return const SizedBox.shrink();
      final message = status.message;
      final last = DateTime.tryParse(sync.lastSync);
      final problem = !sync.loggedIn || message != null;
      final text = message != null
          ? t(message.key, message.args)
          : !sync.loggedIn
          ? t('sync.bar.off')
          : last == null
          ? t('sync.never')
          : t('sync.bar.ok', {
              'time': '${last.hour}:${last.minute.toString().padLeft(2, '0')}',
            });
      final colors = Theme.of(context).colorScheme;
      return Material(
        color: problem ? colors.errorContainer : colors.surfaceContainer,
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => SyncPage(status: status)),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  Icon(
                    problem ? Icons.cloud_off : Icons.cloud_done_outlined,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
