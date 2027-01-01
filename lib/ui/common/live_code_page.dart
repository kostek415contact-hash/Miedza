import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';

/// Opens the camera and reads codes from its preview, without taking a
/// picture. Returns the first value [wanted] accepts, null when left.
Future<String?> scanCode(
  BuildContext context, {
  List<BarcodeFormat> formats = const [BarcodeFormat.all],
  bool Function(String value)? wanted,
}) => Navigator.of(context).push<String>(
  MaterialPageRoute(
    builder: (_) => LiveCodePage(formats: formats, wanted: wanted),
  ),
);

/// Only phones have the camera preview and ML Kit.
class LiveCodePage extends StatefulWidget {
  const LiveCodePage({
    super.key,
    this.formats = const [BarcodeFormat.all],
    this.wanted,
  });

  final List<BarcodeFormat> formats;
  final bool Function(String value)? wanted;

  @override
  State<LiveCodePage> createState() => _LiveCodeState();
}

class _LiveCodeState extends State<LiveCodePage> {
  late final _scanner = BarcodeScanner(formats: widget.formats);
  CameraController? _camera;
  String? _error;
  var _busy = false, _found = false, _torch = false, _other = false;
  Future<void> _current = Future.value();

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final all = await availableCameras();
      final back = all.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => all.first,
      );
      final camera = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.nv21,
      );
      await camera.initialize();
      if (!mounted) return await camera.dispose();
      _camera = camera;
      await camera.startImageStream(_frame);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        setState(() => _error = t('scan.camera_error', {'error': e}));
      }
    }
  }

  /// Takes a frame only when the one before has been read.
  void _frame(CameraImage image) {
    if (_busy || _found) return;
    _busy = true;
    _current = _read(image).whenComplete(() => _busy = false);
  }

  Future<void> _read(CameraImage image) async {
    final camera = _camera;
    if (camera == null) return;
    try {
      final turned = switch (camera.value.deviceOrientation) {
        DeviceOrientation.portraitUp => 0,
        DeviceOrientation.landscapeLeft => 90,
        DeviceOrientation.portraitDown => 180,
        DeviceOrientation.landscapeRight => 270,
      };
      final rotation = InputImageRotationValue.fromRawValue(
        (camera.description.sensorOrientation - turned + 360) % 360,
      );
      if (rotation == null) return;
      final plane = image.planes.first;
      final codes = await _scanner.processImage(
        InputImage.fromBytes(
          bytes: plane.bytes,
          metadata: InputImageMetadata(
            size: Size(image.width.toDouble(), image.height.toDouble()),
            rotation: rotation,
            format: InputImageFormat.nv21,
            bytesPerRow: plane.bytesPerRow,
          ),
        ),
      );
      if (!mounted || _found) return;
      for (final code in codes) {
        final value = code.rawValue;
        if (value == null || value.isEmpty) continue;
        if (widget.wanted?.call(value) ?? true) {
          _found = true;
          HapticFeedback.mediumImpact();
          Navigator.pop(context, value);
          return;
        }
        if (!_other) setState(() => _other = true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  void dispose() {
    _camera?.dispose();
    // not closed in the middle of reading a frame
    _current.whenComplete(_scanner.close);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('code.title')),
        actions: [
          if (camera != null)
            IconButton(
              tooltip: t('scan.torch'),
              icon: Icon(_torch ? Icons.flash_on : Icons.flash_off),
              onPressed: () async {
                _torch = !_torch;
                await camera.setFlashMode(
                  _torch ? FlashMode.torch : FlashMode.off,
                );
                if (mounted) setState(() {});
              },
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: camera != null
                    ? CameraPreview(camera)
                    : _error == null
                    ? const CircularProgressIndicator()
                    : const SizedBox(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _error ?? t(_other ? 'code.other' : 'code.hint'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
