import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:read_stats/data/services/app_settings_service.dart';
import 'package:read_stats/data/utils/isbn.dart';

/// A controller for [IsbnScannerView]: book barcodes are EAN-13, so nothing
/// else is looked for. The view starts it, not the plugin: that starts as its
/// widget is built, while the page is being laid out, and a change reported
/// then leaves the page frozen in a release build: nothing on it redraws.
MobileScannerController newIsbnScannerController() => MobileScannerController(
  autoStart: false,
  formats: const [BarcodeFormat.ean13],
);

/// The camera both scanners use. It reads the barcode in the window it
/// draws, hands on only real ISBNs (and says so when a barcode isn't
/// one), keeps the camera off while the app is in the background or while
/// [paused], and explains a refused camera permission.
class IsbnScannerView extends StatefulWidget {
  const IsbnScannerView({
    super.key,
    required this.controller,
    required this.onIsbn,
    required this.hint,
    this.paused = false,
    this.busy = false,
    this.windowY = 0,
  });

  final MobileScannerController controller;

  /// An ISBN in the window — called for each frame that shows one, so a
  /// caller that wants one read per book has to tell repeats apart. What it
  /// returns, if anything, is shown for a moment under the window (such as
  /// "Already scanned").
  final String? Function(String isbn) onIsbn;

  /// Shown under the window.
  final String hint;

  /// Camera off, as when something is open on top of the scanner.
  final bool paused;

  /// "Looking up…" in place of [hint].
  final bool busy;

  /// Where the window sits, from -1 (top) to 1 (bottom).
  final double windowY;

  @override
  State<IsbnScannerView> createState() => _IsbnScannerViewState();
}

class _IsbnScannerViewState extends State<IsbnScannerView>
    with WidgetsBindingObserver {
  bool _appActive = true;

  /// Settings were opened to allow the camera: try again on return, even
  /// though the camera has no permission yet.
  bool _openedSettings = false;

  /// Starts and stops are run one at a time, so a quick pause and resume
  /// can't leave the camera in the wrong state.
  Future<void> _syncing = Future.value();

  /// A note shown for a moment in place of the hint: a barcode that isn't
  /// an ISBN ([_Notice.error]), or what [IsbnScannerView.onIsbn] said.
  _Notice? _notice;
  Timer? _noticeTimer;
  String? _lastNoticed;
  DateTime _lastNoticedAt = DateTime(0);

  MobileScannerController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void didUpdateWidget(covariant IsbnScannerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paused != widget.paused) _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _noticeTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _appActive = false;
        _sync();
      case AppLifecycleState.resumed:
        _appActive = true;
        // Without permission a start would ask again; only once Settings
        // have had a chance to grant it. (The permission prompt itself
        // makes the app inactive and back, and must not ask twice.)
        if (_controller.value.hasCameraPermission || _openedSettings) {
          _sync(retry: _openedSettings);
          _openedSettings = false;
        }
      case AppLifecycleState.detached:
        break;
    }
  }

  /// Starts or stops the camera to match. A refused camera is only asked
  /// again on [retry] — the reader's Try Again, or a return from Settings —
  /// never just because something closed on top.
  void _sync({bool retry = false}) {
    _syncing = _syncing.then((_) async {
      if (!mounted) return;
      final refused = _controller.value.error?.errorCode ==
          MobileScannerErrorCode.permissionDenied;
      try {
        if (_appActive && !widget.paused && (retry || !refused)) {
          await _controller.start();
        } else {
          await _controller.stop();
        }
      } catch (_) {
        // Still starting from before, or already in that state; the camera
        // reports a real failure through its own state.
      }
    });
  }

  /// The view's size and the window in it, as last laid out.
  Size _view = Size.zero;
  Rect _window = Rect.zero;

  /// Takes the ISBN nearest the window's centre, of those centred in the
  /// window: a neighbouring book's barcode elsewhere in the picture isn't
  /// read. (The plugin's own scan window is left off — on Android it turned
  /// away barcodes squarely inside the window.)
  void _onDetect(BarcodeCapture capture) {
    if (widget.paused || !mounted) return;
    // A little room for the camera's picture and the analysed one not
    // lining up exactly.
    final near = _window.inflate(8);
    String? bestIsbn;
    double bestDistance = double.infinity;
    String? rejected;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null || raw.isEmpty) continue;
      final at = _onScreen(barcode, capture.size);
      if (at != null && !near.contains(at)) continue;
      final isbn = Isbn.fromBarcode(raw);
      if (isbn == null) {
        rejected ??= raw;
        continue;
      }
      final distance = at == null ? 0.0 : (at - _window.center).distance;
      if (distance < bestDistance) {
        bestDistance = distance;
        bestIsbn = isbn;
      }
    }
    if (bestIsbn != null) {
      final note = widget.onIsbn(bestIsbn);
      // With its text, so "Copy 3" shows right after "Copy 2".
      if (note != null) _flash('$bestIsbn $note', _Notice(note));
    } else if (rejected != null) {
      _flash(rejected, const _Notice("That barcode isn't an ISBN", error: true));
    }
  }

  /// Where [barcode]'s centre shows in the view, the camera picture filling
  /// it as the preview does (cover). Null when the camera didn't say.
  Offset? _onScreen(Barcode barcode, Size image) {
    final corners = barcode.corners;
    if (corners.isEmpty || image.isEmpty || _view.isEmpty) return null;
    // The corners are upright; the size may be the sensor's way round.
    final upright = (image.width > image.height) == (_view.width > _view.height)
        ? image
        : image.flipped;
    final centre =
        corners.reduce((a, b) => a + b) / corners.length.toDouble();
    final scale = math.max(
      _view.width / upright.width,
      _view.height / upright.height,
    );
    return Offset(
      (_view.width - upright.width * scale) / 2 + centre.dx * scale,
      (_view.height - upright.height * scale) / 2 + centre.dy * scale,
    );
  }

  /// Shows [notice] once for [code], rather than on every frame its barcode
  /// stays in view.
  void _flash(String code, _Notice notice) {
    final now = DateTime.now();
    if (code == _lastNoticed &&
        now.difference(_lastNoticedAt) < const Duration(seconds: 3)) {
      _lastNoticedAt = now;
      return;
    }
    _lastNoticed = code;
    _lastNoticedAt = now;
    HapticFeedback.lightImpact();
    setState(() => _notice = notice);
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final width = (size.width - 80).clamp(200.0, 320.0);
        final window = Rect.fromCenter(
          center: Offset(size.width / 2, size.height / 2 * (1 + widget.windowY)),
          width: width,
          height: width * 0.45,
        );
        _view = size;
        _window = window;
        return Stack(
          fit: StackFit.expand,
          children: [
            MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) => _CameraError(
                error: error,
                onRetry: () => _sync(retry: true),
                onOpenSettings: () async {
                  _openedSettings = true;
                  if (!await AppSettingsService.open()) {
                    _openedSettings = false;
                  }
                },
              ),
              overlayBuilder: (context, _) => Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: _WindowPainter(
                      window: window,
                      border: _notice?.error == true
                          ? theme.colorScheme.error
                          : theme.colorScheme.primary,
                    ),
                  ),
                  Positioned(
                    top: window.bottom + 20,
                    left: 24,
                    right: 24,
                    child: Center(child: _hint()),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _hint() {
    final notice = _notice;
    final Widget content;
    if (notice != null) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            notice.error ? Icons.error : Icons.check_circle,
            size: 16,
            color: Colors.white,
          ),
          const SizedBox(width: 8),
          Flexible(child: Text(notice.text)),
        ],
      );
    } else if (widget.busy) {
      content = const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          ),
          SizedBox(width: 10),
          Text('Looking up…'),
        ],
      );
    } else {
      content = Text(widget.hint, textAlign: TextAlign.center);
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 150),
      child: DecoratedBox(
        key: ValueKey((notice, widget.busy, widget.hint)),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white, fontSize: 14),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// A note for a moment under the window.
class _Notice {
  const _Notice(this.text, {this.error = false});

  final String text;

  /// The barcode can't be used: the window turns red.
  final bool error;
}

/// Dims everything but the scan window and outlines it.
class _WindowPainter extends CustomPainter {
  _WindowPainter({required this.window, required this.border});

  final Rect window;
  final Color border;

  static const _radius = Radius.circular(16);

  @override
  void paint(Canvas canvas, Size size) {
    final hole = RRect.fromRectAndRadius(window, _radius);
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRRect(hole),
      Paint()..color = Colors.black.withValues(alpha: 0.5),
    );
    canvas.drawRRect(
      hole,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_WindowPainter old) =>
      old.window != window || old.border != border;
}

/// In place of the camera when it can't start.
class _CameraError extends StatelessWidget {
  const _CameraError({
    required this.error,
    required this.onRetry,
    required this.onOpenSettings,
  });

  final MobileScannerException error;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    final unsupported = error.errorCode == MobileScannerErrorCode.unsupported;
    final (IconData icon, String title, String body) = denied
        ? (
            Icons.no_photography,
            'Camera access is off',
            'ReadStats needs the camera to scan barcodes. Allow it in '
                'Settings, then come back.',
          )
        : unsupported
        ? (
            Icons.no_photography,
            'No camera found',
            'This device has no camera the scanner can use.',
          )
        : (
            Icons.error,
            "The camera couldn't start",
            'Another app may be using it. Try again in a moment.',
          );
    return ColoredBox(
      color: Colors.black,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 56, color: Colors.white70),
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
                if (!unsupported) ...[
                  const SizedBox(height: 24),
                  if (denied)
                    FilledButton(
                      onPressed: onOpenSettings,
                      child: const Text('Open Settings'),
                    ),
                  TextButton(
                    onPressed: onRetry,
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    child: const Text('Try Again'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A see-through app bar over the camera, with white icons and a shade
/// behind them so they read over any picture.
PreferredSizeWidget scannerAppBar({
  required String title,
  List<Widget> actions = const [],
}) {
  return AppBar(
    title: Text(title),
    backgroundColor: Colors.transparent,
    foregroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    systemOverlayStyle: SystemUiOverlayStyle.light,
    flexibleSpace: const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black54, Colors.transparent],
        ),
      ),
    ),
    actions: actions,
  );
}

/// Front and back camera. Hidden, like the flashlight, until the camera is
/// running, since it can't be switched before then.
class ScannerSwitchCameraButton extends StatelessWidget {
  const ScannerSwitchCameraButton({super.key, required this.controller});

  final MobileScannerController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, state, _) {
        if (!state.isRunning) return const SizedBox.shrink();
        return IconButton(
          // As on the cover camera.
          icon: const Icon(Icons.flip_camera_ios),
          tooltip: 'Switch camera',
          onPressed: () => controller.switchCamera().catchError((_) {}),
        );
      },
    );
  }
}

/// The flashlight, when the camera in use has one.
class ScannerTorchButton extends StatelessWidget {
  const ScannerTorchButton({super.key, required this.controller});

  final MobileScannerController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, state, _) {
        if (!state.isRunning || state.torchState == TorchState.unavailable) {
          return const SizedBox.shrink();
        }
        final on = state.torchState == TorchState.on;
        return IconButton(
          icon: Icon(on ? Icons.flashlight_on : Icons.flashlight_off),
          tooltip: on ? 'Turn off flashlight' : 'Turn on flashlight',
          isSelected: on,
          onPressed: () => controller.toggleTorch().catchError((_) {}),
        );
      },
    );
  }
}
