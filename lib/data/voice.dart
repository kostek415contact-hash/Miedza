import 'dart:io';

import 'package:record/record.dart';

/// Records spoken notes to a file.
class Voice {
  AudioRecorder? _recorder;

  static bool get supported =>
      Platform.isAndroid || Platform.isLinux || Platform.isWindows;

  /// False when the microphone may not be used.
  Future<bool> start(File to) async {
    final r = _recorder ??= AudioRecorder();
    if (!await r.hasPermission()) return false;
    to.parent.createSync(recursive: true);
    await r.start(
      const RecordConfig(encoder: AudioEncoder.aacLc, numChannels: 1),
      path: to.path,
    );
    return true;
  }

  Future<void> stop() async => _recorder?.stop();

  Future<void> dispose() async {
    await _recorder?.dispose();
    _recorder = null;
  }
}
