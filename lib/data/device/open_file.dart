import 'dart:io';

import 'package:open_filex/open_filex.dart';

/// Opens a file in the program of the system. The plugin covers only phones,
/// so a computer is asked directly. Null, or what went wrong.
Future<String?> openFile(String path, {String? type}) async {
  try {
    if (Platform.isLinux) {
      // not waited for: some programs stay until they are closed
      await Process.start('xdg-open', [path], mode: ProcessStartMode.detached);
      return null;
    }
    if (Platform.isWindows) {
      await Process.start('rundll32', [
        'url.dll,FileProtocolHandler',
        path,
      ], mode: ProcessStartMode.detached);
      return null;
    }
    final result = await OpenFilex.open(path, type: type);
    return result.type == ResultType.done ? null : result.message;
  } catch (e) {
    return '$e';
  }
}
