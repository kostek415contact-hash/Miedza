import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/ai/ai_engine.dart';
import '../../data/core/farm.dart';
import '../../l10n/strings.dart';
import 'ai_fetch.dart';
import 'said.dart';
import '../common/stage.dart';
import '../common/widgets.dart';

/// What may be wrong with the plant on a picture. A trial: a small general
/// model is often wrong, so nothing is saved from here.
class PhotoHintPage extends StatefulWidget {
  const PhotoHintPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<PhotoHintPage> createState() => _PhotoHintState();
}

class _PhotoHintState extends State<PhotoHintPage> with AiFetch {
  final _engine = AiEngine.instance;
  var _has = false;
  var _ready = false;
  Uint8List? _picture;
  String? _crop;
  var _answer = '';
  StreamSubscription<String>? _stream;

  Farm get farm => widget.farm;

  @override
  void initState() {
    super.initState();
    look();
  }

  @override
  void dispose() {
    _stream?.cancel();
    if (_stream != null && busy != null) keepAwake(false);
    super.dispose();
  }

  @override
  void report(String text) => setState(() => _answer = text);

  @override
  Future<void> look() async {
    if (!_engine.supported) return;
    try {
      final has = await _engine.hasModel(AiModel.vision);
      final ready =
          await _engine.serverPath(farm.store.local('ai_server')) != null;
      if (mounted) {
        setState(() {
          _has = has;
          _ready = ready;
        });
      }
    } on Object {
      // nothing has been fetched
    }
  }

  Future<void> _take(ImageSource source) async {
    try {
      Uint8List? bytes;
      if (_engine.phone) {
        final shot = await ImagePicker().pickImage(
          source: source,
          maxWidth: 1024,
          maxHeight: 1024,
          imageQuality: 85,
        );
        bytes = await shot?.readAsBytes();
      } else {
        final path = (await FilePicker.pickFile())?.path;
        if (path != null) bytes = await File(path).readAsBytes();
      }
      if (bytes != null && mounted) {
        setState(() {
          _picture = bytes;
          _answer = '';
        });
        await _ask(bytes);
      }
    } on Object catch (e) {
      if (mounted) report(t('assistant.failed', {'error': e}));
    }
  }

  Future<void> _ask(Uint8List picture) async {
    setState(() => busy = t('assistant.starting'));
    await keepAwake(true);
    try {
      await _engine.start(
        AiModel.vision,
        own: farm.store.local('ai_server'),
        graphics: farm.store.local('ai_gpu') == 'on',
      );
      if (!mounted) return;
      setState(() => busy = t('photo_hint.looking'));
      final done = Completer<void>();
      _stream = _engine
          .look(
            picture,
            _crop == null
                ? 'Co może dolegać roślinie na zdjęciu?'
                : 'To uprawa: $_crop. Co może jej dolegać?',
          )
          .listen(
            (words) => setState(() => _answer += words),
            onDone: done.complete,
            onError: done.completeError,
          );
      await done.future;
    } on Object catch (e) {
      if (mounted) report(t('assistant.failed', {'error': e}));
    }
    await keepAwake(false);
    if (mounted) setState(() => busy = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final names = {for (final c in growing(farm)) c.name};
    final can = _has && _ready && busy == null;
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('photo_hint.title')),
      ),
      body: PageBody(
        children: [
          Card(
            color: theme.colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(t('photo_hint.warning')),
            ),
          ),
          if (!_engine.supported)
            Text(t('assistant.need_model'))
          else ...[
            if (!_ready) Text(t('assistant.no_engine')),
            modelButton(AiModel.vision, _has),
            gap,
            Wrap(
              spacing: 6,
              children: [
                for (final name in names)
                  ChoiceChip(
                    label: Text(name),
                    selected: _crop == name,
                    onSelected: (on) =>
                        setState(() => _crop = on ? name : null),
                  ),
              ],
            ),
            gap,
            if (_engine.phone) ...[
              FilledButton.icon(
                icon: const Icon(Icons.photo_camera),
                label: Text(t('photo_hint.shoot')),
                onPressed: can ? () => _take(ImageSource.camera) : null,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.image_outlined),
                label: Text(t('photo_hint.pick')),
                onPressed: can ? () => _take(ImageSource.gallery) : null,
              ),
            ] else
              FilledButton.icon(
                icon: const Icon(Icons.image_outlined),
                label: Text(t('photo_hint.pick')),
                onPressed: can ? () => _take(ImageSource.gallery) : null,
              ),
          ],
          if (_picture case final picture?) ...[
            gap,
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: Image.memory(
                picture,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ],
          if (busy != null) ...[
            gap,
            LinearProgressIndicator(value: progress),
            Text(busy!),
          ],
          if (_answer.isNotEmpty) ...[
            gap,
            SelectableText(_answer),
            Text(t('assistant.generated'), style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}
