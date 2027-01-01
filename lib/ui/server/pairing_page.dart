import 'dart:async';
import 'dart:io';

import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../../data/sync/local_server.dart';
import '../../data/sync/pairing.dart';
import '../../data/sync/server_api.dart';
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

  /// Empty on a server which cannot let a device in by the code alone.
  String? _secret;
  String? _asking;

  /// The text of the end: confirmed, refused or too old.
  String? _end;
  Timer? _poll;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _ownAddress();
    _open();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _open() async {
    _poll?.cancel();
    setState(() {
      _secret = null;
      _asking = null;
      _end = null;
    });
    var secret = '';
    try {
      secret = await widget.sync.openPairing();
    } on Object {
      // the code still carries the address and the account
    }
    if (!mounted) return;
    setState(() => _secret = secret);
    if (secret.isNotEmpty) {
      _poll = Timer.periodic(const Duration(seconds: 2), (_) => _look());
    }
  }

  void _finish(String end) {
    _poll?.cancel();
    if (!mounted) return;
    setState(() {
      _asking = null;
      _end = end;
    });
  }

  Future<void> _look() async {
    if (_busy) return;
    _busy = true;
    try {
      final name = await widget.sync.pairingAsked(_secret!);
      if (mounted && _end == null) setState(() => _asking = name);
    } on ServerException catch (e) {
      if (e.status == 404) _finish('pair.expired');
    } on Object {
      // the next turn tries again
    } finally {
      _busy = false;
    }
  }

  Future<void> _answer(bool yes) async {
    _poll?.cancel();
    try {
      await widget.sync.answerPairing(_secret!, yes: yes);
      _finish(yes ? 'pair.done' : 'pair.refused');
    } on Object {
      _finish('pair.expired');
    }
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
        if (_end case final end?) ...[
          Text(t(end)),
          gap,
          OutlinedButton(onPressed: _open, child: Text(t('pair.again'))),
        ] else if (_asking case final name?) ...[
          Text(t('pair.ask', {'name': name})),
          gap,
          FilledButton(
            onPressed: () => _answer(true),
            child: Text(t('pair.yes')),
          ),
          TextButton(
            onPressed: () => _answer(false),
            child: Text(t('pair.no')),
          ),
        ] else if (_secret case final secret?) ...[
          Text(t(secret.isEmpty ? 'pair.about.old' : 'pair.about')),
          gap,
          Center(
            child: QrView(pairingText(_server, widget.sync.email, secret)),
          ),
          gap,
          SelectableText('$_server\n${widget.sync.email}'),
        ] else
          const Center(child: CircularProgressIndicator()),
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
Future<({String server, String email, String secret})?> scanPairing(
  BuildContext context,
) async {
  final value = await scanCode(
    context,
    formats: [BarcodeFormat.qrCode],
    wanted: (v) => readPairing(v) != null,
  );
  return value == null ? null : readPairing(value);
}
