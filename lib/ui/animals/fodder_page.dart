part of 'feed_page.dart';

/// Silage, grain and hay for a year, from the heads of the herd and what one
/// animal gets a day.
class FodderPage extends StatefulWidget {
  const FodderPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<FodderPage> createState() => _FodderState();
}

class _FodderState extends State<FodderPage> {
  Farm get farm => widget.farm;

  late final _saved = {for (final p in farm.presets(_ration)) p.name: p};
  late final _ids = <String, String>{
    for (final e in _saved.entries) e.key: e.value.id,
  };
  late final _daily = <String, Map<String, Object?>>{
    for (final e in _saved.entries) e.key: {...e.value.data},
  };

  Map<String, int> get _heads {
    final out = <String, int>{};
    for (final a in farm.animals) {
      if (a.goneEvent.isNotEmpty) continue;
      out[a.kind.name] = (out[a.kind.name] ?? 0) + a.count;
    }
    return out;
  }

  void _keep(String kind, Fodder f, String text) {
    final data = _daily.putIfAbsent(kind, () => {});
    data[f.name] = _number(text);
    farm.savePreset(
      Preset(
        id: _ids.putIfAbsent(kind, Store.newId),
        form: _ration,
        name: kind,
        data: data,
      ),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final heads = _heads;
    final need = yearlyTonnes(heads, {
      for (final e in _daily.entries)
        e.key: {
          for (final f in Fodder.values)
            if (e.value[f.name] case final num v) f: v.toDouble(),
        },
    });
    Ares planned(String crop) => farm.crops
        .where((c) => c.season == farm.season && cropKey(c.name) == crop)
        .fold<Ares>(0, (s, c) => s + c.parts.fold(0, (a, p) => a + p.area));
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('feedmix.demand')),
      ),
      body: PageBody(
        children: [
          Text(
            t(heads.isEmpty ? 'feedmix.no_animals' : 'feedmix.demand_about'),
          ),
          for (final kind in HerdKind.values)
            if (heads[kind.name] case final count?) ...[
              gap,
              Text('${t('herd.kind.${kind.name}')}: $count'),
              Row(
                spacing: 8,
                children: [
                  for (final f in Fodder.values)
                    Expanded(
                      child: TextFormField(
                        initialValue: _plain(
                          _daily[kind.name]?[f.name] as num?,
                        ),
                        keyboardType: decimalKeyboard,
                        inputFormatters: decimalInput,
                        decoration: InputDecoration(
                          labelText: t('feedmix.fodder.${f.name}'),
                        ),
                        onChanged: (text) => _keep(kind.name, f, text),
                      ),
                    ),
                ],
              ),
            ],
          gap,
          for (final f in Fodder.values)
            if (need[f]! > 0)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  t('feedmix.year', {
                    'fodder': t('feedmix.fodder.${f.name}'),
                    'tonnes': need[f]!.round(),
                  }),
                ),
                subtitle: Text(() {
                  final crop = fodderCrops[f]!;
                  final y = farm.rotationRule('crop:$crop')['yield'] as num?;
                  if (y == null || y <= 0) {
                    return t('feedmix.no_yield', {'crop': t(crop)});
                  }
                  return t('feedmix.hectares', {
                    'crop': t(crop),
                    'need': (need[f]! / y).toStringAsFixed(1),
                    'planned': formatHectares(planned(crop)),
                    'season': farm.season,
                  });
                }()),
              ),
        ],
      ),
    );
  }
}
