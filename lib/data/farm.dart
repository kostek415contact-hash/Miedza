import 'package:flutter/foundation.dart';

import '../domain/models.dart';
import 'store.dart';

/// Application state: parcels, crops and settings, backed by [Store].
class Farm extends ChangeNotifier {
  Farm(this.store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    final saved = store.all('setting')['app'];
    season = saved?['season'] as int? ?? _clock().year;
    theme = saved?['theme'] as String? ?? 'forest';
    autoUpdate = saved?['autoUpdate'] as bool? ?? true;
  }

  final Store store;
  final DateTime Function() _clock;
  late int season;
  late String theme;
  late bool autoUpdate;

  DateTime get today {
    final now = _clock();
    return DateTime(now.year, now.month, now.day);
  }

  List<Parcel> get parcels => [
    for (final e in store.all('parcel').entries)
      Parcel.fromJson(e.key, e.value),
  ]..sort((a, b) => a.number.compareTo(b.number));

  List<Crop> get crops =>
      [for (final e in store.all('crop').entries) Crop.fromJson(e.key, e.value)]
        ..sort((a, b) {
          final byLabel = a.plotLabel.compareTo(b.plotLabel);
          return byLabel != 0 ? byLabel : a.name.compareTo(b.name);
        });

  void saveParcel(Parcel p) => _put('parcel', p.id, p.toJson());

  void saveCrop(Crop c) => _put('crop', c.id, c.toJson());

  /// A parcel with any crop, also a finished one, is part of the records and
  /// cannot be removed.
  bool canDeleteParcel(String id) =>
      !crops.any((c) => c.parts.any((p) => p.parcelId == id));

  void deleteParcel(String id) {
    if (!canDeleteParcel(id)) return;
    store.delete('parcel', id);
    notifyListeners();
  }

  /// Only unfinished crops can be removed; finished ones are history.
  void deleteCrop(Crop c) {
    if (c.ended) return;
    store.delete('crop', c.id);
    notifyListeners();
  }

  void setSeason(int value) {
    season = value;
    _saveSettings();
  }

  void setTheme(String value) {
    theme = value;
    _saveSettings();
  }

  void setAutoUpdate(bool value) {
    autoUpdate = value;
    _saveSettings();
  }

  void _saveSettings() => _put('setting', 'app', {
    'season': season,
    'theme': theme,
    'autoUpdate': autoUpdate,
  });

  void _put(String kind, String id, Map<String, Object?> data) {
    store.put(kind, id, data);
    notifyListeners();
  }
}
