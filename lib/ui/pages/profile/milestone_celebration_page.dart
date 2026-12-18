import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:read_stats/data/models/goal.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/goal_achievement_service.dart';
import 'package:read_stats/data/services/milestone_service.dart';
import 'package:read_stats/domain/badges.dart';
import 'package:read_stats/domain/reading_stats.dart';
import 'package:read_stats/domain/seasons.dart';

/// Holds celebrations back while a flow of several screens runs. Finishing a
/// book goes rating sheet, review, share, next in series, and the stack is
/// empty for a moment between each — a celebration let out then would land
/// under the next step. Once released, the queue shows straight away,
/// wherever the reader is: the end of such a flow is a safe moment, and the
/// one the medal belongs to.
abstract final class CelebrationHold {
  static final held = ValueNotifier<int>(0);

  static Future<void> during(Future<void> Function() flow) async {
    held.value++;
    try {
      await flow();
    } finally {
      held.value--;
    }
  }
}

/// One thing earned: what it is, and where it leaves the reader.
class Celebration {
  /// The medal and button colour; null for the app's accent.
  final Color? color;
  final IconData icon;

  /// Small caps line above the title, e.g. "GOLD UNLOCKED".
  final String eyebrow;
  final String title;
  final String subtitle;

  /// The footer: a headline and a line under it.
  final String total;
  final String note;

  /// One line for the list of what else was earned at the same time, under
  /// [title]: "Gold · Pages read", "Weekly goal met".
  final String summary;

  /// How much it stands out. When several land together the highest is shown
  /// large and the rest listed under it.
  final int rank;

  /// A season's medal carries its season's icon and colour on the medal's
  /// corner, as the season's medals do on Profile, so it never reads as the
  /// lifetime medal of the same name. Null for lifetime medals and goals.
  final Season? season;

  /// A reading goal the reader set, rather than a medal. Listed apart from
  /// the medals, and drawn square where a medal is round.
  final bool isGoal;

  const Celebration({
    this.color,
    this.season,
    this.isGoal = false,
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.total,
    required this.note,
    required this.summary,
    required this.rank,
  });

  /// Ten a tier, Bronze to Platinum; within one, a lifetime medal outranks a
  /// season's. A goal is the reader's own target, watched as it fills, so
  /// meeting it confirms what they saw coming, where a medal is news — a
  /// week's or month's goal ranks under every medal and is shown large only
  /// when nothing else was earned. A year's comes round so rarely that it
  /// sits just under a lifetime Gold. A one-off, for fun, sits between a
  /// Bronze and a Silver: a nice surprise, never the headline over real
  /// progress.
  static int _tierRank(BadgeTier tier) =>
      tier == BadgeTier.fun ? 12 : tier.index * 10;

  /// A badge tier just earned. The footer says what the next rung costs — a
  /// milestone screen that only looked backward would end the moment instead
  /// of feeding it forward. A one-off has no next rung: its footer is a line
  /// in its spirit instead.
  factory Celebration.badge(MilestoneUnlock unlock, ReadingStats stats) {
    final goal = unlock.goal;
    final tier = unlock.tier;
    if (goal.isOneOff) {
      return Celebration(
        color: badgeTierColor(tier.tier),
        icon: goal.icon,
        eyebrow: 'JUST FOR FUN',
        title: tier.title,
        subtitle: goal.title,
        total: goal.blurb ?? goal.title,
        note: 'A one-off: no levels, just bragging rights.',
        summary: 'Just for fun · ${goal.title}',
        rank: _tierRank(tier.tier),
      );
    }
    final next = goal.nextTier(stats);
    return Celebration(
      color: badgeTierColor(tier.tier),
      icon: goal.icon,
      // Said as a season's is, so the two read as a pair.
      eyebrow: 'LIFETIME · ${badgeTierLabel(tier.tier).toUpperCase()}',
      title: tier.title,
      subtitle: goal.title,
      total: goal.formatValue(goal.measure(stats)),
      note: next == null
          ? 'Every tier earned.'
          : 'Next: ${next.title} at ${goal.formatShortValue(next.threshold)}',
      summary: '${badgeTierLabel(tier.tier)} · ${goal.title}',
      rank: _tierRank(tier.tier) + 5,
    );
  }

  /// A seasonal medal just earned: [Celebration.badge] with the season in
  /// the eyebrow, and [stats] the season's own.
  factory Celebration.seasonBadge(
    MilestoneUnlock unlock,
    ReadingStats stats,
    Season season,
  ) {
    final goal = unlock.goal;
    final tier = unlock.tier;
    final next = goal.nextTier(stats);
    return Celebration(
      color: badgeTierColor(tier.tier),
      season: season,
      icon: goal.icon,
      eyebrow:
          '${season.name.toUpperCase()} · '
          '${badgeTierLabel(tier.tier).toUpperCase()}',
      title: tier.title,
      subtitle: goal.title,
      total: goal.formatValue(goal.measure(stats)),
      note: next == null
          ? 'Every tier earned this season.'
          : 'Next: ${next.title} at ${goal.formatShortValue(next.threshold)}',
      // The goal's title already says "this season".
      summary: '${badgeTierLabel(tier.tier)} · ${goal.title}',
      rank: _tierRank(tier.tier) + 3,
    );
  }

  /// A reading goal just met for its current period. Same flag and accent as
  /// the goal's entry in the Profile activity feed.
  factory Celebration.goal(GoalAchievement achievement) {
    final goal = achievement.goal;
    final p = achievement.progress;
    final unit = switch (goal.period) {
      GoalPeriod.weekly => 'week',
      GoalPeriod.monthly => 'month',
      GoalPeriod.yearly => 'year',
    };
    // Counted on UTC dates: across a clock change a local day is 23 or 25
    // hours, and inDays would round the last full day away.
    final now = DateTime.now();
    final end = p.periodEnd;
    final daysLeft = DateTime.utc(
      end.year,
      end.month,
      end.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    final streak = achievement.streak;
    final total = streak > 1 ? '$streak-$unit streak' : 'Streak started';
    // The eyebrow says which goal, the title what was reached; under it,
    // how early, and the footer looks ahead — as a badge's names the next
    // tier — rather than repeating any of it.
    return Celebration(
      isGoal: true,
      icon: Icons.flag,
      eyebrow: '${goal.period.label.toUpperCase()} GOAL MET',
      title: '${goal.metric.unitLabel(p.target)} this $unit',
      subtitle: _toSpare(daysLeft),
      total: total,
      note: 'Meet it next $unit to make it ${streak + 1}',
      // Listed under "Goals met", so the streak, not "met", is the news.
      summary: '${goal.period.label} · $total',
      rank: switch (goal.period) {
        GoalPeriod.weekly => 1,
        GoalPeriod.monthly => 2,
        GoalPeriod.yearly => _tierRank(BadgeTier.gold) + 4,
      },
    );
  }

  /// "With 3 days to spare", in the largest unit that reads naturally — a
  /// yearly goal met in August has months to spare, not 140 days.
  static String _toSpare(int days) {
    String of(int n, String unit) => '$n ${n == 1 ? unit : '${unit}s'}';
    if (days <= 0) return 'Made it on the last day';
    final amount = days < 14
        ? of(days, 'day')
        : days < 60
        ? of(days ~/ 7, 'week')
        : of(days ~/ 30, 'month');
    return 'With $amount to spare';
  }
}

/// Full-screen celebration shown the moment a badge tier is earned or a
/// reading goal is met.
///
/// Presented as a non-opaque route so it reads as an overlay dropped on top of
/// wherever the reader happened to be. Several can land at once — one long
/// session can meet a goal and cross the pages, time and season medals
/// together — and paging through them made the reader tap past each, so the
/// one that stands out most is shown large and the rest are listed under it,
/// arriving one by one. Tapping one brings it up large. One tap closes the
/// lot.
class MilestoneCelebrationPage extends StatefulWidget {
  final List<Celebration> celebrations;

  const MilestoneCelebrationPage({super.key, required this.celebrations});

  /// Fades in over the current screen instead of sliding a new page in — the
  /// medal arriving in place is the whole effect.
  static Route<void> route({required List<Celebration> celebrations}) {
    return PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: false,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) =>
          MilestoneCelebrationPage(celebrations: celebrations),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    );
  }

  @override
  State<MilestoneCelebrationPage> createState() =>
      _MilestoneCelebrationPageState();
}

/// When each part of the large medal moves, in ms from the start of its
/// timeline — see [_Beats.intro] and [_Beats.swap]. The pop itself is a
/// spring set off at [bang], not a span of the timeline.
class _Spec {
  final int total;
  final (int, int) appear;
  final (int, int) ring;
  final int bang;
  final (int, int)? shake;
  final (int, int) flash;
  final (int, int) shock;

  /// Whether the bang throws confetti: only the opening's does.
  final bool confetti;
  final (int, int)? sheen;
  final int textFrom;
  final int textStep;

  const _Spec({
    required this.total,
    required this.appear,
    required this.ring,
    required this.bang,
    required this.shake,
    required this.flash,
    required this.shock,
    required this.confetti,
    required this.sheen,
    required this.textFrom,
    required this.textStep,
  });
}

/// The large medal's animations, cut from one controller, played as a
/// stinger: a beat of nothing while the page settles, a build — the ring
/// winding round faster and faster, the medal drawing in on itself and
/// trembling — then the bang as the ring closes: a flash, the medal flung
/// out past its size, the screen kicked, a shockwave and confetti thrown
/// hard, which then drifts down slowly while the words rise in.
class _Beats {
  static const intro = _Spec(
    total: 3000,
    appear: (350, 300),
    ring: (350, 950),
    bang: 1300,
    shake: (1300, 420),
    flash: (1300, 420),
    shock: (1300, 850),
    confetti: true,
    sheen: (1950, 900),
    textFrom: 1420,
    textStep: 70,
  );

  /// Another brought up large from the list: the same, much quicker, with
  /// no kick, confetti or sheen — a second burst would make it a new moment.
  static const swap = _Spec(
    total: 1300,
    appear: (0, 120),
    ring: (0, 300),
    bang: 300,
    shake: null,
    flash: (300, 300),
    shock: (300, 600),
    confetti: false,
    sheen: null,
    textFrom: 340,
    textStep: 45,
  );

  /// Slow, then faster and faster: the wind-up, closing at full speed.
  static const _windUp = Cubic(0.55, 0, 0.95, 0.5);

  /// A long, soft landing: most of the way at once, the rest settled into.
  static const rise = Cubic(0.22, 1, 0.36, 1);
  static const riseMs = 560;

  final _Spec spec;
  final CurvedAnimation appear;
  final CurvedAnimation ring;
  final CurvedAnimation? shake;
  final CurvedAnimation flash;
  final CurvedAnimation shock;
  final CurvedAnimation? sheen;

  /// Eyebrow, title, subtitle, footer.
  final List<CurvedAnimation> text;

  _Beats(AnimationController c, this.spec)
    : appear = _span(c, spec, spec.appear, Curves.easeOut),
      ring = _span(c, spec, spec.ring, _windUp),
      shake = spec.shake == null
          ? null
          : _span(c, spec, spec.shake!, Curves.linear),
      flash = _span(c, spec, spec.flash, Curves.easeOutCubic),
      shock = _span(c, spec, spec.shock, Curves.easeOutCubic),
      sheen = spec.sheen == null
          ? null
          : _span(c, spec, spec.sheen!, Curves.easeInOutSine),
      text = [
        for (var i = 0; i < 4; i++)
          _span(c, spec, (spec.textFrom + spec.textStep * i, riseMs), rise),
      ];

  static CurvedAnimation _span(
    AnimationController c,
    _Spec spec,
    (int, int) at,
    Curve curve,
  ) {
    final (from, ms) = at;
    return CurvedAnimation(
      parent: c,
      curve: Interval(
        (from / spec.total).clamp(0.0, 1.0),
        ((from + ms) / spec.total).clamp(0.0, 1.0),
        curve: curve,
      ),
    );
  }

  /// Ms into the timeline [c] is.
  double ms(AnimationController c) => c.value * spec.total;

  /// The medal trembling as the ring nears its close: nothing at first,
  /// growing fast over the last stretch of the wind-up. In px.
  Offset tremble(AnimationController c) {
    final t = ms(c);
    final (from, len) = spec.ring;
    if (t < from || t >= spec.bang) return Offset.zero;
    final p = (t - from) / len;
    final amp = 1.8 * math.pow(p, 5);
    return Offset(math.sin(t / 11) * amp, math.cos(t / 13) * amp);
  }

  /// The screen kicked by the bang: a jolt that rings down. In px.
  Offset kick(AnimationController c) {
    final k = shake?.value;
    if (k == null || k <= 0 || k >= 1) return Offset.zero;
    final amp = 7 * math.pow(1 - k, 2);
    return Offset(
      math.sin(k * math.pi * 7) * amp * 0.6,
      math.sin(k * math.pi * 9 + 1) * amp,
    );
  }

  void dispose() {
    appear.dispose();
    ring.dispose();
    shake?.dispose();
    flash.dispose();
    shock.dispose();
    sheen?.dispose();
    for (final a in text) {
      a.dispose();
    }
  }
}

class _MilestoneCelebrationPageState extends State<MilestoneCelebrationPage>
    with TickerProviderStateMixin {
  /// The page's own timeline, played once alongside [_Beats.intro]: the
  /// glow gathering faintly through the build and bursting out at the bang,
  /// then the button and the rest arriving on the heels of the medal's
  /// words, the gaps between them closing up (see [_rowStart]) so the list
  /// pours in rather than ticks in.
  static const _gatherAt = (350, 950);
  static const _bangAt = (1300, 320);
  static const _buttonAt = 1750;
  static const _labelAt = 1820;
  static const _rowAt = 1900;
  static const _rowFirstGap = 75;
  static const _rowGapShrink = 7;
  static const _rowMinGap = 38;

  /// Rows past this many arrive without a haptic of their own: a long list
  /// would otherwise buzz.
  static const _rowTicks = 3;

  /// The glow starts breathing once the opening has settled.
  static const _breatheAfter = Duration(milliseconds: 2900);

  /// The medal's pop: a stiff spring, well under half damped, so it is
  /// flung out well past its size and snaps back once.
  static final _popSpring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 420,
    ratio: 0.36,
  );

  /// Speed the pop starts with: the ring's, closing at full tilt.
  static const double _popVelocity = 7;

  /// When row [i] starts arriving, in the page's ms.
  static int _rowStart(int i) {
    var at = _rowAt;
    for (var k = 0; k < i; k++) {
      at += math.max(_rowMinGap, _rowFirstGap - _rowGapShrink * k);
    }
    return at;
  }

  /// Above and below the scrolling content: the medal's glow reaches about
  /// this far past it.
  static const double _scrollPadding = 44;

  /// How far in from the scroll area's edges content fades out.
  static const double _edgeFade = 28;

  /// Highest [Celebration.rank] first; ties keep the order they came in.
  late final List<Celebration> _all = () {
    final indexed = widget.celebrations.indexed.toList()
      ..sort((a, b) {
        final byRank = b.$2.rank.compareTo(a.$2.rank);
        return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
      });
    return [for (final (_, c) in indexed) c];
  }();

  late Celebration _hero = _all.first;

  /// Every one that has been shown large and then left, in the order it was
  /// left.
  final List<Celebration> _left = [];

  bool _seen(Celebration c) => _left.any((v) => identical(v, c));

  /// The list under the large medal, holding every one, the one shown large
  /// too — marked where it stands, so tapping a row never takes it out of
  /// the list. Those not yet left keep their places, best first; one is
  /// moved only when it is left, to the bottom, where it then stays — seeing
  /// it again marks it there rather than moving it back up. Empty when only
  /// one was earned.
  List<Celebration> get _listed => _all.length < 2
      ? const []
      : [
          for (final c in _all)
            if (!_seen(c)) c,
          ..._left,
        ];

  /// The large medal's timeline, replayed short when another is brought up.
  late final AnimationController _medal;
  late _Beats _beats;

  /// The pop's spring: 0 until the ring closes, then over 1 and back.
  late final AnimationController _pop;

  /// The confetti's own clock, so bringing another medal up mid-fall leaves
  /// it falling rather than wiping it from the air.
  late final AnimationController _burst;

  /// Where the bang went off, fixed then, so scrolling the page doesn't drag
  /// the confetti and shockwave along with it.
  Offset? _bangOrigin;

  final _scroll = ScrollController();

  /// The page's, once: see [_gatherAt].
  late final AnimationController _page;
  late final int _pageMs = math.max<int>(
    _buttonAt + _Beats.riseMs,
    _rowStart(math.max<int>(_all.length - 1, 0)) + _Beats.riseMs,
  );
  late final CurvedAnimation _gather;
  late final CurvedAnimation _bloom;
  late final CurvedAnimation _button;
  late final CurvedAnimation _label;
  late final List<CurvedAnimation> _rowIn;

  late final AnimationController _breathe;
  Timer? _breatheStart;

  final int _seed = math.Random().nextInt(1 << 16);
  final _stackKey = GlobalKey();
  final _medalKey = GlobalKey();

  /// Whether this run's pop has had its haptic, and how many rows theirs.
  bool _popped = false;
  int _arrived = 0;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('milestone_celebration');
    _medal = AnimationController(vsync: this)..addListener(_onMedalTick);
    _pop = AnimationController.unbounded(vsync: this);
    _burst = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (_BurstPainter.life * 1000).round()),
    );
    _play(_Beats.intro);

    _page = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _pageMs),
    )..addListener(_onPageTick);
    _gather = _pageSpan(_gatherAt.$1, _gatherAt.$2, Curves.easeInCubic);
    _bloom = _pageSpan(_bangAt.$1, _bangAt.$2, Curves.easeOutExpo);
    _button = _pageSpan(_buttonAt, _Beats.riseMs, _Beats.rise);
    _label = _pageSpan(_labelAt, _Beats.riseMs, _Beats.rise);
    _rowIn = [
      for (var i = 0; i < _all.length; i++)
        _pageSpan(_rowStart(i), _Beats.riseMs, _Beats.rise),
    ];
    _page.forward();

    _breathe = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    );
    _breatheStart = Timer(_breatheAfter, () {
      if (mounted && !_reduceMotion) _breathe.repeat(reverse: true);
    });
  }

  CurvedAnimation _pageSpan(int from, int ms, Curve curve) => CurvedAnimation(
    parent: _page,
    curve: Interval(
      (from / _pageMs).clamp(0.0, 1.0),
      ((from + ms) / _pageMs).clamp(0.0, 1.0),
      curve: curve,
    ),
  );

  bool get _reduceMotion => MediaQuery.of(context).disableAnimations;

  /// Starts the large medal's timeline from the top, cut to [spec]. [_beats]
  /// is set before the controller moves: starting it notifies
  /// [_onMedalTick], which reads it.
  void _play(_Spec spec) {
    _popped = false;
    _pop.value = 0;
    _medal.duration = Duration(milliseconds: spec.total);
    _beats = _Beats(_medal, spec);
    _medal.forward(from: 0);
  }

  @override
  void dispose() {
    _breatheStart?.cancel();
    _beats.dispose();
    _gather.dispose();
    _bloom.dispose();
    _button.dispose();
    _label.dispose();
    for (final a in _rowIn) {
      a.dispose();
    }
    _medal.dispose();
    _pop.dispose();
    _burst.dispose();
    _scroll.dispose();
    _page.dispose();
    _breathe.dispose();
    super.dispose();
  }

  /// The ring closing is the bang: it sets the medal's spring off, with a
  /// heavy haptic for the opening and a light one when a row is brought up.
  void _onMedalTick() {
    if (_popped) return;
    if (_beats.ms(_medal) < _beats.spec.bang) return;
    _popped = true;
    _bangOrigin = _medalCentre();
    if (_reduceMotion) {
      _pop.value = 1;
    } else {
      _pop.animateWith(SpringSimulation(_popSpring, 0, 1, _popVelocity));
      if (_beats.spec.confetti) _burst.forward(from: 0);
    }
    if (identical(_beats.spec, _Beats.intro)) {
      HapticFeedback.heavyImpact();
    } else {
      HapticFeedback.selectionClick();
    }
  }

  /// As each of the first listed rows starts arriving, a light tick to go
  /// with it.
  void _onPageTick() {
    if (_all.length < 2 || _arrived >= math.min(_rowTicks, _all.length)) {
      return;
    }
    if (_page.value * _pageMs < _rowStart(_arrived)) return;
    _arrived++;
    HapticFeedback.selectionClick();
  }

  /// Brings [c] up large, in place of the one that was, scrolling back up
  /// to it first if the list had been scrolled — tapped from far down, it
  /// would otherwise change out of sight. The scroll beats the swap's bang
  /// there, so the bang goes off where the medal has come to rest.
  void _show(Celebration c) {
    if (identical(c, _hero)) return;
    if (_scroll.hasClients && _scroll.offset > 0) {
      _scroll.animateTo(
        0,
        duration: Duration(milliseconds: _Beats.swap.bang - 40),
        curve: Curves.easeOutCubic,
      );
    }
    final old = _beats;
    setState(() {
      if (!_seen(_hero)) _left.add(_hero);
      _hero = c;
      _play(_Beats.swap);
    });
    old.dispose();
  }

  /// The medal's centre in the page's own coordinates, where the shockwave
  /// and confetti start — from the last layout.
  Offset? _medalCentre() {
    final medal = _medalKey.currentContext?.findRenderObject() as RenderBox?;
    final stack = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (medal == null || stack == null || !medal.hasSize) return null;
    return medal.localToGlobal(medal.size.center(Offset.zero), ancestor: stack);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hero = _hero;
    final tierColor = hero.color ?? cs.primary;
    // White reads on every tier colour; the accent brings its own pairing.
    final onTierColor = hero.color == null ? cs.onPrimary : Colors.white;
    // Honour the OS "reduce motion" switch: the ring is already full and
    // everything fades in — no pop, shockwave, confetti, sheen, rise or
    // breathing.
    final reduceMotion = _reduceMotion;
    final others = _listed;
    final medalSize = switch (_all.length) {
      1 => 156.0,
      < 4 => 128.0,
      _ => 112.0,
    };

    return Scaffold(
      // Opaque: at all see-through, the page underneath read through the
      // list. The route still fades in over it.
      backgroundColor: cs.surface,
      body: Stack(
        key: _stackKey,
        children: [
          // Tier-coloured wash behind the medal, strongest at its centre. A
          // faint, tight glow gathers through the build, bursts out wide at
          // the bang — overbright for a moment — then breathes slowly. It
          // follows the medal shown large, its colour easing across. The
          // gradient's own radius grows, not the box it is drawn in, so it
          // always fades to nothing inside the screen: shrinking the box cut
          // the glow off square at its edges.
          Positioned.fill(
            child: TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: tierColor),
              duration: const Duration(milliseconds: 420),
              builder: (context, color, _) => AnimatedBuilder(
                animation: Listenable.merge([_page, _breathe, _medal]),
                builder: (context, _) {
                  final gather = reduceMotion ? 0.0 : _gather.value;
                  final bloom = _bloom.value;
                  final f = _beats.flash.value;
                  final flash = reduceMotion || f <= 0 || f >= 1
                      ? 0.0
                      : 0.6 * (1 - f);
                  final breathe = _breathe.value;
                  final strength =
                      (0.3 * gather * (1 - bloom) +
                              bloom * (1 - 0.2 * breathe) +
                              flash)
                          .clamp(0.0, 1.0);
                  final radius = reduceMotion
                      ? 0.9
                      : 0.25 +
                            0.15 * gather +
                            0.5 * bloom +
                            0.07 * breathe +
                            0.12 * flash;
                  final c = color ?? tierColor;
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment(0, others.isEmpty ? -0.35 : -0.5),
                        radius: radius,
                        // Falling off softly, with no ring where it ends.
                        colors: [
                          for (final a in const [
                            1.0,
                            0.72,
                            0.42,
                            0.18,
                            0.05,
                            0,
                          ])
                            c.withValues(alpha: 0.24 * strength * a),
                        ],
                        stops: const [0, 0.2, 0.4, 0.6, 0.8, 1],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          SafeArea(
            // Kicked by the bang, the whole screen jolting and settling.
            child: AnimatedBuilder(
              animation: _medal,
              builder: (context, child) => Transform.translate(
                offset: reduceMotion ? Offset.zero : _beats.kick(_medal),
                child: child,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: IconButton(
                            icon: const Icon(Icons.close),
                            color: cs.onSurfaceVariant,
                            tooltip: 'Dismiss',
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ),
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, box) => ShaderMask(
                            // Content scrolling past either edge dissolves
                            // rather than being cut.
                            blendMode: BlendMode.dstIn,
                            shaderCallback: (rect) => LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: const [
                                Colors.transparent,
                                Colors.black,
                                Colors.black,
                                Colors.transparent,
                              ],
                              stops: [
                                0,
                                _edgeFade / rect.height,
                                1 - _edgeFade / rect.height,
                                1,
                              ],
                            ).createShader(rect),
                            child: SingleChildScrollView(
                              controller: _scroll,
                              // Room above the medal for its glow and the
                              // spring past its size, which the scroll view
                              // would otherwise clip.
                              padding: const EdgeInsets.fromLTRB(
                                28,
                                _scrollPadding,
                                28,
                                _scrollPadding,
                              ),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: math.max(
                                    0,
                                    box.maxHeight - _scrollPadding * 2,
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    _buildHero(
                                      theme,
                                      hero,
                                      tierColor,
                                      reduceMotion,
                                      medal: medalSize,
                                    ),
                                    if (others.isNotEmpty) ...[
                                      const SizedBox(height: 28),
                                      _buildOthers(theme, others, reduceMotion),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      _Rise(
                        animation: _button,
                        reduceMotion: reduceMotion,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(28, 8, 28, 20),
                          // Easing to the colour of the medal brought up,
                          // with the glow, rather than snapping.
                          child: TweenAnimationBuilder<Color?>(
                            tween: ColorTween(end: tierColor),
                            duration: const Duration(milliseconds: 420),
                            builder: (context, color, _) => FilledButton(
                              onPressed: () => Navigator.of(context).pop(),
                              style: FilledButton.styleFrom(
                                backgroundColor: color,
                                foregroundColor: onTierColor,
                                minimumSize: const Size.fromHeight(52),
                                textStyle: theme.textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              child: const Text('Nice'),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Over everything, from the medal's centre: the shockwave and the
          // confetti.
          if (!reduceMotion)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: Listenable.merge([_medal, _burst]),
                  builder: (context, _) => CustomPaint(
                    painter: _BurstPainter(
                      origin: _bangOrigin,
                      radius: medalSize / 2,
                      shock: _beats.shock.value,
                      flash: _beats.flash.value,
                      color: tierColor,
                      seconds: _burst.isAnimating
                          ? _burst.value * _BurstPainter.life
                          : 0,
                      seed: _seed,
                      colors: [
                        for (final c in _all.take(3)) c.color ?? cs.primary,
                        cs.primary,
                        cs.tertiary,
                        Colors.white,
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The one shown large: medal, what it is, and the footer. The [medal]
  /// shrinks as more are listed under it, so they fit beside it.
  Widget _buildHero(
    ThemeData theme,
    Celebration c,
    Color tierColor,
    bool reduceMotion, {
    required double medal,
  }) {
    final cs = theme.colorScheme;
    final compact = medal < 156;
    final b = _beats;
    Widget rise(int i, Widget child) =>
        _Rise(animation: b.text[i], reduceMotion: reduceMotion, child: child);
    return Column(
      children: [
        _buildMedal(
          tierColor,
          c.icon,
          reduceMotion,
          size: medal,
          season: c.season,
        ),
        SizedBox(height: compact ? 24 : 32),
        rise(
          0,
          Text(
            c.eyebrow,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelMedium?.copyWith(
              color: tierColor,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.6,
            ),
          ),
        ),
        const SizedBox(height: 10),
        rise(
          1,
          Text(
            c.title,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 8),
        rise(
          2,
          Text(
            c.subtitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
        ),
        SizedBox(height: compact ? 20 : 24),
        rise(3, _buildFooter(theme, c)),
      ],
    );
  }

  /// The medal, scaled up from the Profile grid's tile so the two read as the
  /// same object: its ring fills round as the grid's does toward a tier, and
  /// when it closes the medal pops.
  Widget _buildMedal(
    Color tierColor,
    IconData icon,
    bool reduceMotion, {
    required double size,
    Season? season,
  }) {
    final b = _beats;
    final inner = size * 0.76;
    return SizedBox(
      key: _medalKey,
      width: size,
      height: size,
      child: AnimatedBuilder(
        animation: Listenable.merge([_medal, _pop]),
        builder: (context, _) {
          final appear = b.appear.value;
          final ring = b.ring.value;
          final pop = _pop.value;
          final banged = _popped;
          // The build: the medal dim and drawing in on itself as the ring
          // winds round, trembling as it nears the close. The bang: flung
          // from there out past its size by the spring, and back.
          final scale = reduceMotion
              ? 1.0
              : banged
              ? 0.5 + 0.5 * pop
              : 0.62 - 0.12 * ring;
          final opacity = reduceMotion
              ? appear
              : banged
              ? (0.55 + 0.45 * pop).clamp(0.0, 1.0)
              : 0.55 * appear;
          final glow = banged ? pop.clamp(0.0, 1.0) : 0.0;
          final sheen = b.sheen?.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: appear,
                child: SizedBox(
                  width: size,
                  height: size,
                  child: CircularProgressIndicator(
                    value: reduceMotion ? 1 : ring,
                    // Thickening as it closes, so the close lands.
                    strokeWidth: reduceMotion ? 5 : 4 + 1.5 * glow,
                    strokeCap: StrokeCap.round,
                    backgroundColor: tierColor.withValues(alpha: 0.18),
                    valueColor: AlwaysStoppedAnimation(tierColor),
                  ),
                ),
              ),
              Opacity(
                opacity: opacity,
                child: Transform.translate(
                  offset: reduceMotion ? Offset.zero : b.tremble(_medal),
                  child: Transform.scale(
                    scale: scale,
                    child: Container(
                      width: inner,
                      height: inner,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: tierColor.withValues(alpha: 0.16),
                        boxShadow: [
                          BoxShadow(
                            color: tierColor.withValues(alpha: 0.34 * glow),
                            blurRadius: 44,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Icon(icon, size: inner * 0.5, color: tierColor),
                            // A light crossing the medal once it has landed.
                            if (!reduceMotion &&
                                sheen != null &&
                                sheen > 0 &&
                                sheen < 1)
                              Positioned.fill(
                                child: FractionalTranslation(
                                  translation: Offset(-1.5 + 3 * sheen, 0),
                                  child: const DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment(-1, -0.6),
                                        end: Alignment(1, 0.6),
                                        colors: [
                                          Color(0x00FFFFFF),
                                          Color(0x61FFFFFF),
                                          Color(0x00FFFFFF),
                                        ],
                                        stops: [0.35, 0.5, 0.65],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // The season's mark, stamped on as the medal lands.
              if (season != null)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Opacity(
                    opacity: reduceMotion ? appear : glow,
                    child: Transform.scale(
                      scale: reduceMotion
                          ? 1
                          : banged
                          ? math.max(0.0, pop)
                          : 0,
                      child: _SeasonMark(season: season, size: size * 0.3),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Where the reader stands now — see the [Celebration] constructors.
  Widget _buildFooter(ThemeData theme, Celebration c) {
    final cs = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            c.total,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            c.note,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// Everything else earned at the same time, arriving in turn: goals met
  /// in a card of their own above the medals. Goals come first because
  /// there are seldom more than two and they are the reader's own; the
  /// medals can run long, and below is where a long list belongs.
  Widget _buildOthers(
    ThemeData theme,
    List<Celebration> others,
    bool reduceMotion,
  ) {
    final goals = [
      for (final c in others)
        if (c.isGoal) c,
    ];
    final medals = [
      for (final c in others)
        if (!c.isGoal) c,
    ];
    // The labels and cards arrive together, so a card is never on screen
    // empty; its rows then pour into it, the goals' first.
    return _Rise(
      animation: _label,
      reduceMotion: reduceMotion,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (goals.isNotEmpty)
            _buildGroup(theme, 'GOALS MET', goals, 0, reduceMotion),
          if (goals.isNotEmpty && medals.isNotEmpty) const SizedBox(height: 22),
          if (medals.isNotEmpty)
            _buildGroup(
              theme,
              'MEDALS EARNED',
              medals,
              goals.length,
              reduceMotion,
            ),
        ],
      ),
    );
  }

  /// One labelled card of rows; [first] is the first row's place in the
  /// whole list, for when it arrives.
  Widget _buildGroup(
    ThemeData theme,
    String label,
    List<Celebration> rows,
    int first,
    bool reduceMotion,
  ) {
    final cs = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The label, and how many are in it: a small count in a pill
        // beside it, there to be read when there are many and passed over
        // when there are few.
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color: cs.onSurfaceVariant.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${rows.length}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
        Material(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++)
                _Rise(
                  key: ObjectKey(rows[i]),
                  animation: _rowIn[first + i],
                  reduceMotion: reduceMotion,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (i > 0)
                        Divider(
                          height: 1,
                          indent: 70,
                          color: cs.outlineVariant.withValues(alpha: 0.4),
                        ),
                      _buildRow(theme, rows[i]),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// One listed. The one shown large is lit in its colour and marked
  /// "Showing"; those seen and left go grey and carry a tick, and can still
  /// be tapped to see them again. The light and the grey ease across as the
  /// reader moves between them.
  Widget _buildRow(ThemeData theme, Celebration c) {
    final cs = theme.colorScheme;
    final showing = identical(c, _hero);
    final seen = !showing && _seen(c);
    final own = c.color ?? cs.primary;
    final color = seen ? cs.onSurfaceVariant : own;
    return Semantics(
      selected: showing,
      button: true,
      child: InkWell(
        onTap: () => _show(c),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          color: showing ? own.withValues(alpha: 0.12) : Colors.transparent,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 260),
            opacity: seen ? 0.55 : 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        // Medals round, goals square: a goal is a target the
                        // reader set, not a medal.
                        decoration: BoxDecoration(
                          shape: c.isGoal
                              ? BoxShape.rectangle
                              : BoxShape.circle,
                          borderRadius: c.isGoal
                              ? BorderRadius.circular(12)
                              : null,
                          color: seen ? null : color.withValues(alpha: 0.16),
                          border: Border.all(
                            color: seen ? cs.outlineVariant : color,
                            width: 2,
                          ),
                        ),
                        child: Icon(c.icon, size: 21, color: color),
                      ),
                      if (c.season case final season?)
                        Positioned(
                          right: -4,
                          bottom: -4,
                          child: _SeasonMark(
                            season: season,
                            size: 20,
                            muted: seen,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          c.summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (showing) ...[
                    const SizedBox(width: 8),
                    Text(
                      'Showing',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: own,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ] else if (seen) ...[
                    const SizedBox(width: 8),
                    Icon(
                      Icons.check_circle,
                      size: 20,
                      color: cs.onSurfaceVariant,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A season's icon in its colour, as a small disc on a medal's corner — the
/// mark that tells a season's medal from a lifetime one. Ringed in the page's
/// background so it sits cut out of the medal under it; grey once [muted].
class _SeasonMark extends StatelessWidget {
  final Season season;
  final double size;
  final bool muted;

  const _SeasonMark({
    required this.season,
    required this.size,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = muted ? cs.onSurfaceVariant : season.color;
    return Tooltip(
      message: season.name,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.alphaBlend(color.withValues(alpha: 0.22), cs.surface),
          border: Border.all(color: cs.surface, width: size * 0.1),
        ),
        child: Icon(season.icon, size: size * 0.56, color: color),
      ),
    );
  }
}

/// [child] fading in and gliding 20 px up into place as [animation] runs,
/// the fade done before the glide so it lands solid; with motion reduced,
/// only the fade.
class _Rise extends StatelessWidget {
  final Animation<double> animation;
  final bool reduceMotion;
  final Widget child;

  const _Rise({
    super.key,
    required this.animation,
    required this.reduceMotion,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, child) {
      final v = animation.value;
      // Not tappable until it is mostly there: an unseen row or button
      // could otherwise be hit while the medal is still winding up.
      return IgnorePointer(
        ignoring: v < 0.5,
        child: Opacity(
          opacity: reduceMotion ? v.clamp(0.0, 1.0) : (v / 0.6).clamp(0.0, 1.0),
          child: reduceMotion
              ? child
              : Transform.translate(
                  offset: Offset(0, 20 * (1 - v)),
                  child: child,
                ),
        ),
      );
    },
    child: child,
  );
}

/// From the medal's centre as it pops: a ring of its colour spreading out and
/// fading, and confetti thrown out in every direction, slowed by the air and
/// pulled down, each piece tumbling. Pieces come from [seed], a new one each
/// time the page opens, and are worked out from [seconds] rather than
/// stored, so nothing is allocated per frame.
class _BurstPainter extends CustomPainter {
  final Offset? origin;
  final double radius;
  final double shock;
  final double flash;
  final Color color;
  final double seconds;
  final int seed;
  final List<Color> colors;

  static const int _count = 80;

  /// The throw: hard, and stopped short by the air, so the burst is a
  /// sudden spray that hangs.
  static const double _throwDrag = 3.4;

  /// The fall: a light pull against a lot of air, so pieces drift down at
  /// about [_gravity] / [_fallDrag] px a second instead of dropping.
  static const double _gravity = 420;
  static const double _fallDrag = 2.4;
  static const double life = 3.9;

  _BurstPainter({
    required this.origin,
    required this.radius,
    required this.shock,
    required this.flash,
    required this.color,
    required this.seconds,
    required this.seed,
    required this.colors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final o = origin;
    if (o == null) return;
    final paint = Paint();

    // The bang's flash: a hot white-to-tier glare over the medal, gone fast.
    if (flash > 0 && flash < 1) {
      final left = 1 - flash;
      final r = radius * (1.1 + 1.6 * flash);
      paint.shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.85 * left * left),
          color.withValues(alpha: 0.5 * left * left),
          color.withValues(alpha: 0),
        ],
        stops: const [0, 0.45, 1],
      ).createShader(Rect.fromCircle(center: o, radius: r));
      canvas.drawCircle(o, r, paint);
      paint.shader = null;
    }

    // Two shockwaves, the second a beat behind and fainter.
    for (final (lag, strength) in const [(0.0, 0.9), (0.2, 0.45)]) {
      final s = (shock - lag) / (1 - lag);
      if (s <= 0 || s >= 1) continue;
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4 * (1 - s) + 0.5
        ..color = color.withValues(alpha: strength * (1 - s));
      canvas.drawCircle(o, radius * (1 + 1.9 * s), paint);
    }
    paint.style = PaintingStyle.fill;

    final t = seconds;
    if (t <= 0 || t >= life) return;
    final rng = math.Random(seed * 7919 + 13);
    // The throw dies away fast; the fall levels off at a drift.
    final thrown = (1 - math.exp(-_throwDrag * t)) / _throwDrag;
    final drift =
        _gravity / _fallDrag * (t - (1 - math.exp(-_fallDrag * t)) / _fallDrag);
    // Fading out over the last third, eased so none blinks out.
    final left = 1 - t / life;
    final fade = left > 0.33 ? 1.0 : Curves.easeIn.transform(left / 0.33);
    // Each grows to full size over its first instant instead of appearing.
    final grow = math.min(1.0, 0.5 + t * 12);
    for (var i = 0; i < _count; i++) {
      final angle = rng.nextDouble() * math.pi * 2;
      final speed = 520 + rng.nextDouble() * 620;
      // Thrown upward overall, so the burst rises before it falls.
      final vx = math.cos(angle) * speed;
      final vy = math.sin(angle) * speed - 380;
      // Lighter pieces float, heavier ones sink a little faster.
      final weight = 0.75 + rng.nextDouble() * 0.5;
      final w = 5.0 + rng.nextDouble() * 5;
      final round = rng.nextDouble() < 0.3;
      final h = round ? w : 8.0 + rng.nextDouble() * 6;
      final spin = (rng.nextDouble() - 0.5) * 8;
      final tumble = 0.8 + rng.nextDouble() * 1.4;
      final sway = 8 + rng.nextDouble() * 18;
      final swayRate = 2.5 + rng.nextDouble() * 2.5;
      final phase = rng.nextDouble() * math.pi * 2;
      final c = colors[i % colors.length];

      // Fluttering side to side once the throw has worn off.
      final flutter =
          math.sin(t * swayRate + phase) * sway * (1 - math.exp(-1.5 * t));
      final x = o.dx + vx * thrown + flutter;
      final y = o.dy + vy * thrown + drift * weight;
      if (y > size.height + 20) continue;

      paint.color = c.withValues(alpha: 0.95 * fade);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(spin * t + phase);
      // Turning over as it falls: its face narrows and widens again, never
      // quite to an edge, so no piece vanishes into a line.
      final turn = math.cos(t * tumble * math.pi * 2 + phase).abs();
      canvas.scale(grow, grow * (0.25 + 0.75 * turn));
      if (round) {
        canvas.drawCircle(Offset.zero, w / 2, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: w, height: h),
            const Radius.circular(1.5),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _BurstPainter old) =>
      old.seconds != seconds ||
      old.shock != shock ||
      old.flash != flash ||
      old.origin != origin ||
      old.seed != seed;
}
