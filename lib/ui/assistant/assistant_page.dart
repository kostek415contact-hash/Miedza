import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/ai/ai_engine.dart';
import '../../data/ai/assistant_facts.dart';
import '../../data/core/farm.dart';
import '../../domain/assistant/assistant.dart';
import '../../domain/assistant/command.dart';
import '../../domain/records/field_work.dart';
import '../../l10n/strings.dart';
import '../home/add_sheet.dart';
import 'ai_fetch.dart';
import 'heard_page.dart';
import 'photo_hint_page.dart';
import 'said.dart';
import '../common/stage.dart';
import '../home/start_page.dart';
import '../common/widgets.dart';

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

class _AssistantState extends State<AssistantPage> with AiFetch {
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

  /// Entries the model has prepared, by their place in the talk.
  final _cards = <int, List<Prepared>>{};
  final _opened = <Prepared>{};

  Farm get farm => widget.farm;

  List<AiModel> get _models => [
    AiModel.small,
    if (!_engine.phone) AiModel.large,
  ];
  AiModel get _model =>
      _models.asNameMap()[farm.store.local('ai_model')] ?? AiModel.small;
  bool get _graphics => farm.store.local('ai_gpu') == 'on';
  String get _own => farm.store.local('ai_server');

  /// A model file the user already has, in place of a fetched one.
  String get _file => farm.store.local('ai_file');

  @override
  void initState() {
    super.initState();
    look();
  }

  @override
  void dispose() {
    _answer?.cancel();
    if (_answer != null && busy != null) keepAwake(false);
    _field.dispose();
    super.dispose();
  }

  @override
  void report(String text) => _say(false, text);

  /// What is already on the disk.
  @override
  Future<void> look() async {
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
    look();
  }

  void _say(bool mine, String text) => setState(() => _talk.add((mine, text)));

  void _quick(String key, List<String> lines) {
    _say(true, t(key));
    _say(false, lines.isEmpty ? t('assistant.nothing') : lines.join('\n'));
  }

  bool get _ready => _has.contains(_model) && _engineThere;

  Future<void> _send() async {
    final text = _field.text.trim();
    if (text.isEmpty || busy != null) return;
    _field.clear();
    final question = asksAbout(
      text,
      t('say.ask.first').split(','),
      t('say.ask.any').split(','),
    );
    final choice = spokenEntry(text);
    // a longer account of work is cut into entries by the model
    final long = text.split(RegExp(r'\s+')).length >= 8;
    final tried = !question && _ready && long;
    if (tried && await _prepare(text)) return;
    if (!mounted) return;
    // a sentence about work done is prepared as an entry, to be confirmed
    if (choice != null && !question && mayEnter(farm, choice)) {
      return openSpoken(context, farm, choice, text);
    }
    if (!tried) _say(true, text);
    if (!_engine.supported || !_ready) {
      _say(false, t('assistant.need_model'));
      return;
    }
    await _withModel(() async {
      _say(false, '');
      _generated.add(_talk.length - 1);
      final done = Completer<void>();
      _answer = _engine
          .ask(
            _engine.phone
                ? trimFacts(farmFacts(farm).split('\n'), limit: 2500)
                : farmFacts(farm),
            text,
          )
          .listen(
            (words) => setState(() {
              final (mine, so) = _talk.last;
              _talk.last = (mine, so + words);
            }),
            onDone: done.complete,
            onError: done.completeError,
          );
      await done.future;
    });
  }

  /// Starts the model and runs [work] with it; errors are said in the talk.
  Future<void> _withModel(Future<void> Function() work) async {
    setState(() => busy = t('assistant.starting'));
    await keepAwake(true);
    try {
      await _engine.start(_model, own: _own, file: _file, graphics: _graphics);
      if (!mounted) return;
      setState(() => busy = t('assistant.thinking'));
      await work();
    } on Object catch (e) {
      if (mounted) _say(false, t('assistant.failed', {'error': e}));
    }
    await keepAwake(false);
    if (mounted) setState(() => busy = null);
  }

  /// True when the model found entries to check in [text].
  Future<bool> _prepare(String text) async {
    _say(true, text);
    var found = <Prepared>[];
    await _withModel(() async {
      final answer = await _engine.entries(
        entriesPrompt({for (final c in growing(farm)) c.name}),
        text,
      );
      found = [
        for (final p in prepare(farm, readEntries(answer, text), text))
          if (mayEnter(farm, p.choice)) p,
      ];
    });
    if (!mounted || found.isEmpty) return false;
    _say(false, t('assistant.prepared'));
    setState(() => _cards[_talk.length - 1] = found);
    return true;
  }

  Future<void> _check(int place, Prepared entry) async {
    setState(() => _opened.add(entry));
    if (growing(farm).isEmpty) return openEntry(context, farm, entry.choice);
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => HeardPage(
          farm: farm,
          choice: entry.choice,
          sentence: entry.sentence,
          cropId: entry.cropId,
          date: entry.date,
          amount: entry.amount,
          product: entry.product,
        ),
      ),
    );
  }

  String _label(Prepared p) => [
    switch (p.choice) {
      final WorkKind k => t('work.kind.${k.name}'),
      _ => t('work.${p.choice}'),
    },
    ?farm.crops.where((c) => c.id == p.cropId).firstOrNull?.name,
    if (p.date != null) formatDate(p.date!),
    if (p.amount?.isNotEmpty ?? false)
      t('assistant.card.dose', {'n': p.amount!}),
    ?p.product,
  ].join(' · ');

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
    final computer = !_engine.phone;
    return [
      Text(t(computer ? 'assistant.setup.what' : 'assistant.setup.phone')),
      Wrap(
        spacing: 6,
        children: [
          for (final m in _models)
            ChoiceChip(
              label: Text(t('assistant.model.${m.name}')),
              selected: m == _model,
              onSelected: busy != null ? null : (_) => _set('ai_model', m.name),
            ),
        ],
      ),
      if (!_engineThere && !computer) Text(t('assistant.no_engine')),
      if (computer) ...[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t('assistant.gpu')),
          subtitle: Text(t('assistant.gpu.hint')),
          value: _graphics,
          onChanged: busy != null
              ? null
              : (v) => _set('ai_gpu', v ? 'on' : 'off'),
        ),
        if (_own.isEmpty && _found != null)
          Text(t('assistant.engine.found', {'path': _found!})),
        if (_own.isEmpty)
          OutlinedButton.icon(
            icon: Icon(_engineThere ? Icons.check : Icons.download),
            label: Text(
              t(
                _engineThere
                    ? 'assistant.engine.again'
                    : 'assistant.engine.get',
              ),
            ),
            onPressed: busy != null
                ? null
                : () => fetch(
                    t('assistant.engine.loading'),
                    (on) => _engine.downloadEngine(
                      graphics: _graphics,
                      onBytes: on,
                    ),
                  ),
          ),
        TextButton(
          onPressed: busy != null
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
          onPressed: busy != null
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
      ],
      // the user's own file is never deleted by the app
      if (_file.isEmpty) modelButton(_model, _has.contains(_model)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
                avatar: const Icon(Icons.local_florist_outlined),
                label: Text(t('photo_hint.title')),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => PhotoHintPage(farm: farm),
                  ),
                ),
              ),
              ActionChip(
                label: Text(t('assistant.lacking')),
                onPressed: () => _quick('assistant.lacking', missing(farm)),
              ),
            ],
          ),
          for (final (i, (mine, text)) in _talk.indexed) ...[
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
            for (final entry in _cards[i] ?? const <Prepared>[])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton.icon(
                  icon: Icon(
                    _opened.contains(entry)
                        ? Icons.check
                        : Icons.fact_check_outlined,
                  ),
                  label: Text(_label(entry)),
                  onPressed: () => _check(i, entry),
                ),
              ),
          ],
          if (busy != null) ...[
            gap,
            LinearProgressIndicator(value: progress),
            Text(busy!),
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
          if (_engine.supported)
            ExpansionTile(
              key: ValueKey(_ready),
              initiallyExpanded: !_ready,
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
