import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/data/services/image_files.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// Full-screen crop editor. The user pans, pinch-zooms and rotates the image
/// inside a fixed-[aspectRatio] frame, and the framed region is captured on
/// confirm. Used for book covers (2:3 portrait) and the profile avatar (1:1
/// with a circular guide).
///
/// Takes a temporary [imageFile] and returns the edited image as a new
/// temporary [File] via [Navigator.pop], or null if the user cancels.
///
/// The result is a JPEG at the source's own resolution, capped at
/// [maxOutputWidth]: never enlarged past what the source holds, which only
/// added blur and megabytes.
///
/// [circleMask] only changes the on-screen guide — the capture stays the full
/// square (a JPEG has no transparency) and the display widget does the
/// clipping.
class ImageEditorPage extends StatefulWidget {
  final File imageFile;

  /// Frame width / height the editor opens at. 2/3 for covers, 1 for avatars.
  /// When [onCoverShapeChanged] is supplied the user can switch it in-editor.
  final double aspectRatio;

  /// The cover shape the frame starts on — see CoverShape.
  final int? coverShape;

  /// Supplying this puts a Standard/Square switch in the editor and reports
  /// the choice as it changes. Null (avatars, anywhere with a fixed frame)
  /// leaves the switch out entirely.
  final ValueChanged<int>? onCoverShapeChanged;

  /// Draw a circular guide instead of rule-of-thirds lines.
  final bool circleMask;

  final String title;

  /// Filename stem for the exported temporary file.
  final String outputPrefix;

  const ImageEditorPage({
    super.key,
    required this.imageFile,
    this.aspectRatio = 2 / 3,
    this.coverShape,
    this.onCoverShapeChanged,
    this.circleMask = false,
    this.title = 'Adjust cover',
    this.outputPrefix = 'edited_cover',
  });

  @override
  State<ImageEditorPage> createState() => _ImageEditorPageState();
}

class _ImageEditorPageState extends State<ImageEditorPage> {
  /// The widest a saved crop gets: sharp full screen on any phone. A portrait
  /// cover is then 1000×1500.
  static const double maxOutputWidth = 1000;

  final GlobalKey _boundaryKey = GlobalKey();

  // Transform applied to the image within the frame, composed in frame space.
  // Pan + zoom only. Rotation is deliberately kept out of the pinch gesture so
  // zooming never tilts the image; it lives in [_quarterTurns] / [_fineRotation]
  // and is only adjustable from the pinned rotate bar.
  Matrix4 _matrix = Matrix4.identity();
  Matrix4 _startMatrix = Matrix4.identity();
  Offset _startFocal = Offset.zero;

  // Rotation, applied about the frame centre. Quarter turns come from the 90°
  // button; the slider adds a fine tilt of +/- [_fineRotationRange].
  int _quarterTurns = 0;
  double _fineRotation = 0;
  static const double _fineRotationRange = 0.7853981633974483; // pi/4 (45°)

  // The reposition hint fades out once the user first touches the image.
  bool _showHint = true;

  // Editable tilt (degrees) field, kept in sync with the ruler both ways.
  final TextEditingController _degController = TextEditingController(text: '0');
  final FocusNode _degFocus = FocusNode();

  // Frame geometry, recomputed each build and read back by the capture step.
  Size _frameSize = Size.zero;

  // The frame's aspect ratio and the shape it came from. Both move when the
  // user switches shape, so the crop that gets captured is the one on screen.
  late double _aspect;
  late int _shape;

  // The image's intrinsic pixel size, and the size it is laid out at inside the
  // frame (scaled to cover, so at least one axis overflows). Panning is clamped
  // against [_displaySize], not the frame — otherwise the overflowing edges of
  // the photo could never be brought into view.
  Size? _imageSize;
  Size _displaySize = Size.zero;

  bool _isSaving = false;

  static const double _deg2rad = 3.1415926535897932 / 180;
  static const double _rad2deg = 180 / 3.1415926535897932;

  @override
  void initState() {
    super.initState();
    _aspect = widget.aspectRatio;
    _shape = widget.coverShape ?? CoverShape.portrait;
    // On losing focus, snap the field text back to the (clamped) value.
    _degFocus.addListener(() {
      if (!_degFocus.hasFocus) setState(() {});
    });
    _loadImageSize();
  }

  /// Read the intrinsic dimensions so the frame can lay the image out at its
  /// true aspect ratio. Until this resolves the frame shows a spinner.
  Future<void> _loadImageSize() async {
    try {
      final bytes = await widget.imageFile.readAsBytes();
      final image = await decodeImageFromList(bytes);
      if (!mounted) return;
      setState(() {
        _imageSize = Size(image.width.toDouble(), image.height.toDouble());
      });
    } catch (_) {
      // Leave [_imageSize] null; the frame keeps showing its placeholder.
    }
  }

  @override
  void dispose() {
    _degController.dispose();
    _degFocus.dispose();
    super.dispose();
  }

  String _fmtDeg(double deg) {
    if (deg == 0) return '0';
    return deg == deg.roundToDouble()
        ? deg.toStringAsFixed(0)
        : deg.toStringAsFixed(1);
  }

  void _onDegInput(String s) {
    final v = double.tryParse(s);
    if (v == null) return;
    final maxDeg = _fineRotationRange * _rad2deg;
    setState(() => _fineRotation = v.clamp(-maxDeg, maxDeg) * _deg2rad);
  }

  double get _totalRotation =>
      _quarterTurns * 1.5707963267948966 + _fineRotation; // pi/2 per turn

  /// The full transform for the image: rotation about the frame centre, then
  /// the pan/zoom matrix in screen space.
  Matrix4 get _renderTransform {
    final c = Offset(_frameSize.width / 2, _frameSize.height / 2);
    final rot = Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..rotateZ(_totalRotation)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
    return _clampToCover(_matrix).multiplied(rot);
  }

  void _onScaleStart(ScaleStartDetails d) {
    // From what is on screen, which a rotation since may have zoomed.
    _startMatrix = _clampToCover(_matrix);
    _startFocal = d.localFocalPoint;
    if (_showHint) setState(() => _showHint = false);
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final focal = d.localFocalPoint;
    // Incremental pan/zoom in screen space around the focal point. No rotation:
    // pinching only scales and moves the image.
    final delta = Matrix4.identity()
      ..translateByDouble(focal.dx, focal.dy, 0, 1)
      ..scaleByDouble(d.scale, d.scale, 1, 1)
      ..translateByDouble(-_startFocal.dx, -_startFocal.dy, 0, 1);
    setState(() => _matrix = _clampToCover(delta.multiplied(_startMatrix)));
  }

  static const _zoomStep = 1.1;

  /// What a screen reader can move the picture by, in shares of the frame.
  static const _moves = [
    ('Move left', Offset(-0.05, 0)),
    ('Move right', Offset(0.05, 0)),
    ('Move up', Offset(0, -0.05)),
    ('Move down', Offset(0, 0.05)),
  ];

  static String _percent(double zoom) =>
      '${(math.max(zoom, 1) * 100).round()}%';

  /// A pinch or a drag in one step, about the middle of the frame.
  void _adjust({double zoom = 1, Offset move = Offset.zero}) {
    final cx = _frameSize.width / 2, cy = _frameSize.height / 2;
    final delta = Matrix4.identity()
      ..translateByDouble(
        cx + move.dx * _frameSize.width,
        cy + move.dy * _frameSize.height,
        0,
        1,
      )
      ..scaleByDouble(zoom, zoom, 1, 1)
      ..translateByDouble(-cx, -cy, 0, 1);
    setState(() {
      _showHint = false;
      _matrix = _clampToCover(delta.multiplied(_clampToCover(_matrix)));
    });
  }

  /// Keep the image filling the frame, at any rotation: never zoomed out or
  /// panned far enough to show a gap. [m] carries only uniform scale and
  /// translation (rotation is applied separately), so it decomposes directly.
  ///
  /// Applied to what is drawn, not only to gestures, so turning the image —
  /// 90°, or a tilt — zooms it just enough to keep the corners covered, as
  /// photo editors do; turning back undoes it. Without this, a turned image
  /// left bands of the background in the saved cover.
  ///
  /// The frame is measured in the image's own (turned) axes: its half
  /// extents along them are [ex] and [ey], and the image's centre may sit
  /// anywhere that keeps them inside the image's half size.
  Matrix4 _clampToCover(Matrix4 m) {
    var s = m.storage[0];
    if (_displaySize.isEmpty || _frameSize.isEmpty) {
      s = math.max(s, 1.0);
      return Matrix4.identity()
        ..scaleByDouble(s, s, 1, 1)
        ..setTranslationRaw(m.storage[12], m.storage[13], 0);
    }
    final cx = _frameSize.width / 2, cy = _frameSize.height / 2;
    // Where the image's centre sits, from the frame's.
    var dx = s * cx + m.storage[12] - cx;
    var dy = s * cy + m.storage[13] - cy;

    final cos = math.cos(_totalRotation), sin = math.sin(_totalRotation);
    final ex = cx * cos.abs() + cy * sin.abs();
    final ey = cx * sin.abs() + cy * cos.abs();
    final halfW = _displaySize.width / 2, halfH = _displaySize.height / 2;
    s = math.max(s, math.max(ex / halfW, ey / halfH));

    // Into the image's axes, held inside, and back.
    final limitX = math.max(0.0, s * halfW - ex);
    final limitY = math.max(0.0, s * halfH - ey);
    final lx = _clampAxis(dx * cos + dy * sin, -limitX, limitX);
    final ly = _clampAxis(-dx * sin + dy * cos, -limitY, limitY);
    dx = lx * cos - ly * sin;
    dy = lx * sin + ly * cos;

    return Matrix4.identity()
      ..scaleByDouble(s, s, 1, 1)
      ..setTranslationRaw(cx + dx - s * cx, cy + dy - s * cy, 0);
  }

  /// Clamp deliberately avoiding [num.clamp]: on the axis that sets the cover
  /// scale the bounds collapse to 0.0 and -0.0, and clamp compares with
  /// [Comparable.compareTo], which orders -0.0 below 0.0 and throws on what is
  /// really an empty-but-valid range. Degenerate ranges just pin to [upper].
  double _clampAxis(double v, double lower, double upper) =>
      math.min(math.max(v, lower), upper);

  void _rotate90() => setState(() => _quarterTurns += 1);

  Future<void> _confirm() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final boundary = _boundaryKey.currentContext!.findRenderObject()
          as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: _outputPixelRatio());
      final Uint8List bytes;
      try {
        bytes = await ImageFiles.encodeJpeg(image);
      } finally {
        image.dispose();
      }
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/${widget.outputPrefix}_'
        '${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await file.writeAsBytes(bytes);
      if (mounted) Navigator.of(context).pop(file);
    } catch (_) {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// Output pixels per frame point: as many as the source has under the
  /// frame, so nothing is enlarged, and no more than [maxOutputWidth] across.
  double _outputPixelRatio() {
    final fallback = MediaQuery.of(context).devicePixelRatio;
    final img = _imageSize;
    if (img == null || img.isEmpty || _displaySize.isEmpty ||
        _frameSize.isEmpty) {
      return fallback;
    }
    // Screen points per source pixel: the cover fit, times the zoom.
    final pointsPerPixel =
        _displaySize.width / img.width * _clampToCover(_matrix).storage[0];
    return math.min(1 / pointsPerPixel, maxOutputWidth / _frameSize.width);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: GutteredAppBar(
        child: AppBar(
        backgroundColor: cs.surface,
        foregroundColor: cs.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
        ),
        title: Text(widget.title),
      ),
      ),
      body: PageFrame(
        color: cs.surface,
        child: Column(
        children: [
          // Reposition hint — sits above the image and fades out once the user
          // starts adjusting.
          AnimatedOpacity(
            opacity: _showHint ? 1 : 0,
            duration: const Duration(milliseconds: 250),
            child: Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text(
                'Drag to reposition · pinch to zoom',
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Largest frame of the requested aspect ratio that fits the
                  // available area.
                  double frameW = constraints.maxWidth;
                  double frameH = frameW / _aspect;
                  if (frameH > constraints.maxHeight) {
                    frameH = constraints.maxHeight;
                    frameW = frameH * _aspect;
                  }
                  _frameSize = Size(frameW, frameH);

                  // Lay the image out at cover scale but let it overflow the
                  // frame instead of being cropped to it, so panning can reach
                  // the edges the initial centre crop hides.
                  final img = _imageSize;
                  if (img != null && !img.isEmpty) {
                    final coverScale =
                        (frameW / img.width) > (frameH / img.height)
                            ? frameW / img.width
                            : frameH / img.height;
                    _displaySize =
                        Size(img.width * coverScale, img.height * coverScale);
                  }

                  final zoom = _clampToCover(_matrix).storage[0];
                  return Center(
                    child: SizedBox(
                      width: frameW,
                      height: frameH,
                      child: Semantics(
                        // Pinching and dragging, for screen readers: up and down
                        // zooms, and the moves are actions.
                        container: true,
                        image: true,
                        label: widget.circleMask ? 'Your picture' : 'Your cover',
                        value: 'Zoom ${_percent(zoom)}',
                        increasedValue: 'Zoom ${_percent(zoom * _zoomStep)}',
                        decreasedValue: zoom <= 1
                            ? null
                            : 'Zoom ${_percent(zoom / _zoomStep)}',
                        onIncrease: () => _adjust(zoom: _zoomStep),
                        onDecrease: zoom <= 1
                            ? null
                            : () => _adjust(zoom: 1 / _zoomStep),
                        customSemanticsActions: {
                          for (final (name, move) in _moves)
                            CustomSemanticsAction(label: name): () => _adjust(
                              move: move,
                            ),
                        },
                        child: GestureDetector(
                          onScaleStart: _onScaleStart,
                          onScaleUpdate: _onScaleUpdate,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // Captured region — clipped to the frame.
                              RepaintBoundary(
                                key: _boundaryKey,
                                child: ClipRect(
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Container(color: cs.surfaceContainerHighest),
                                      if (!_displaySize.isEmpty)
                                        Transform(
                                          transform: _renderTransform,
                                          // OverflowBox centres the oversized
                                          // image and lifts the frame's tight
                                          // constraints; the enclosing ClipRect
                                          // is what trims it to the crop.
                                          child: OverflowBox(
                                            maxWidth: double.infinity,
                                            maxHeight: double.infinity,
                                            child: SizedBox(
                                              width: _displaySize.width,
                                              height: _displaySize.height,
                                              child: Image.file(
                                                widget.imageFile,
                                                excludeFromSemantics: true,
                                                fit: BoxFit.fill,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              // Framing guides, drawn on top and excluded from
                              // the capture.
                              IgnorePointer(
                                child: CustomPaint(
                                  painter: widget.circleMask
                                      ? _CircleMaskPainter()
                                      : _GridPainter(),
                                  size: Size(frameW, frameH),
                                ),
                              ),
                              if (_imageSize == null)
                                const Center(
                                  child: SizedBox(
                                    width: 24,
                                    height: 24,
                                    child:
                                        CircularProgressIndicator(strokeWidth: 2),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          if (widget.onCoverShapeChanged != null) _buildShapeBar(cs),
          _buildRotateBar(cs),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: FilledButton(
                // Blocked until the image resolves, otherwise Done would
                // capture an empty frame.
                onPressed: (_isSaving || _imageSize == null) ? null : _confirm,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                child: _isSaving
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: cs.onPrimary,
                        ),
                      )
                    : const Text('Done'),
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }

  /// Rotation controls pinned to the bottom: a 90° quarter-turn button and a
  /// draggable fine-tilt ruler with a live degree readout. Dragging the ruler
  /// maps distance to a small angle change, so sub-degree adjustments are easy.
  /// Rotation stays separate from the pinch gesture.
  /// Reshapes the crop frame. The pan/zoom was clamped against the old frame,
  /// so it resets to the centred cover fit — carrying it over could leave a gap
  /// along whichever edge just grew. Rotation belongs to the image, so it stays.
  void _setShape(int shape) {
    if (shape == _shape || _isSaving) return;
    setState(() {
      _shape = shape;
      _aspect = CoverShape.aspectRatio(shape);
      _matrix = Matrix4.identity();
    });
    widget.onCoverShapeChanged!(shape);
  }

  Widget _buildShapeBar(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Container(
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            for (final option in [
              (
                shape: CoverShape.portrait,
                label: 'Standard',
                icon: Icons.crop_portrait,
              ),
              (
                shape: CoverShape.square,
                label: 'Square',
                icon: Icons.crop_square,
              ),
            ])
              Expanded(
                child: Semantics(
                  container: true,
                  button: true,
                  selected: _shape == option.shape,
                  child: GestureDetector(
                    onTap: () => _setShape(option.shape),
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: kMinInteractiveDimension,
                      ),
                      decoration: BoxDecoration(
                        color: _shape == option.shape
                            ? cs.accentFill
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            option.icon,
                            size: 18,
                            color: _shape == option.shape
                                ? cs.onPrimary
                                : cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            option.label,
                            style: TextStyle(
                              fontSize: 13,
                              color: _shape == option.shape
                                  ? cs.onPrimary
                                  : cs.onSurfaceVariant,
                              fontWeight: _shape == option.shape
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRotateBar(ColorScheme cs) {
    final degrees = _fineRotation * _rad2deg;
    // Mirror ruler/reset/90° changes into the field, but never while the user is
    // typing (that would fight the cursor).
    if (!_degFocus.hasFocus) {
      final t = _fmtDeg(degrees);
      if (_degController.text != t) {
        _degController.value = TextEditingValue(
          text: t,
          selection: TextSelection.collapsed(offset: t.length),
        );
      }
    }
    final tiltColor = _fineRotation == 0 ? cs.onSurfaceVariant : cs.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 52,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Perfectly centred degree field with a trailing clear (×).
                _buildDegField(cs, tiltColor),
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    icon: const Icon(Icons.rotate_90_degrees_cw_outlined),
                    color: cs.onSurface,
                    tooltip: 'Rotate 90°',
                    onPressed: _isSaving ? null : _rotate90,
                  ),
                ),
              ],
            ),
          ),
          _RotationRuler(
            valueDeg: degrees,
            rangeDeg: _fineRotationRange * _rad2deg,
            onChangedDeg: _isSaving
                ? null
                : (d) => setState(() => _fineRotation = d * _deg2rad),
          ),
        ],
      ),
    );
  }

  /// The editable tilt field, styled like the app's other inputs (filled,
  /// rounded). A fixed height keeps it compact and vertically centred; a spacer
  /// matching the trailing × keeps the number horizontally centred. The ×
  /// resets the tilt to 0.
  Widget _buildDegField(ColorScheme cs, Color tiltColor) {
    final canClear = !_isSaving && _fineRotation != 0;
    return Container(
      width: 96,
      height: 34,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          // Balances the trailing × so the number sits centred in the box.
          const SizedBox(width: 24),
          Expanded(
            child: Semantics(
              label: 'Tilt in degrees',
              child: TextField(
                controller: _degController,
                focusNode: _degFocus,
                enabled: !_isSaving,
                textAlign: TextAlign.center,
                textAlignVertical: TextAlignVertical.center,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]')),
                ],
                style: TextStyle(
                  color: tiltColor,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
                onChanged: _onDegInput,
                onSubmitted: (_) => _degFocus.unfocus(),
              ),
            ),
          ),
          SizedBox(
            width: 24,
            child: IconButton(
              icon: const Icon(Icons.close, size: 15),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 24, height: 24),
              color: cs.onSurfaceVariant,
              tooltip: 'Reset tilt',
              onPressed: canClear
                  ? () {
                      _degFocus.unfocus();
                      setState(() => _fineRotation = 0);
                    }
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// A horizontal, draggable rotation dial: tick marks scroll under a fixed centre
/// needle. Drag distance maps to degrees via [_pxPerDeg], giving fine (sub-
/// degree) control, clamped to +/- [rangeDeg]. Reports values in degrees.
class _RotationRuler extends StatefulWidget {
  final double valueDeg;
  final double rangeDeg;
  final ValueChanged<double>? onChangedDeg;

  const _RotationRuler({
    required this.valueDeg,
    required this.rangeDeg,
    required this.onChangedDeg,
  });

  @override
  State<_RotationRuler> createState() => _RotationRulerState();
}

class _RotationRulerState extends State<_RotationRuler> {
  // Visual tick spacing (wide, spread-out dashes).
  static const double _pxPerDeg = 12;
  // Drag sensitivity — smaller than [_pxPerDeg] so the finger moves the value
  // faster than the ticks would 1:1, without narrowing the dash gaps.
  static const double _dragPxPerDeg = 6;
  int _lastTick = 0;

  static String _spoken(double deg) {
    final text = deg.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
    return text == '-0' ? '0 degrees' : '$text ${text == '1' ? 'degree' : 'degrees'}';
  }

  void _onStart(DragStartDetails d) => _lastTick = widget.valueDeg.round();

  void _onUpdate(DragUpdateDetails d) {
    final cb = widget.onChangedDeg;
    if (cb == null) return;
    // Drag left rotates clockwise (positive).
    double next = widget.valueDeg - d.delta.dx / _dragPxPerDeg;
    next = next.clamp(-widget.rangeDeg, widget.rangeDeg);
    final tick = next.round();
    if (tick != _lastTick) {
      _lastTick = tick;
      HapticFeedback.selectionClick();
    }
    cb(next);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final enabled = widget.onChangedDeg != null;
    final now = widget.valueDeg, range = widget.rangeDeg;
    final up = enabled && now < range ? math.min(now + 1, range) : null;
    final down = enabled && now > -range ? math.max(now - 1, -range) : null;
    return Semantics(
      // The drag, for screen readers: a degree at a time.
      container: true,
      slider: true,
      enabled: enabled,
      label: 'Tilt',
      value: _spoken(widget.valueDeg),
      increasedValue: up == null ? null : _spoken(up),
      decreasedValue: down == null ? null : _spoken(down),
      onIncrease: up == null ? null : () => widget.onChangedDeg!(up),
      onDecrease: down == null ? null : () => widget.onChangedDeg!(down),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: enabled ? _onStart : null,
        onHorizontalDragUpdate: enabled ? _onUpdate : null,
        child: SizedBox(
          height: 64,
          child: CustomPaint(
            painter: _RulerPainter(
              valueDeg: widget.valueDeg,
              rangeDeg: widget.rangeDeg,
              pxPerDeg: _pxPerDeg,
              tickColor: cs.onSurfaceVariant,
              needleColor: cs.primary,
            ),
          ),
        ),
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  final double valueDeg;
  final double rangeDeg;
  final double pxPerDeg;
  final Color tickColor;
  final Color needleColor;

  _RulerPainter({
    required this.valueDeg,
    required this.rangeDeg,
    required this.pxPerDeg,
    required this.tickColor,
    required this.needleColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final midY = size.height / 2;
    final tick = Paint()..strokeWidth = 1.5;

    final firstDeg = (valueDeg - cx / pxPerDeg).floor();
    final lastDeg = (valueDeg + cx / pxPerDeg).ceil();
    for (int d = firstDeg; d <= lastDeg; d++) {
      if (d < -rangeDeg || d > rangeDeg) continue;
      final x = cx + (d - valueDeg) * pxPerDeg;
      if (x < 0 || x > size.width) continue;
      final isMajor = d % 5 == 0;
      final isLabeled = d % 10 == 0;
      final h = isMajor ? 20.0 : 11.0;
      tick.color = tickColor.withValues(alpha: isMajor ? 0.85 : 0.4);
      canvas.drawLine(Offset(x, midY - h / 2), Offset(x, midY + h / 2), tick);
      if (isLabeled) {
        final tp = TextPainter(
          text: TextSpan(
            text: '$d',
            style: TextStyle(
              color: tickColor.withValues(alpha: 0.7),
              fontSize: 11,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x - tp.width / 2, midY + h / 2 + 3));
      }
    }

    // Fixed centre needle marking the current angle.
    final needle = Paint()
      ..color = needleColor
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx, midY - 14), Offset(cx, midY + 14), needle);
  }

  @override
  bool shouldRepaint(covariant _RulerPainter old) =>
      old.valueDeg != valueDeg ||
      old.tickColor != tickColor ||
      old.needleColor != needleColor;
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final border = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75;

    canvas.drawRect(Offset.zero & size, border);
    for (int i = 1; i < 3; i++) {
      final dx = size.width * i / 3;
      final dy = size.height * i / 3;
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), line);
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), line);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) => false;
}

/// Avatar guide: dims everything outside the inscribed circle so the user sees
/// exactly what a [CircleAvatar] will show. Purely an overlay — the capture
/// underneath stays the full square.
class _CircleMaskPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = size.shortestSide / 2;

    final scrim = Path.combine(
      PathOperation.difference,
      Path()..addRect(rect),
      Path()..addOval(Rect.fromCircle(center: center, radius: radius)),
    );
    canvas.drawPath(scrim, Paint()..color = Colors.black.withValues(alpha: 0.5));
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _CircleMaskPainter oldDelegate) => false;
}
