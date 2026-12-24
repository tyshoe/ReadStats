import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/gallery_save_service.dart';
import 'package:read_stats/data/services/share_targets_service.dart';
import 'package:read_stats/ui/pages/share/widgets/share_action.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';
import 'package:share_plus/share_plus.dart';

/// Everything the share page can do with its image: Save, Copy, a button per
/// app on the phone that takes an image, then More, the system share sheet,
/// for everywhere else. Scrolls when they don't all fit.
class ShareActionsRow extends StatefulWidget {
  /// Draws the image as the page shows it now. Null if it couldn't be drawn.
  final Future<Uint8List?> Function() capture;

  /// File name for the image, without a timestamp or extension.
  final String fileName;

  /// Sent beside the image, where the app takes text.
  final String text;

  /// What is being shared, for [AnalyticsService.shared].
  final String content;

  /// The design and shape of the image, for the same.
  final String card;
  final String format;

  /// Where the share page was opened from, for the same.
  final String? source;

  const ShareActionsRow({
    super.key,
    required this.capture,
    required this.fileName,
    required this.text,
    required this.content,
    required this.card,
    required this.format,
    this.source,
  });

  @override
  State<ShareActionsRow> createState() => _ShareActionsRowState();
}

class _ShareActionsRowState extends State<ShareActionsRow> {
  static const _save = 'save';
  static const _copy = 'copy';
  static const _system = 'system';

  /// Long enough to read the tick.
  static const _doneFor = Duration(milliseconds: 1400);

  /// Room for one button and its label.
  static const double _minItemWidth = 66;

  /// As far apart as they get: a few stay together in the middle.
  static const double _maxItemWidth = 84;

  static const double _sidePadding = 10;

  List<ShareTarget> _targets = const [];

  /// The button working now, and the one showing its tick.
  String? _busy;
  String? _done;
  String? _error;
  Timer? _doneTimer;

  @override
  void initState() {
    super.initState();
    ShareTargetsService.available().then((targets) {
      if (mounted) setState(() => _targets = targets);
    });
  }

  @override
  void dispose() {
    _doneTimer?.cancel();
    super.dispose();
  }

  /// Runs one button: spinner, draw the image, [action], then the error if it
  /// failed. Returns whether it worked and the page is still open.
  Future<bool> _run(
    String id,
    String failed,
    Future<bool> Function(Uint8List bytes) action,
  ) async {
    _doneTimer?.cancel();
    setState(() {
      _busy = id;
      _done = null;
      _error = null;
    });
    var ok = false;
    try {
      final bytes = await widget.capture();
      ok = bytes != null && await action(bytes);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return false;
    setState(() {
      _busy = null;
      if (!ok) _error = failed;
    });
    return ok;
  }

  void _showDone(String id) {
    setState(() => _done = id);
    _doneTimer = Timer(_doneFor, () {
      if (mounted) setState(() => _done = null);
    });
  }

  void _log(String destination) => AnalyticsService.instance.shared(
    widget.content,
    destination: destination,
    card: widget.card,
    format: widget.format,
    source: widget.source,
  );

  Future<void> _onSave() async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final ok = await _run(
      _save,
      'Failed to save. Please try again.',
      (bytes) => saveImageToGallery(bytes, name: '${widget.fileName}_$stamp'),
    );
    if (!ok) return;
    _log(_save);
    _showDone(_save);
  }

  Future<void> _onCopy() async {
    final ok = await _run(_copy, 'Failed to copy. Please try again.', (
      bytes,
    ) async {
      final path = await _write(bytes);
      return ShareTargetsService.copyImage(path);
    });
    if (!ok) return;
    _log(_copy);
    _showDone(_copy);
  }

  Future<void> _onSystem() =>
      _run(_system, 'Failed to share. Please try again.', (bytes) async {
        final path = await _write(bytes);
        if (!mounted) return false;
        // iPad points the system sheet at what opened it, and fails without it.
        final box = context.findRenderObject() as RenderBox?;
        _log(_system);
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(path)],
            text: widget.text,
            sharePositionOrigin: box == null
                ? null
                : box.localToGlobal(Offset.zero) & box.size,
          ),
        );
        return true;
      });

  Future<void> _onTarget(ShareTarget target) async {
    final ok = await _run(
      target.name,
      'Couldn’t open ${target.label}. Try More instead.',
      (bytes) async => ShareTargetsService.send(
        target,
        path: await _write(bytes),
        text: widget.text,
      ),
    );
    if (!ok) return;
    _log(target.name);
  }

  Future<String> _write(Uint8List bytes) =>
      ShareTargetsService.writeImage(bytes, name: widget.fileName);

  /// Each app's own icon. Messages is a different app on each system:
  /// Google's on Android, Apple's on iOS.
  static Widget _iconFor(ShareTarget target, TargetPlatform platform) {
    final name = switch (target) {
      ShareTarget.messages =>
        platform == TargetPlatform.iOS ? 'messages_ios' : 'messages_android',
      ShareTarget.instagramStories ||
      ShareTarget.instagramMessage => 'instagram',
      _ => target.name,
    };
    return SvgPicture.asset(
      'assets/icon/apps/$name.svg',
      width: ShareAction.size,
      height: ShareAction.size,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blocked = _busy != null;

    Widget button(
      String id,
      String label,
      Widget icon,
      VoidCallback onTap, {
      String doneLabel = '',
      bool fullIcon = false,
    }) => ShareAction(
      icon: icon,
      fullIcon: fullIcon,
      label: label,
      doneLabel: doneLabel,
      theme: theme,
      isLoading: _busy == id,
      isSuccess: _done == id,
      onTap: blocked ? null : onTap,
    );

    final buttons = [
      button(
        _save,
        'Save',
        const Icon(FluentIcons.arrow_download_16_filled),
        _onSave,
        doneLabel: 'Saved!',
      ),
      button(
        _copy,
        'Copy',
        const Icon(FluentIcons.copy_16_filled),
        _onCopy,
        doneLabel: 'Copied!',
      ),
      for (final t in _targets)
        button(
          t.name,
          t.label,
          _iconFor(t, theme.platform),
          () => _onTarget(t),
          fullIcon: true,
        ),
      button(
        _system,
        'More',
        const Icon(FluentIcons.more_horizontal_24_filled),
        _onSystem,
      ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSize(
          duration: motionDuration(context, const Duration(milliseconds: 200)),
          curve: Curves.easeInOut,
          child: _error == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final full = constraints.maxWidth - 2 * _sidePadding;
            final fits = buttons.length * _minItemWidth <= full;
            // The padding on the right is past the edge until it's scrolled.
            final width = fits ? full : full + _sidePadding;
            // When they don't all fit, half a button shows at the edge, so
            // the row reads as one that scrolls.
            final shown = (width / _minItemWidth - 0.5).floor() + 0.5;
            final itemWidth = math.min(
              width / (fits ? buttons.length : shown),
              _maxItemWidth,
            );
            final row = SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: _sidePadding),
              scrollDirection: Axis.horizontal,
              physics: fits ? const NeverScrollableScrollPhysics() : null,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final b in buttons) SizedBox(width: itemWidth, child: b),
                ],
              ),
            );
            return fits ? Center(heightFactor: 1, child: row) : row;
          },
        ),
      ],
    );
  }
}
