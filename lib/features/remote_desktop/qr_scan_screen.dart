import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'zdesk_protocol.dart';

/// Quét mã QR ghép cặp. Trả về mã đọc được qua Navigator.pop.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key, required this.title, this.expectKind});

  final String title;
  final String? expectKind;

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final MobileScannerController _controller = MobileScannerController(formats: const <BarcodeFormat>[BarcodeFormat.qrCode]);
  bool _done = false;
  String? _hint;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null) continue;
      final code = PairingCode.tryParse(raw);
      if (code == null) {
        setState(() => _hint = 'Đây không phải mã ghép cặp của PetServe Z.');
        continue;
      }
      if (widget.expectKind != null && code.kind != widget.expectKind) {
        setState(() => _hint = code.isDesk
            ? 'Đây là mã của máy tính. Hãy quét mã trên màn hình Trạm ở nhà.'
            : 'Đây là mã của trạm ở nhà. Hãy quét mã Z Desk hiện trên máy tính.');
        continue;
      }
      _done = true;
      Navigator.of(context).pop(code);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: <Widget>[
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  error.errorCode == MobileScannerErrorCode.permissionDenied
                      ? 'Z cần quyền Camera để quét mã. Mở Cài đặt và cho phép Camera cho PetServe.'
                      : 'Không mở được camera.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          if (_hint != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 32,
              child: Material(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_hint!, style: const TextStyle(color: Colors.white), textAlign: TextAlign.center),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
