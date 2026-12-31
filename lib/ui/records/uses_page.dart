import 'package:material_ui/material_ui.dart';

import '../../data/registers/register_asset.dart';
import '../../domain/records/register.dart';
import '../../l10n/strings.dart';
import '../common/label_button.dart';
import '../common/widgets.dart';
import '../common/stage.dart';

/// Registered uses for a crop. Returns the one tapped.
class UsesPage extends StatefulWidget {
  const UsesPage({super.key, required this.crop, this.product})
    : only = null,
      title = null;

  /// A ready list of uses, such as the seed dressings.
  const UsesPage.list({super.key, required this.only, required this.title})
    : crop = '',
      product = null;

  final String crop;
  final RegisterProduct? product;
  final List<RegisterUse>? only;
  final String? title;

  @override
  State<UsesPage> createState() => _UsesPageState();
}

class _UsesPageState extends State<UsesPage> {
  late final List<RegisterUse> _all = [
    ...widget.only ?? register.usesFor(widget.crop, product: widget.product),
  ]..sort((a, b) => a.product.name.compareTo(b.product.name));
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final words = _query.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    final found = _all.where((u) {
      final text = '${u.product.name} ${u.pest} ${u.product.type} ${u.crops}'
          .toLowerCase();
      return words.every(text.contains);
    }).toList();
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(widget.title ?? t('uses.title', {'crop': widget.crop})),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: InputDecoration(labelText: t('uses.search')),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          if (found.isEmpty) Text(t('uses.empty')),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: found.length,
              itemBuilder: (context, i) {
                final u = found[i];
                return Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        title: Text('${u.product.name} · ${u.product.type}'),
                        subtitle: Text(
                          [
                            if (widget.only != null) u.crops,
                            u.pest,
                            u.dose,
                            u.timing,
                            if (u.product.useUntil != null)
                              t('uses.until', {
                                'date': formatDate(u.product.useUntil!),
                              }),
                          ].where((s) => s.isNotEmpty).join('\n'),
                        ),
                        onTap: () => Navigator.pop(context, u),
                      ),
                      LabelButton(
                        key: ValueKey(u.product.permitNo),
                        product: u.product,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
