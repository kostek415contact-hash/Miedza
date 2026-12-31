import 'dart:io';

import 'package:exif/exif.dart';
import 'package:file_picker/file_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../../domain/fields/geo.dart';

/// A picture just taken or chosen, with what is known about where and when.
typedef Shot = ({List<int> bytes, DateTime? date, GeoPoint? place});

bool get hasCamera => Platform.isAndroid;

/// Takes a picture and notes where the phone is. Null when given up.
Future<Shot?> takePhoto() async {
  final picked = await ImagePicker().pickImage(
    source: ImageSource.camera,
    maxWidth: 2000,
    maxHeight: 2000,
    imageQuality: 85,
  );
  if (picked == null) return null;
  return (
    bytes: await picked.readAsBytes(),
    date: DateTime.now(),
    place: await _here(),
  );
}

/// A picture from a file; the place and time come from the file itself.
Future<Shot?> pickPhoto() async {
  final picked = await FilePicker.pickFile(type: FileType.image);
  if (picked == null) return null;
  final bytes = await picked.readAsBytes();
  final tags = await readExifFromBytes(bytes);
  return (bytes: bytes, date: exifDate(tags), place: exifPlace(tags));
}

Future<GeoPoint?> _here() async {
  try {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever ||
        !await Geolocator.isLocationServiceEnabled()) {
      return null;
    }
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
    return (lat: p.latitude, lon: p.longitude);
  } catch (_) {
    return null;
  }
}

DateTime? exifDate(Map<String, IfdTag> tags) {
  final text = tags['EXIF DateTimeOriginal']?.printable;
  final m = text == null
      ? null
      : RegExp(r'^(\d{4}):(\d\d):(\d\d) (\d\d):(\d\d)').firstMatch(text);
  if (m == null || m[1] == '0000') return null;
  final n = [for (var i = 1; i <= 5; i++) int.parse(m[i]!)];
  return DateTime(n[0], n[1], n[2], n[3], n[4]);
}

GeoPoint? exifPlace(Map<String, IfdTag> tags) {
  double? angle(String name, String negative) {
    final values = tags['GPS GPS$name']?.values.toList();
    if (values == null || values.length != 3) return null;
    var out = 0.0, unit = 1.0;
    for (final v in values) {
      if (v is! Ratio || v.denominator == 0) return null;
      out += v.numerator / v.denominator / unit;
      unit *= 60;
    }
    return tags['GPS GPS${name}Ref']?.printable == negative ? -out : out;
  }

  final lat = angle('Latitude', 'S'), lon = angle('Longitude', 'W');
  return lat == null || lon == null || (lat == 0 && lon == 0)
      ? null
      : (lat: lat, lon: lon);
}
