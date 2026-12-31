/// A named set which fills a form: a spray mix or a fertiliser with its dose.
class Preset {
  const Preset({
    required this.id,
    required this.form,
    required this.name,
    required this.data,
  });

  factory Preset.fromJson(String id, Map<String, Object?> j) => Preset(
    id: id,
    form: j['form'] as String? ?? '',
    name: j['name'] as String? ?? '',
    data: (j['data'] as Map? ?? const {}).cast<String, Object?>(),
  );

  /// Which form it belongs to: `treatment` or `fertilisation`.
  final String id, form, name;

  /// The fields of that form, as it saved them.
  final Map<String, Object?> data;

  Map<String, Object?> toJson() => {'form': form, 'name': name, 'data': data};
}
