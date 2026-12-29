import 'package:material_ui/material_ui.dart';

import '../data/open_file.dart';
import '../data/farm.dart';
import '../data/store.dart';
import '../data/voice.dart';
import '../domain/business.dart';
import '../l10n/strings.dart';
import 'widgets.dart';

class NotesPage extends StatelessWidget {
  const NotesPage({super.key, required this.farm});

  final Farm farm;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: farm,
    builder: (context, _) {
      final notes = farm.notes;
      final names = {for (final c in farm.crops) c.id: c.name};
      return Scaffold(
        appBar: AppBar(title: Text(t('note.title'))),
        body: PageBody(
          children: [
            if (farm.can('note'))
              FilledButton.icon(
                onPressed: () => openNote(context, farm),
                icon: const Icon(Icons.mic),
                label: Text(t('note.add')),
              ),
            gap,
            if (notes.isEmpty)
              Text(t('note.empty'), textAlign: TextAlign.center),
            for (final n in notes)
              Card(
                child: ListTile(
                  leading: Icon(n.audio.isEmpty ? Icons.notes : Icons.mic),
                  title: Text(
                    n.text.isEmpty ? t('note.recording') : n.text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [formatDate(n.date), ?names[n.cropId]].join(' · '),
                  ),
                  onTap: () => openNote(context, farm, n),
                ),
              ),
          ],
        ),
      );
    },
  );
}

void openNote(BuildContext context, Farm farm, [Note? note]) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    builder: (_) => NoteForm(farm: farm, note: note),
  ),
);

class NoteForm extends StatefulWidget {
  const NoteForm({super.key, required this.farm, this.note});

  final Farm farm;
  final Note? note;

  @override
  State<NoteForm> createState() => _NoteFormState();
}

class _NoteFormState extends State<NoteForm> {
  late final _id = widget.note?.id ?? Store.newId();
  late final _text = TextEditingController(text: widget.note?.text);
  late var _crop = widget.note?.cropId ?? '';
  late var _audio = widget.note?.audio ?? '';
  final _voice = Voice();
  var _recording = false, _saved = false;

  @override
  void dispose() {
    _voice.dispose();
    // a recording of a note which was never saved is not kept
    if (!_saved && widget.note == null) {
      final file = widget.farm.attachment(_id, _audio);
      if (file != null && file.existsSync()) file.deleteSync();
    }
    _text.dispose();
    super.dispose();
  }

  Future<void> _record() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (_recording) {
        await _voice.stop();
        if (mounted) setState(() => _recording = false);
        return;
      }
      final file = widget.farm.attachment(_id, 'm4a');
      if (file == null) return;
      if (!await _voice.start(file)) {
        messenger.showSnackBar(SnackBar(content: Text(t('note.no_mic'))));
        return;
      }
      if (mounted) {
        setState(() {
          _recording = true;
          _audio = 'm4a';
        });
      }
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t('note.error'))));
    }
  }

  Future<void> _save() async {
    if (_recording) await _voice.stop();
    if (!mounted) return;
    _recording = false;
    if (_text.text.trim().isEmpty && _audio.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('note.nothing'))));
      return;
    }
    _saved = true;
    widget.farm.saveNote(
      Note(
        id: _id,
        date: widget.note?.date ?? DateTime.now(),
        text: _text.text.trim(),
        cropId: _crop,
        audio: _audio,
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final yes = await confirm(
      context,
      t('action.delete'),
      t('note.confirm_delete'),
      t('action.delete'),
    );
    if (!yes || !mounted) return;
    widget.farm.deleteNote(widget.note!);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final crops = widget.farm.crops;
    final file = widget.farm.attachment(_id, _audio);
    return Scaffold(
      appBar: AppBar(title: Text(t('note.title'))),
      body: PageBody(
        children: [
          if (Voice.supported)
            FilledButton.icon(
              style: _recording
                  ? FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.error,
                    )
                  : null,
              onPressed: _record,
              icon: Icon(_recording ? Icons.stop : Icons.mic),
              label: Text(
                t(
                  _recording
                      ? 'note.stop'
                      : _audio.isEmpty
                      ? 'note.record'
                      : 'note.record_again',
                ),
              ),
            ),
          if (!_recording && file != null && file.existsSync()) ...[
            gap,
            OutlinedButton.icon(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final error = await openFile(file.path);
                if (error != null) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(t('file.error', {'error': error}))),
                  );
                }
              },
              icon: const Icon(Icons.play_arrow),
              label: Text(t('note.play')),
            ),
          ],
          gap,
          TextField(
            controller: _text,
            minLines: 3,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: t('note.text'),
              helperText: t('note.keyboard_hint'),
              helperMaxLines: 3,
            ),
          ),
          gap,
          DropdownButtonFormField<String>(
            initialValue: crops.any((c) => c.id == _crop) ? _crop : '',
            isExpanded: true,
            decoration: InputDecoration(labelText: t('paper.crop')),
            items: [
              DropdownMenuItem(value: '', child: Text(t('paper.no_crop'))),
              for (final c in crops)
                DropdownMenuItem(
                  value: c.id,
                  child: Text('${c.name} ${c.season}'),
                ),
            ],
            onChanged: (v) => _crop = v!,
          ),
          gap,
          if (widget.farm.can('note'))
            FilledButton(onPressed: _save, child: Text(t('action.save'))),
          if (widget.note != null) ...[
            gap,
            if (widget.farm.mayRemove('note'))
              TextButton(onPressed: _delete, child: Text(t('action.delete'))),
          ],
        ],
      ),
    );
  }
}
