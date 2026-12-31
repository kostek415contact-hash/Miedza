import 'package:material_ui/material_ui.dart';

import '../../data/maps/weather.dart';
import '../../domain/records/mix.dart';
import '../../l10n/strings.dart';
import '../common/widgets.dart';

/// Temperature and wind of a treatment, typed or taken from IMGW.
class WeatherFields extends StatefulWidget {
  const WeatherFields({
    super.key,
    required this.temperature,
    required this.wind,
    required this.source,
    required this.cadastralId,
    required this.today,
  });

  final TextEditingController temperature, wind, source;

  /// Of the sprayed parcel; empty when it has none.
  final String cadastralId;

  /// IMGW gives the present weather only.
  final bool today;

  @override
  State<WeatherFields> createState() => _WeatherFieldsState();
}

class _WeatherFieldsState extends State<WeatherFields> {
  bool _busy = false;
  String _note = '';

  Future<void> _fetch() async {
    setState(() {
      _busy = true;
      _note = '';
    });
    String note;
    try {
      final w = await fetchWeather(widget.cadastralId);
      if (!mounted) return;
      if (w == null) {
        note = t('weather.none');
      } else {
        widget.temperature.text = formatNumber(w.temperature!);
        widget.wind.text = formatNumber(w.wind!);
        final at = w.time.toLocal();
        final time =
            '${at.hour.toString().padLeft(2, '0')}:'
            '${at.minute.toString().padLeft(2, '0')}';
        widget.source.text = t('weather.source', {
          'station': w.station,
          'km': w.km.round(),
          'time': time,
        });
        note = t('weather.hint');
      }
    } on WeatherError catch (e) {
      note = t('weather.failed', {'service': e.service, 'error': e.cause});
    } catch (e) {
      note = t('weather.failed', {'service': 'IMGW', 'error': e});
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _note = note;
      });
    }
  }

  Widget _field(TextEditingController controller, String label) => Expanded(
    child: TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
      decoration: InputDecoration(labelText: t(label), errorMaxLines: 2),
      // a value typed over the station's is no longer the station's
      onChanged: (_) => setState(() => widget.source.clear()),
      validator: (v) =>
          v!.trim().isEmpty || double.tryParse(v.replaceAll(',', '.')) != null
          ? null
          : t('weather.number'),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _field(widget.temperature, 'weather.temperature'),
              const SizedBox(width: 8),
              _field(widget.wind, 'weather.wind'),
            ],
          ),
          if (widget.today && widget.cadastralId.isNotEmpty) ...[
            gap,
            OutlinedButton(
              onPressed: _busy ? null : _fetch,
              child: Text(t(_busy ? 'uldk.loading' : 'weather.fetch')),
            ),
          ],
          if (widget.source.text.isNotEmpty)
            Text(widget.source.text, style: small),
          if (_note.isNotEmpty) Text(_note, style: small),
        ],
      ),
    );
  }
}
