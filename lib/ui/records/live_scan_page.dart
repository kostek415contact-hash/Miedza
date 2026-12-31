import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/imports/ocr.dart';
import '../../domain/records/live_reading.dart';
import '../../domain/records/reading.dart';
import '../../l10n/strings.dart';
import '../money/documents_page.dart';

typedef LiveResult = ({Reading reading, String? photo});

/// Reading a paper from the camera preview; no picture leaves the phone.
class LiveScanPage extends StatefulWidget {
  const LiveScanPage({super.key});

  @override
  State<LiveScanPage> createState() => _LiveScanPageState();
}

class _LiveScanPageState extends State<LiveScanPage> {
  final _reading = LiveReading();
  final _recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  CameraController? _camera;
  String? _error;
  var _busy = false, _finishing = false, _torch = false;
  Future<void> _current = Future.value();
  var _last = DateTime(0);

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
        ResolutionPreset.veryHigh,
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
    if (_busy || _finishing) return;
    if (DateTime.now().difference(_last).inMilliseconds < 250) return;
    _busy = true;
    _current = _readFrame(image).whenComplete(() {
      _busy = false;
      _last = DateTime.now();
    });
  }

  Future<void> _readFrame(CameraImage image) async {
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
      final result = await _recognizer.processImage(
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
      if (!mounted || _finishing) return;
      final before = _reading.complete;
      setState(() => _reading.add(parseText(textRows(result))));
      if (!before && _reading.complete) HapticFeedback.mediumImpact();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _finish() async {
    setState(() => _finishing = true);
    String? photo;
    try {
      await _current;
      await _camera?.stopImageStream();
      photo = (await _camera?.takePicture())?.path;
    } catch (_) {
      // the picture is only for comparing, the lines are already there
    }
    if (mounted) {
      Navigator.pop<LiveResult>(context, (
        reading: _reading.reading,
        photo: photo,
      ));
    }
  }

  @override
  void dispose() {
    _camera?.dispose();
    // not closed in the middle of reading a frame
    _current.whenComplete(_recognizer.close);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    final colors = Theme.of(context).colorScheme;
    final lines = _reading.lines;
    final total = _reading.total;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('scan.title')),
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
              flex: 3,
              child: Center(
                child: camera == null
                    ? _error == null
                          ? const CircularProgressIndicator()
                          : Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(_error!),
                            )
                    : CameraPreview(camera),
              ),
            ),
            Container(
              width: double.infinity,
              color: _reading.complete ? colors.primaryContainer : null,
              padding: const EdgeInsets.all(10),
              child: Text(
                _reading.complete
                    ? t('scan.complete', {'total': formatMoney(total!)})
                    : lines.isEmpty
                    ? t('scan.hint')
                    : [
                        t('scan.progress', {
                          'count': lines.length,
                          'sum': formatMoney(_reading.sum),
                        }),
                        if (total != null)
                          t('scan.of', {'total': formatMoney(total)}),
                      ].join(' · '),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            Expanded(
              flex: 2,
              child: ListView(
                // new lines come at the bottom, so the list stays at its end
                reverse: true,
                children: [
                  for (final l in lines.reversed)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        l.sure ? Icons.check_circle : Icons.pending,
                        color: l.sure ? colors.primary : colors.outline,
                      ),
                      title: Text(l.best.name),
                      trailing: Text(formatMoney(l.best.value)),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _finishing || camera == null ? null : _finish,
                  child: Text(t('scan.done')),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
