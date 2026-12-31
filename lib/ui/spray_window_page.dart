import 'package:material_ui/material_ui.dart';

import '../data/duties.dart';
import '../data/farm.dart';
import '../data/forecast.dart';
import '../domain/field_advice.dart';
import '../domain/geo.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import 'links.dart';
import 'widgets.dart';
import 'stage.dart';

String _one(double v) =>
    v.isNaN ? '–' : v.toStringAsFixed(1).replaceAll('.', ',');

/// The hours good for spraying, the bees, late blight and where the pests are
/// reported.
class SprayWindowPage extends StatefulWidget {
  const SprayWindowPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<SprayWindowPage> createState() => _SprayWindowState();
}

class _SprayWindowState extends State<SprayWindowPage> {
  Farm get farm => widget.farm;

  late final _drawn = [
    for (final p in farm.parcels)
      if (parseOutline(p.outline).isNotEmpty) p,
  ];
  late Parcel? _parcel = _drawn.firstOrNull;
  List<Hour>? _hours;
  String? _error;
  var _busy = false;

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final found = await fetchForecast(
        pointWithin(parseOutline(_parcel!.outline)),
      );
      if (mounted) setState(() => _hours = found);
    } catch (e) {
      if (mounted) setState(() => _error = t('outside.failed', {'error': e}));
    }
    if (mounted) setState(() => _busy = false);
  }

  bool get _potatoes => farm.crops.any(
    (c) =>
        c.season == farm.today.year &&
        !c.ended &&
        c.name.toLowerCase().startsWith(t('crops.potato').toLowerCase()),
  );

  Widget _title(String key) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 6),
    child: Text(t(key), style: Theme.of(context).textTheme.titleLarge),
  );

  List<Widget> _day(List<Hour> hours, DateTime day) {
    final colors = Theme.of(context).colorScheme;
    return [
      _title('spray.day.${day.weekday}'),
      Text(formatDate(day)),
      Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (var i = 0; i < hours.length; i++)
            if (DateUtils.isSameDay(hours[i].time, day) &&
                hours[i].time.hour >= 4 &&
                hours[i].time.hour <= 22)
              _chip(hours, i, colors),
        ],
      ),
    ];
  }

  Widget _chip(List<Hour> hours, int i, ColorScheme colors) {
    final x = hours[i];
    final v = sprayHour(hours, i, lowDrift: farm.lowDrift);
    final colour = v.no.isNotEmpty
        ? const Color(0xFFC62828)
        : v.care.isNotEmpty
        ? const Color(0xFFF9A825)
        : const Color(0xFF2E7D32);
    final why = [...v.no, ...v.care].map((k) => t('spray.$k')).join(', ');
    return ActionChip(
      color: WidgetStatePropertyAll(colour),
      side: BorderSide.none,
      label: Text(
        '${x.time.hour}',
        style: TextStyle(
          color: v.no.isEmpty && v.care.isNotEmpty
              ? Colors.black
              : Colors.white,
          fontWeight: FontWeight.w800,
        ),
      ),
      onPressed: () => ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              t('spray.detail', {
                'hour': x.time.hour,
                'wind': _one(x.wind),
                'gusts': _one(x.gusts),
                'temperature': _one(x.temperature),
                'delta': _one(deltaT(x.temperature, x.humidity)),
                'rain': _one(x.rain),
                'why': why.isEmpty ? t('spray.good') : why,
              }),
            ),
          ),
        ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final hours = _hours;
      final today = DateTime(farm.today.year, farm.today.month, farm.today.day);
      final blight = hours == null ? const <DateTime>[] : blightDays(hours);
      return Scaffold(
        bottomNavigationBar: const FormFooter(),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('spray.title')),
        ),
        body: PageBody(
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_drawn.isEmpty)
              Text(t('spray.no_outline'))
            else ...[
              Wrap(
                spacing: 6,
                children: [
                  for (final p in _drawn)
                    ChoiceChip(
                      label: Text(p.number),
                      selected: p.id == _parcel?.id,
                      onSelected: (_) => setState(() {
                        _parcel = p;
                        _hours = null;
                      }),
                    ),
                ],
              ),
              SwitchListTile(
                title: Text(t('spray.low_drift')),
                value: farm.lowDrift,
                onChanged: (v) => farm.setDuty('low_drift', v),
              ),
              FilledButton(
                onPressed: _busy ? null : _load,
                child: Text(t('spray.load')),
              ),
              Text(
                t('spray.source'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (_error case final e?) Text(e),
            if (hours != null) ...[
              Text(t('spray.legend')),
              for (var i = 0; i < 4; i++)
                ..._day(
                  hours,
                  DateTime(today.year, today.month, today.day + i),
                ),
            ],
            _title('spray.bees'),
            Text(t('spray.bees.text')),
            if (_potatoes) ...[
              _title('spray.blight'),
              if (hours == null)
                Text(t('spray.blight.load'))
              else if (blight.isEmpty)
                Text(t('spray.blight.no'))
              else
                Text(
                  t('spray.blight.yes', {
                    'days': blight.map(formatDate).join(', '),
                  }),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              Text(
                t('spray.blight.note'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            _title('spray.pests'),
            Text(t('spray.pests.text')),
            const LinkButton(
              label: 'Platforma Sygnalizacji Agrofagów',
              url: 'https://www.agrofagi.com.pl',
            ),
            const LinkButton(label: 'eDWIN', url: 'https://www.edwin.gov.pl'),
          ],
        ),
      );
    },
  );
}
