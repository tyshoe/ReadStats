import 'dart:async';

import 'package:flutter/material.dart';
import 'package:read_stats/ui/widgets/import_progress_dialog.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// A heads-up card that slides down from the top of the app, like a
/// notification: for news from work the reader isn't watching — a backup
/// that finished, daily or after they left its page. It goes by itself
/// after a few seconds, or on a tap or a swipe up.
@immutable
class TopNotice {
  final IconData icon;
  final String title;
  final String? body;
  final bool isError;

  const TopNotice({
    required this.icon,
    required this.title,
    this.body,
    this.isError = false,
  });
}

final _notice = ValueNotifier<TopNotice?>(null);

/// Shows [notice] over whatever screen is open, in place of one still up.
void showTopNotice(TopNotice notice) => _notice.value = notice;

/// Pins [showTopNotice]'s card over the app. Sits in `MaterialApp.builder`,
/// above every route, below the import pill when one is up.
class TopNoticeHost extends StatefulWidget {
  final Widget child;

  const TopNoticeHost({super.key, required this.child});

  @override
  State<TopNoticeHost> createState() => _TopNoticeHostState();
}

class _TopNoticeHostState extends State<TopNoticeHost> {
  static const _shownFor = Duration(seconds: 6);

  TopNotice? _current;
  bool _visible = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _notice.addListener(_onNotice);
  }

  @override
  void dispose() {
    _notice.removeListener(_onNotice);
    _timer?.cancel();
    super.dispose();
  }

  void _onNotice() {
    final notice = _notice.value;
    if (notice == null) return;
    _notice.value = null;
    _timer?.cancel();
    setState(() {
      _current = notice;
      _visible = true;
    });
    _timer = Timer(_shownFor, _hide);
  }

  void _hide() {
    _timer?.cancel();
    if (mounted) setState(() => _visible = false);
  }

  @override
  Widget build(BuildContext context) {
    final notice = _current;
    return Stack(
      children: [
        widget.child,
        if (notice != null)
          ValueListenableBuilder(
            valueListenable: importBanner,
            builder: (context, pill, card) => AnimatedPositioned(
              duration: motionDuration(context, const Duration(milliseconds: 200)),
              // Under the import pill while one is up.
              top: MediaQuery.paddingOf(context).top +
                  8 +
                  (pill == null ? 0 : 44),
              left: 12,
              right: 12,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: card,
                ),
              ),
            ),
            child: IgnorePointer(
              ignoring: !_visible,
              child: AnimatedSlide(
                offset: _visible ? Offset.zero : const Offset(0, -1.6),
                duration: motionDuration(context, const Duration(milliseconds: 280)),
                curve: _visible ? Curves.easeOutCubic : Curves.easeInCubic,
                onEnd: () {
                  if (!_visible && mounted) setState(() => _current = null);
                },
                child: Semantics(
                  // Said as it drops in: it goes by itself after a few seconds.
                  container: true,
                  liveRegion: true,
                  hint: 'Dismisses it',
                  child: GestureDetector(
                    onTap: _hide,
                    onVerticalDragEnd: (details) {
                      if ((details.primaryVelocity ?? 0) < 0) _hide();
                    },
                    child: _NoticeCard(notice: notice),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _NoticeCard extends StatelessWidget {
  final TopNotice notice;

  const _NoticeCard({required this.notice});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      elevation: 6,
      color: colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: notice.isError
                  ? colors.errorContainer
                  : colors.primary.withAlpha(40),
              child: Icon(
                notice.icon,
                size: 20,
                color: notice.isError ? colors.onErrorContainer : colors.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    notice.title,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  if (notice.body != null)
                    Text(
                      notice.body!,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
