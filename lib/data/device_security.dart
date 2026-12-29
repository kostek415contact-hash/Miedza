import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import 'windows_keys.dart';

/// What the system of the device offers to keep a secret, and on Android a
/// fingerprint check.
///
/// - Android: encrypted with a key which never leaves the device,
/// - Linux: put into the keyring (KWallet, GNOME Keyring), the database holds
///   only its name,
/// - Windows: encrypted by the data protection of the user's account.
///
/// Where none of this works the value stays as it is.
class DeviceSecurity {
  const DeviceSecurity({this.keyringTool = 'secret-tool'});

  /// The command of libsecret; another one in tests.
  final String keyringTool;

  static const _channel = MethodChannel('miedza/secure');
  static const _android = 'k1:', _keyring = 'l1:', _windows = 'w1:';

  /// The lock of the app with a fingerprint.
  bool get available => Platform.isAndroid;

  static bool isSealed(String stored) =>
      stored.startsWith(_android) ||
      stored.startsWith(_keyring) ||
      stored.startsWith(_windows);

  /// [value] sealed, or itself when the system cannot keep it. [slot] names it
  /// in the keyring, so that a new value takes the place of the old one.
  Future<String> seal(String value, {String slot = 'secret'}) async {
    if (value.isEmpty) return value;
    try {
      if (Platform.isAndroid) {
        return '$_android'
            '${await _channel.invokeMethod<String>('seal', value)}';
      }
      if (Platform.isLinux) {
        final stored = await _secretTool([
          'store',
          '--label=Miedza',
          ..._attributes(slot),
        ], input: value);
        return stored == null ? value : '$_keyring$slot';
      }
      if (Platform.isWindows) {
        final sealed = windowsProtect(utf8.encode(value));
        return sealed == null ? value : '$_windows${base64Encode(sealed)}';
      }
    } on PlatformException {
      return value;
    }
    return value;
  }

  /// Empty when the value cannot be read, see [canReturn].
  Future<String> open(String stored) async {
    if (!isSealed(stored)) return stored;
    final rest = stored.substring(3);
    try {
      if (stored.startsWith(_keyring)) {
        return await _secretTool(['lookup', ..._attributes(rest)]) ?? '';
      }
      if (stored.startsWith(_windows)) {
        if (!Platform.isWindows) return '';
        final opened = windowsUnprotect(base64Decode(rest));
        return opened == null ? '' : utf8.decode(opened);
      }
      return await _channel.invokeMethod<String>('open', rest) ?? '';
    } on PlatformException {
      return '';
    } on FormatException {
      return '';
    }
  }

  /// A keyring may only be locked or not running yet, so what cannot be read
  /// now is not lost. Elsewhere the key is gone for good.
  static bool canReturn(String stored) => stored.startsWith(_keyring);

  /// Removes what was put into the keyring.
  Future<void> forget(String stored) async {
    if (!stored.startsWith(_keyring)) return;
    await _secretTool(['clear', ..._attributes(stored.substring(3))]);
  }

  static List<String> _attributes(String slot) => ['app', 'miedza', 'id', slot];

  /// The output of the command, null when it is missing, fails or hangs.
  Future<String?> _secretTool(List<String> arguments, {String? input}) async {
    try {
      final process = await Process.start(keyringTool, arguments);
      final output = process.stdout.transform(utf8.decoder).join();
      unawaited(process.stderr.drain<void>());
      if (input != null) process.stdin.write(input);
      await process.stdin.close();
      // the keyring may ask for its password
      final code = await process.exitCode.timeout(
        const Duration(seconds: 60),
        onTimeout: () {
          process.kill();
          return -1;
        },
      );
      return code == 0 ? await output : null;
    } on IOException {
      return null;
    }
  }

  Future<bool> hasBiometrics() async {
    if (!available) return false;
    try {
      return await _channel.invokeMethod<bool>('hasBiometrics') ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> authenticate(String title, String cancel) async {
    try {
      return await _channel.invokeMethod<bool>('authenticate', {
            'title': title,
            'cancel': cancel,
          }) ??
          false;
    } on PlatformException {
      return false;
    }
  }
}

/// A PIN is kept only as a salted, slow hash (PBKDF2).
String hashPin(String pin, [String? salt]) {
  final random = Random.secure();
  salt ??= base64Encode([for (var i = 0; i < 16; i++) random.nextInt(256)]);
  final hmac = Hmac(sha256, utf8.encode(pin));
  var block = hmac.convert([...base64Decode(salt), 0, 0, 0, 1]).bytes;
  final out = [...block];
  for (var i = 1; i < 20000; i++) {
    block = hmac.convert(block).bytes;
    for (var j = 0; j < out.length; j++) {
      out[j] ^= block[j];
    }
  }
  return '$salt:${base64Encode(out)}';
}

bool pinMatches(String pin, String stored) {
  final at = stored.indexOf(':');
  return at > 0 && hashPin(pin, stored.substring(0, at)) == stored;
}

bool validPin(String pin) => RegExp(r'^\d{4,8}$').hasMatch(pin);
