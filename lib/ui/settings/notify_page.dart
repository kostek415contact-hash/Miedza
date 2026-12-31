import 'package:material_ui/material_ui.dart';

import '../../data/core/farm.dart';
import '../../data/device/notifier.dart';
import '../../l10n/strings.dart';
import '../common/stage.dart';
import '../common/widgets.dart';
import '../common/kit.dart';

class NotifyPage extends StatelessWidget {
  const NotifyPage({super.key, required this.farm, this.sink});

  final Farm farm;

  /// Null on a computer, which gets no notifications.
  final NotificationSink? sink;

  Future<void> _test(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    String message;
    try {
      if (await sink!.permit()) {
        await sink!.showNow(t('notify.test_title'), t('notify.test_body'));
        message = t('notify.sent');
      } else {
        message = t('notify.denied');
      }
    } catch (e) {
      message = t('notify.failed', {'error': e});
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final s = farm.notify;
      final time = TimeOfDay(hour: s.hour, minute: s.minute);
      Widget toggle(String key, bool value, ValueChanged<bool>? change) =>
          SwitchListTile(
            title: Text(t('notify.$key')),
            subtitle: Text(t('notify.$key.when')),
            value: value,
            onChanged: change,
          );
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('notify.title')),
        ),
        bottomNavigationBar: Navigator.canPop(context)
            ? const FormFooter()
            : null,
        body: PageBody(
          children: [
            if (sink == null) ...[Text(t('notify.phone_only')), gap],
            toggle('on', s.on, (v) => farm.setNotify(s.copyWith(on: v))),
            const Divider(),
            toggle(
              'animals',
              s.animals,
              s.on ? (v) => farm.setNotify(s.copyWith(animals: v)) : null,
            ),
            toggle(
              'money',
              s.money,
              s.on ? (v) => farm.setNotify(s.copyWith(money: v)) : null,
            ),
            toggle(
              'harvest',
              s.harvest,
              s.on ? (v) => farm.setNotify(s.copyWith(harvest: v)) : null,
            ),
            toggle(
              'checks',
              s.checks,
              s.on ? (v) => farm.setNotify(s.copyWith(checks: v)) : null,
            ),
            toggle(
              'other',
              s.other,
              s.on ? (v) => farm.setNotify(s.copyWith(other: v)) : null,
            ),
            ListTile(
              title: Text(t('notify.time')),
              trailing: Text(
                '${'${s.hour}'.padLeft(2, '0')}:'
                '${'${s.minute}'.padLeft(2, '0')}',
              ),
              enabled: s.on,
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: time,
                );
                if (picked == null) return;
                farm.setNotify(
                  farm.notify.copyWith(
                    hour: picked.hour,
                    minute: picked.minute,
                  ),
                );
              },
            ),
            gap,
            if (sink != null)
              OutlinedButton(
                onPressed: () => _test(context),
                child: Text(t('notify.test')),
              ),
            gap,
            Explain(children: [Text(t('notify.note'))]),
          ],
        ),
      );
    },
  );
}
