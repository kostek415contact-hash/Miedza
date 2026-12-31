/// Hands the dates of today to the widget of an Android home screen.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../l10n/strings.dart';
import '../core/farm.dart';

const _channel = MethodChannel('miedza/widget');

/// The nearest dates, as the widget keeps them. The words for "today" go with
/// them, so that the widget can count the days by itself.
String widgetData(Farm farm) {
  final today = DateTime(farm.today.year, farm.today.month, farm.today.day);
  final from = DateTime(today.year, today.month, today.day - 14);
  return jsonEncode({
    'title': t('widget.title'),
    'none': t('widget.none'),
    'late': t('widget.late'),
    'today': t('widget.today'),
    'tomorrow': t('widget.tomorrow'),
    'days': t('widget.days'),
    'items': [
      for (final d
          in farm.dueDates.where((d) => !d.date.isBefore(from)).take(30))
        {
          'date': d.date.toIso8601String().substring(0, 10),
          'text': t(d.key, d.args),
        },
    ],
  });
}

/// Keeps the widget up to date for as long as the app runs.
void feedPhoneWidget(Farm farm) {
  if (!Platform.isAndroid) return;
  var sent = '';
  Future<void> send() async {
    try {
      final data = widgetData(farm);
      if (data == sent) return;
      sent = data;
      await _channel.invokeMethod<void>('update', data);
    } on PlatformException {
      // a phone without home screen widgets
    } on MissingPluginException {
      // an older build of the Android part
    }
  }

  farm.addListener(send);
  send();
}
