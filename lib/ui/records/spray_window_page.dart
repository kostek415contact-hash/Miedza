import 'package:material_ui/material_ui.dart';

import '../../data/core/duties.dart';
import '../../data/core/farm.dart';
import '../../data/maps/forecast.dart';
import '../../domain/fields/field_advice.dart';
import '../../domain/fields/geo.dart';
import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';
import '../common/links.dart';
import '../common/widgets.dart';
import '../common/stage.dart';
import '../common/mock.dart';
import '../fields/outside_page.dart';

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

  Widget _title(String key) => Head(t(key));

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
      // the last good hour of a day, for the card which says it shortly
      String? goodUntil(DateTime day) {
        int? last;
        for (var i = 0; i < (hours?.length ?? 0); i++) {
          final time = hours![i].time;
          if (DateUtils.isSameDay(time, day) &&
              time.hour >= 4 &&
              time.hour <= 22 &&
              sprayHour(hours, i, lowDrift: farm.lowDrift).no.isEmpty) {
            last = time.hour;
          }
        }
        return last == null ? null : '${last + 1}:00';
      }

      return Scaffold(
        bottomNavigationBar: FormFooter(
          label: _drawn.isEmpty ? null : t('spray.load'),
          onPressed: _busy ? null : _load,
        ),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(t('spray.title')),
        ),
        body: PageBody(
          maxWidth: 1100,
          children: split(
            context,
            [
              if (_busy) const LinearProgressIndicator(),
              if (_drawn.isEmpty)
                Text(t('spray.no_outline'))
              else if (_drawn.length > 1)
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
              if (_error case final e?) Text(e),
              if (hours != null) ...[
                for (var i = 0; i < 4; i++)
                  if (DateTime(today.year, today.month, today.day + i)
                      case final day)
                    InfoCard(
                      title: t('spray.day.${day.weekday}'),
                      sub: formatDate(day),
                      trailing: switch (goodUntil(day)) {
                        final until? => t('spray.until', {'hour': until}),
                        null => t('spray.not'),
                      },
                    ),
                Fold(
                  title: t('spray.hours'),
                  children: [
                    Text(t('spray.legend')),
                    for (var i = 0; i < 4; i++)
                      ..._day(
                        hours,
                        DateTime(today.year, today.month, today.day + i),
                      ),
                  ],
                ),
              ],
            ],
            [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('spray.low_drift')),
                value: farm.lowDrift,
                onChanged: (v) => farm.setDuty('low_drift', v),
              ),
              if (_potatoes && hours != null && blight.isNotEmpty)
                InfoCard(
                  warn: true,
                  title: t('spray.blight'),
                  sub: t('spray.blight.yes', {
                    'days': blight.map(formatDate).join(', '),
                  }),
                ),
              LinkRow(
                label: t('outside.title'),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => OutsidePage(farm: farm),
                  ),
                ),
              ),
              Fold(
                title: t('spray.bees'),
                children: [Text(t('spray.bees.text'))],
              ),
              if (_potatoes)
                Fold(
                  title: t('spray.blight'),
                  children: [
                    if (hours == null)
                      Text(t('spray.blight.load'))
                    else if (blight.isEmpty)
                      Text(t('spray.blight.no')),
                    Text(t('spray.blight.note')),
                  ],
                ),
              Fold(
                title: t('spray.pests'),
                children: [
                  Text(t('spray.pests.text')),
                  const LinkButton(
                    label: 'Platforma Sygnalizacji Agrofagów',
                    url: 'https://www.agrofagi.com.pl',
                  ),
                  const LinkButton(
                    label: 'eDWIN',
                    url: 'https://www.edwin.gov.pl',
                  ),
                ],
              ),
              if (_drawn.isNotEmpty)
                Text(
                  t('spray.source'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
      );
    },
  );
}
