import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/ai_engine.dart';
import '../data/assistant_facts.dart';
import '../data/farm.dart';
import '../l10n/strings.dart';
import 'add_sheet.dart';
import 'stage.dart';
import 'start_page.dart';
import 'widgets.dart';

/// The assistant is switched on and off on every device by itself.
bool aiOn(Farm farm) => farm.store.local('ai') != 'off';

/// Quick questions answered from the records, sentences turned into entries
/// and, on a computer, free questions answered by a model running here.
class AssistantPage extends StatefulWidget {
  const AssistantPage({super.key, required this.farm});

  final Farm farm;

  @override
  State<AssistantPage> createState() => _AssistantState();
}

class _AssistantState extends State<AssistantPage> {
  final _engine = AiEngine.instance;
  final _field = TextEditingController();
  final _talk = <(bool, String)>[];

  /// The places in the talk holding words of the model.
  final _generated = <int>{};
  StreamSubscription<String>? _answer;
  var _has = <AiModel>{};

  /// The server which will be started.
  String? _found;
  bool get _engineThere => _found != null;
  String? _busy;
  double? _progress;

  Farm get farm => widget.farm;

  AiModel get _model =>
      AiModel.values.asNameMap()[farm.store.local('ai_model')] ?? AiModel.small;
  bool get _graphics => farm.store.local('ai_gpu') == 'on';
  String get _own => farm.store.local('ai_server');

  /// A model file the user already has, in place of a fetched one.
  String get _file => farm.store.local('ai_file');

  @override
  void initState() {
    super.initState();
    _look();
  }

  @override
  void dispose() {
    _answer?.cancel();
    _field.dispose();
    super.dispose();
  }

  /// What is already on the disk.
  Future<void> _look() async {
    if (!_engine.supported) return;
    try {
      final has = {
        for (final m in AiModel.values)
          if (await _engine.hasModel(m, file: _file)) m,
      };
      final found = await _engine.serverPath(_own);
      if (mounted) {
        setState(() {
          _has = has;
          _found = found;
        });
      }
    } on Object {
      // no folder of its own here: nothing has been fetched
    }
  }

  void _set(String key, String value) {
    farm.store.setLocal(key, value);
    _engine.stop();
    setState(() {});
    _look();
  }

  void _say(bool mine, String text) => setState(() => _talk.add((mine, text)));

  void _quick(String key, List<String> lines) {
    _say(true, t(key));
    _say(false, lines.isEmpty ? t('assistant.nothing') : lines.join('\n'));
  }

  Future<void> _send() async {
    final text = _field.text.trim();
    if (text.isEmpty || _busy != null) return;
    _field.clear();
    // a sentence about work done is prepared as an entry, to be confirmed
    final choice = spokenEntry(text);
    if (choice != null && !text.endsWith('?') && mayEnter(farm, choice)) {
      return openSpoken(context, farm, choice, text);
    }
    _say(true, text);
    if (!_engine.supported || !_has.contains(_model) || !_engineThere) {
      _say(
        false,
        t(_engine.supported ? 'assistant.need_model' : 'assistant.phone'),
      );
      return;
    }
    setState(() => _busy = t('assistant.starting'));
    try {
      await _engine.start(_model, own: _own, file: _file, graphics: _graphics);
      if (!mounted) return;
      setState(() => _busy = t('assistant.thinking'));
      _say(false, '');
      _generated.add(_talk.length - 1);
      final done = Completer<void>();
      _answer = _engine
          .ask(farmFacts(farm), text)
          .listen(
            (words) => setState(() {
              final (mine, so) = _talk.last;
              _talk.last = (mine, so + words);
            }),
            onDone: done.complete,
            onError: done.completeError,
          );
      await done.future;
    } on Object catch (e) {
      if (mounted) _say(false, t('assistant.failed', {'error': e}));
    }
    if (mounted) setState(() => _busy = null);
  }

  Future<void> _fetch(
    String label,
    Future<void> Function(Received onBytes) run,
  ) async {
    setState(() {
      _busy = label;
      _progress = null;
    });
    var shown = -1;
    try {
      await run((got, total) {
        final percent = total == null ? got >> 20 : got * 100 ~/ total;
        if (percent == shown || !mounted) return;
        shown = percent;
        setState(() => _progress = total == null ? null : got / total);
      });
    } on Object catch (e) {
      if (mounted) _say(false, t('assistant.failed', {'error': e}));
    }
    if (!mounted) return;
    setState(() {
      _busy = null;
      _progress = null;
    });
    await _look();
  }

  Future<void> _pickServer() async {
    final picked = await FilePicker.pickFile();
    final path = picked?.path;
    if (path != null && mounted) _set('ai_server', path);
  }

  Future<void> _pickModel() async {
    final picked = await FilePicker.pickFile();
    final path = picked?.path;
    if (path != null && mounted) _set('ai_file', path);
  }

  List<Widget> _setup() {
    final gb = (_model.megabytes / 1000)
        .toStringAsFixed(1)
        .replaceAll('.', ',');
    return [
      Text(t('assistant.setup.what')),
      Wrap(
        spacing: 6,
        children: [
          for (final m in AiModel.values)
            ChoiceChip(
              label: Text(t('assistant.model.${m.name}')),
              selected: m == _model,
              onSelected: _busy != null
                  ? null
                  : (_) => _set('ai_model', m.name),
            ),
        ],
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(t('assistant.gpu')),
        subtitle: Text(t('assistant.gpu.hint')),
        value: _graphics,
        onChanged: _busy != null
            ? null
            : (v) => _set('ai_gpu', v ? 'on' : 'off'),
      ),
      if (_own.isEmpty && _found != null)
        Text(t('assistant.engine.found', {'path': _found!})),
      if (_own.isEmpty)
        OutlinedButton.icon(
          icon: Icon(_engineThere ? Icons.check : Icons.download),
          label: Text(
            t(_engineThere ? 'assistant.engine.again' : 'assistant.engine.get'),
          ),
          onPressed: _busy != null
              ? null
              : () => _fetch(
                  t('assistant.engine.loading'),
                  (on) =>
                      _engine.downloadEngine(graphics: _graphics, onBytes: on),
                ),
        ),
      TextButton(
        onPressed: _busy != null
            ? null
            : _own.isEmpty
            ? _pickServer
            : () => _set('ai_server', ''),
        child: Text(
          _own.isEmpty
              ? t('assistant.engine.own')
              : t('assistant.engine.forget', {'path': _own}),
        ),
      ),
      TextButton(
        onPressed: _busy != null
            ? null
            : _file.isEmpty
            ? _pickModel
            : () => _set('ai_file', ''),
        child: Text(
          _file.isEmpty
              ? t('assistant.model.own')
              : t('assistant.model.forget', {'path': _file}),
        ),
      ),
      // the user's own file is never deleted by the app
      if (_file.isNotEmpty)
        const SizedBox.shrink()
      else if (_has.contains(_model))
        OutlinedButton.icon(
          icon: const Icon(Icons.delete_outline),
          label: Text(t('assistant.model.delete', {'size': gb})),
          onPressed: _busy != null
              ? null
              : () async {
                  await _engine.delete(_model);
                  await _look();
                },
        )
      else
        FilledButton.icon(
          icon: const Icon(Icons.download),
          label: Text(t('assistant.model.get', {'size': gb})),
          onPressed: _busy != null
              ? null
              : () => _fetch(
                  t('assistant.model.loading'),
                  (on) => _engine.downloadModel(_model, on),
                ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ready = _has.contains(_model) && _engineThere;
    return Scaffold(
      bottomNavigationBar: const FormFooter(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(t('assistant.title')),
      ),
      body: PageBody(
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ActionChip(
                label: Text(t('assistant.coming')),
                onPressed: () => _quick('assistant.coming', comingUp(farm)),
              ),
              ActionChip(
                label: Text(t('assistant.lacking')),
                onPressed: () => _quick('assistant.lacking', missing(farm)),
              ),
            ],
          ),
          for (final (i, (mine, text)) in _talk.indexed)
            Align(
              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
              child: Card(
                color: mine ? theme.colorScheme.secondaryContainer : null,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: mine || text.isEmpty
                      ? SelectableText(text)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SelectableText(text),
                            if (_generated.contains(i))
                              Text(
                                t('assistant.generated'),
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                ),
              ),
            ),
          if (_busy != null) ...[
            gap,
            LinearProgressIndicator(value: _progress),
            Text(_busy!),
          ],
          gap,
          TextField(
            controller: _field,
            minLines: 1,
            maxLines: 3,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            decoration: InputDecoration(
              labelText: t('assistant.ask'),
              suffixIcon: IconButton(
                icon: const Icon(Icons.send),
                tooltip: t('assistant.send'),
                onPressed: _send,
              ),
            ),
          ),
          Text(t('assistant.careful'), style: theme.textTheme.bodySmall),
          gap,
          if (!_engine.supported)
            Text(t('assistant.phone'))
          else
            ExpansionTile(
              key: ValueKey(ready),
              initiallyExpanded: !ready,
              tilePadding: EdgeInsets.zero,
              title: Text(t('assistant.setup')),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: _setup(),
            ),
        ],
      ),
    );
  }
}
