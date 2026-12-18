import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/utils/isbn.dart';
import 'package:read_stats/ui/pages/book_search/widgets/isbn_scanner_view.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// Reads one ISBN — from the camera or a photo — and returns it. Used by
/// the book form's ISBN field and the edition picker.
class BarcodeScannerPage extends StatefulWidget {
  const BarcodeScannerPage({super.key});

  @override
  State<BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<BarcodeScannerPage> {
  final MobileScannerController _controller = newIsbnScannerController();
  final ImagePicker _imagePicker = ImagePicker();
  bool _done = false;
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('barcode_scanner');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? _finish(String isbn) {
    if (_done || !mounted) return null;
    _done = true;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(isbn);
    return null;
  }

  Future<void> _pickFromGallery() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final image = await _imagePicker.pickImage(source: ImageSource.gallery);
      if (image == null || !mounted || _done) return;
      final capture = await _controller.analyzeImage(
        image.path,
        formats: const [BarcodeFormat.ean13],
      );
      if (!mounted || _done) return;
      final isbn = capture?.barcodes
          .map((b) => b.rawValue == null ? null : Isbn.fromBarcode(b.rawValue!))
          .nonNulls
          .firstOrNull;
      if (isbn != null) {
        _finish(isbn);
      } else {
        AppSnackbar.show(
          capture == null || capture.barcodes.isEmpty
              ? 'No barcode found in that photo'
              : "The barcode in that photo isn't an ISBN",
        );
      }
    } catch (_) {
      if (mounted) AppSnackbar.show("Couldn't read that photo");
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: scannerAppBar(
        title: 'Scan ISBN',
        actions: [
          IconButton(
            icon: const Icon(Icons.photo_library),
            tooltip: 'Scan from a photo',
            onPressed: _picking ? null : _pickFromGallery,
          ),
          ScannerSwitchCameraButton(controller: _controller),
          ScannerTorchButton(controller: _controller),
        ],
      ),
      body: PageFrame(
        color: Colors.black,
        child: IsbnScannerView(
        controller: _controller,
        onIsbn: _finish,
        paused: _picking,
        hint: 'Line up the barcode on the back of the book',
      ),
    ),
    );
  }
}
