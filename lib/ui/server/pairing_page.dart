import 'dart:io';

import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../../data/sync/local_server.dart';
import '../../data/sync/pairing.dart';
import '../../data/sync/sync.dart';
import '../../l10n/strings.dart';
import '../common/live_code_page.dart';
import '../common/widgets.dart';
import '../common/stage.dart';

/// The code another phone scans to learn the server and the account.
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

/// Reads the code from the camera; null when left without one.
Future<({String server, String email})?> scanPairing(
  BuildContext context,
) async {
  final value = await scanCode(
    context,
    formats: [BarcodeFormat.qrCode],
    wanted: (v) => readPairing(v) != null,
  );
  return value == null ? null : readPairing(value);
}
