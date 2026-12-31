import 'dart:io';

import 'package:flutter/services.dart';

const _channel = MethodChannel('miedza/drop');

/// Files dragged onto the window; only the Linux runner passes them on.
bool get canDrop => Platform.isLinux;

/// [take] gets the paths of the dropped files until [stopDrop].
void listenForDrop(void Function(List<String> paths) take) =>
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'files') return;
      take([for (final path in call.arguments as List) '$path']);
    });

void stopDrop() => _channel.setMethodCallHandler(null);
