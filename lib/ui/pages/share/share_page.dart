import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/share_prefs.dart';
import 'package:read_stats/ui/pages/share/share_blur.dart';
import 'package:read_stats/ui/pages/share/share_font.dart';
import 'package:read_stats/ui/pages/share/share_look.dart';
import 'package:read_stats/ui/pages/share/share_models.dart';
import 'package:read_stats/ui/pages/share/widgets/share_actions_row.dart';
import 'package:read_stats/ui/pages/share/widgets/share_canvas.dart';
import 'package:read_stats/ui/pages/share/widgets/share_controls.dart';
import 'package:read_stats/ui/pages/share/widgets/share_customize_popup.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// Opens the share page on [request]. Everything the app shares as an image
/// goes through here.
Future<void> openSharePage(BuildContext context, ShareRequest request) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        // Its colour fills a tablet; the image and controls keep to a column.
        settings: FullWidthPage.settings,
        fullscreenDialog: true,
        builder: (_) => SharePage(request: request),
      ),
    );

/// One page for sharing anything: the image as it will be sent, as large as
/// fits, with swipes between its designs, and under it the background, the
/// details to leave out behind the button beside it, and where to send it.
///
/// It opens ready to send: over the cover, blurred, and otherwise set up as
/// the last share was. What is being shared is the [ShareRequest]'s
/// business: this page only knows cards.
class SharePage extends StatefulWidget {
  final ShareRequest request;

  const SharePage({super.key, required this.request});

  @override
  State<SharePage> createState() => _SharePageState();
}

class _SharePageState extends State<SharePage> {
  /// 360 layout units at 3× is the 1080 every platform asks for.
  static const double _pixelRatio = 3;

  ShareRequest get _request => widget.request;

  late int _index = _request.initialCard;
  late final List<GlobalKey> _keys = [
    for (final _ in _request.cards) GlobalKey(),
  ];
  PageController? _pager;

  /// False until the cover's colors and the last setup are known, so the
  /// preview doesn't open in one color and jump to another.
  bool _ready = false;

  ShareFormat _format = ShareFormat.story;
  List<ShareLook> _backdrops = const [];
  List<ShareLook> _stickers = const [];

  /// Opens on the first: the blurred cover, or a color without one. Not
  /// remembered: each share starts from its own cover.
  int _backdrop = 0;
  int _sticker = 0;
  Set<ShareDetail> _hidden = {};

  /// The cover's color, for a hint of it in the page.
  Color? _tint;

  /// The cover blurred, for this page to let go of.
  ShareBlur? _blur;

  /// See [ShareFont].
  String? _font;

  ShareCard get _card => _request.cards[_index];

  /// The format [card] is shown in: the reader's, unless it doesn't come in
  /// that one.
  ShareFormat _formatOf(ShareCard card) =>
      card.formats.contains(_format) ? _format : card.formats.first;

  ShareFormat get _shown => _formatOf(_card);

  List<ShareLook> get _looks => _shown.isSticker ? _stickers : _backdrops;
  int get _lookIndex => _shown.isSticker ? _sticker : _backdrop;

  final GlobalKey _customizeKey = GlobalKey();

  bool get _hasLooks => _request.cards.any((c) => !c.ownFrame);
  bool get _hasDetails => _card.details.isNotEmpty || _card.action != null;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('share');
    _prepare();
  }

  @override
  void dispose() {
    _pager?.dispose();
    _blur?.dispose();
    super.dispose();
  }

  Future<void> _prepare() async {
    final path = _request.coverPath;
    // On the phone already but for the first time, so it seldom shows up
    // late. The page doesn't wait on a download.
    final font = SettingsViewModel.getSelectedFont().then(ShareFont.load);
    unawaited(
      font.then((family) {
        if (mounted && family != null) setState(() => _font = family);
      }),
    );
    final (defaults, found, blur) = await (
      SharePrefs.load(),
      path == null ? Future.value(null) : ShareLook.colorsOf(path),
      path == null ? Future.value(null) : ShareBlur.load(path),
    ).wait;
    if (!mounted) {
      blur?.dispose();
      return;
    }
    _blur = blur;
    await font.timeout(
      const Duration(milliseconds: 350),
      onTimeout: () => null,
    );
    if (!mounted) return;

    int indexOf(List<ShareLook> looks, String? id) =>
        math.max(0, looks.indexWhere((l) => l.id == id));
    setState(() {
      _backdrops = ShareLook.backdrops(found ?? [_request.seed], blur: blur);
      _tint = (found ?? [_request.seed]).first;
      _stickers = ShareLook.stickers(found ?? [_request.seed]);
      _format =
          ShareFormat.values.asNameMap()[defaults.format] ?? ShareFormat.story;
      _sticker = indexOf(_stickers, defaults.stickerStyle);
      _hidden = {
        for (final d in ShareDetail.values)
          if (defaults.hidden.contains(d.name)) d,
      };
      _ready = true;
    });
  }

  void _setFormat(ShareFormat format) {
    setState(() => _format = format);
    SharePrefs.saveFormat(format.name);
  }

  void _setLook(int i) {
    if (_shown.isSticker) {
      setState(() => _sticker = i);
      SharePrefs.saveStickerStyle(_looks[i].id);
    } else {
      setState(() => _backdrop = i);
    }
  }

  void _toggle(ShareDetail detail) {
    setState(() {
      _hidden = _hidden.contains(detail)
          ? ({..._hidden}..remove(detail))
          : {..._hidden, detail};
    });
    SharePrefs.saveHidden({for (final d in _hidden) d.name});
  }

  Future<void> _customize() => showShareCustomizePopup(
    context: context,
    anchorKey: _customizeKey,
    builder: (popupContext, refresh) => ShareDetailChips(
      card: _card,
      hidden: _hidden,
      onToggle: (detail) {
        _toggle(detail);
        refresh();
      },
      // An edit opens a sheet of its own, in place of the popup.
      onAction: (action) async {
        Navigator.pop(popupContext);
        await action.run(context);
        if (mounted) setState(() {});
      },
    ),
  );

  void _goTo(int i) => _pager?.animateToPage(
    i,
    duration: motionDuration(context, const Duration(milliseconds: 280)),
    curve: Curves.easeOutCubic,
  );

  /// The card on screen, at full size. What is drawn doesn't depend on how
  /// far the preview is scaled down.
  Future<Uint8List?> _capture() async {
    final key = _keys[_index];
    // Covers still decoding would leave holes.
    final cache = PaintingBinding.instance.imageCache;
    for (var i = 0; i < 30 && cache.pendingImageCount > 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    WidgetsBinding.instance.scheduleFrame();
    await WidgetsBinding.instance.endOfFrame;
    final boundary =
        key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: _pixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }

  /// The pager for cards [width] wide: the neighbors show at the edges. A
  /// new width — another format, a resized window — needs a new one, opened
  /// where the last was.
  PageController _pagerFor(double width, double room) {
    final fraction = ((width + 12) / room).clamp(0.2, 0.92);
    final pager = _pager;
    if (pager != null && (pager.viewportFraction - fraction).abs() < 0.001) {
      return pager;
    }
    if (pager != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => pager.dispose());
    }
    return _pager = PageController(
      initialPage: _index,
      viewportFraction: fraction,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final page = _pageColor(cs);

    return Scaffold(
      backgroundColor: page,
      appBar: GutteredAppBar(
        child: AppBar(
        backgroundColor: page,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Close',
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: ShareFormatPicker(
          offered: {for (final c in _request.cards) ...c.formats},
          available: _card.formats,
          selected: _shown,
          onSelected: _setFormat,
        ),
        // Balances the close button, so the picker is centered.
        actions: const [SizedBox(width: 56)],
      ),
      ),
      body: PageFrame(
        color: page,
        child: SafeArea(
        top: false,
        child: !_ready
            ? const SizedBox.expand()
            : Column(
                children: [
                  Expanded(child: _buildPreview()),
                  if (_request.cards.length > 1)
                    ShareCardTabs(
                      labels: [for (final c in _request.cards) c.label],
                      selected: _index,
                      onSelected: _goTo,
                    ),
                  if (_hasLooks) _buildLookRow(cs),
                  // Above it the image is made, below it sent.
                  Container(
                    height: 1,
                    margin: const EdgeInsets.only(top: 10, bottom: 14),
                    color: cs.onSurface.withValues(alpha: 0.22),
                  ),
                  ShareActionsRow(
                    capture: _capture,
                    fileName: '${_request.fileName}_${_card.id}',
                    text: _request.text,
                    content: _request.content,
                    card: _card.id,
                    format: _shown.name,
                    source: _request.source,
                  ),
                  const SizedBox(height: 12),
                ],
                ),
        ),
      ),
    );
  }

  /// The page's surface with a little of the cover in it, so the image looks
  /// at home on it.
  Color _pageColor(ColorScheme cs) {
    final tint = _tint;
    if (tint == null) return cs.surfaceContainerLow;
    final dark = cs.brightness == Brightness.dark;
    final hsl = HSLColor.fromColor(tint);
    // Only its hue: a pale cover would gray a dark page.
    final color = hsl
        .withSaturation(math.min(hsl.saturation, 0.6))
        .withLightness(dark ? 0.2 : 0.7);
    return Color.alphaBlend(
      color.toColor().withValues(alpha: dark ? 0.3 : 0.16),
      cs.surfaceContainerLow,
    );
  }

  /// The backgrounds, and beside them the button for what to leave out.
  Widget _buildLookRow(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: ShareLookPicker(
              looks: _looks,
              selected: _lookIndex,
              onSelected: _setLook,
            ),
          ),
          Container(
            width: 1,
            height: 24,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: cs.onSurface.withValues(alpha: 0.3),
          ),
          IconButton(
            key: _customizeKey,
            icon: const Icon(Icons.tune),
            tooltip: 'Customize',
            onPressed: _hasDetails ? _customize : null,
          ),
        ],
      ),
    );
  }

  Widget _buildPreview() {
    final page = _pageColor(Theme.of(context).colorScheme);
    return LayoutBuilder(
      builder: (context, box) {
        final size = _shown.size;
        final height = math.max(80.0, box.maxHeight - 20);
        final width = math.min(
          // Narrow enough that the next design is seen to be there.
          box.maxWidth * (_request.cards.length > 1 ? 0.74 : 0.88),
          _shown.isSticker ? size.width : height * size.aspectRatio,
        );
        return PageView.builder(
          // Keyed by width, so a new pager starts clean.
          key: ValueKey(width),
          controller: _pagerFor(width, box.maxWidth),
          // For the cards' shadows.
          clipBehavior: Clip.none,
          itemCount: _request.cards.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (context, i) => Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width, maxHeight: height),
              // The neighbors are dimmed by the page's color laid over them.
              // Fading the card itself animates its shadows and blur, which
              // Impeller can't do in one pass, and logs an error for.
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                foregroundDecoration: BoxDecoration(
                  color: page.withValues(alpha: i == _index ? 0 : 0.35),
                ),
                child: GestureDetector(
                  // The names under the preview do the same.
                  excludeFromSemantics: true,
                  onTap: i == _index ? null : () => _goTo(i),
                  child: _buildCard(i),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCard(int i) {
    final look = _looks[_lookIndex];
    final format = _formatOf(_request.cards[i]);
    final canvas = RepaintBoundary(
      key: _keys[i],
      child: ShareCanvas(
        card: _request.cards[i],
        format: format,
        look: look,
        hidden: _hidden,
        fontFamily: _font,
      ),
    );

    if (format.isSticker) {
      final sticker = FittedBox(
        // Drawn here and nowhere in the image: what shows through.
        child: look.transparent
            ? ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: CustomPaint(
                  painter: CheckerPainter(base: look.base),
                  child: canvas,
                ),
              )
            : canvas,
      );
      return sticker;
    }

    return Container(
      // Around it on screen only: a dark image on a dark page, or a light one
      // on a light page, has no edge of its own.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.2),
        ),
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      // Rounded on screen only; the image fills its corners.
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: AspectRatio(
          aspectRatio: format.size.aspectRatio,
          child: FittedBox(child: canvas),
        ),
      ),
    );
  }
}
