/// The data protection of Windows: what it encrypts can be read only by the
/// same user on the same computer.
library;

import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

final class _Blob extends Struct {
  @Uint32()
  external int length;

  external Pointer<Uint8> data;
}

typedef _CryptNative = Int32 Function(
  Pointer<_Blob> input,
  Pointer<Void> description,
  Pointer<_Blob> entropy,
  Pointer<Void> reserved,
  Pointer<Void> prompt,
  Uint32 flags,
  Pointer<_Blob> output,
);
typedef _Crypt = int Function(
  Pointer<_Blob>,
  Pointer<Void>,
  Pointer<_Blob>,
  Pointer<Void>,
  Pointer<Void>,
  int,
  Pointer<_Blob>,
);

/// Never ask the user anything.
const _noWindow = 0x1;

/// Null when Windows refuses.
Uint8List? windowsProtect(Uint8List bytes) => _run('CryptProtectData', bytes);

Uint8List? windowsUnprotect(Uint8List bytes) =>
    _run('CryptUnprotectData', bytes);

Uint8List? _run(String name, Uint8List bytes) {
  final crypt = DynamicLibrary.open('crypt32.dll')
      .lookupFunction<_CryptNative, _Crypt>(name);
  final free = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<
        Pointer<Void> Function(Pointer<Void>),
        Pointer<Void> Function(Pointer<Void>)
      >('LocalFree');
  return using((arena) {
    final data = arena<Uint8>(bytes.length);
    data.asTypedList(bytes.length).setAll(0, bytes);
    final input = arena<_Blob>()
      ..ref.length = bytes.length
      ..ref.data = data;
    final output = arena<_Blob>();
    if (crypt(input, nullptr, nullptr, nullptr, nullptr, _noWindow, output) ==
        0) {
      return null;
    }
    final result = Uint8List.fromList(
      output.ref.data.asTypedList(output.ref.length),
    );
    free(output.ref.data.cast());
    return result;
  });
}
