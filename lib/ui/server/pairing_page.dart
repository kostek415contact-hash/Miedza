import 'dart:io';

import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../../data/sync/local_server.dart';
import '../../data/sync/pairing.dart';
import '../../data/sync/sync.dart';
import '../../l10n/strings.dart';
import '../common/widgets.dart';
import '../common/stage.dart';

/// The code another phone photographs to learn the server and the account.
class PairingPage extends StatefulWidget {
  const PairingPage({super.key, required this.sync});

  final Sync sync;

  @override
  State<PairingPage> createState() => _PairingPageState();
}

class _PairingPageState extends State<PairingPage> {
  late String _server = widget.sync.home;

  @override
  void initState() {
    super.initState();
    _ownAddress();
  }

  /// Another device cannot use "127.0.0.1" of this one.
  Future<void> _ownAddress() async {
    if (Uri.tryParse(_server)?.host != '127.0.0.1') return;
    final address = await LocalServer.address();
    if (address != null && mounted) setState(() => _server = address);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const FormFooter(),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(t('pair.show')),
    ),
    body: PageBody(
      children: [
        Text(t('pair.about')),
        gap,
        Center(child: QrView(pairingText(_server, widget.sync.email))),
        gap,
        SelectableText('$_server\n${widget.sync.email}'),
      ],
    ),
  );
}

/// A QR code, black on white whatever the theme.
class QrView extends StatelessWidget {
  const QrView(this.text, {super.key, this.size = 260});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _QrPainter(
      QrImage(
        QrCode.fromData(data: text, errorCorrectLevel: QrErrorCorrectLevel.M),
      ),
    ),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.image);

  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    const quiet = 4;
    final cell = size.width / (image.moduleCount + 2 * quiet);
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final black = Paint()..color = Colors.black;
    for (var y = 0; y < image.moduleCount; y++) {
      for (var x = 0; x < image.moduleCount; x++) {
        if (!image.isDark(y, x)) continue;
        canvas.drawRect(
          Rect.fromLTWH((x + quiet) * cell, (y + quiet) * cell, cell, cell),
          black,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.image != image;
}

/// Reading the code needs the camera and ML Kit, which only the phone has.
bool get canScan => Platform.isAndroid;

/// Photographs a code; null when nothing was taken or it is not ours.
Future<({String server, String email})?> scanPairing() async {
  final photo = await ImagePicker().pickImage(source: ImageSource.camera);
  if (photo == null) return null;
  final scanner = BarcodeScanner(formats: [BarcodeFormat.qrCode]);
  try {
    final found = await scanner.processImage(
      InputImage.fromFilePath(photo.path),
    );
    for (final code in found) {
      final pairing = readPairing(code.rawValue ?? '');
      if (pairing != null) return pairing;
    }
    return null;
  } finally {
    await scanner.close();
    final file = File(photo.path);
    if (file.existsSync()) file.deleteSync();
  }
}
