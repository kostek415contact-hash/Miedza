import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

/// What the system of the device offers: a key that never leaves it and a
/// fingerprint check. Only Android for now; elsewhere nothing is sealed.
class DeviceSecurity {
  const DeviceSecurity();

  static const _channel = MethodChannel('miedza/secure');
  static const _mark = 'k1:';

  bool get available => Platform.isAndroid;

  static bool isSealed(String stored) => stored.startsWith(_mark);

  /// [value] encrypted with the key of the device, or itself without one.
  Future<String> seal(String value) async {
    if (!available || value.isEmpty) return value;
    try {
      return '$_mark${await _channel.invokeMethod<String>('seal', value)}';
    } on PlatformException {
      return value;
    }
  }

  /// Empty when the key is gone: then the login has to be repeated.
  Future<String> open(String stored) async {
    if (!isSealed(stored)) return stored;
    try {
      return await _channel.invokeMethod<String>(
            'open',
            stored.substring(_mark.length),
          ) ??
          '';
    } on PlatformException {
      return '';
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
