import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/services/registration_status.dart';
import '../../../l10n/l10n.dart';
import '../registration_refresher.dart';

String _date(BuildContext c, DateTime d) {
  final locale = Localizations.localeOf(c).toString();
  return '${Fmt.pattern('yMMMMd', locale).format(d)} ${Fmt.pattern('Hm', locale).format(d)}';
}

/// Kapalı / dolu programın neden metni (site metinleriyle aynı); kayıt açık ve yer varsa null.
String? registrationReason(BuildContext c, RegistrationStatus s) {
  final l = c.l10n;
  return switch (s.code) {
    RegistrationCode.notYetOpen => s.salesStart == null ? l.kytNotYetOpen : l.kytOpensOn(_date(c, s.salesStart!)),
    RegistrationCode.salesEnded => l.kytSalesEnded,
    RegistrationCode.programStarted => l.kytProgramStarted,
    RegistrationCode.closed => l.kytClosed,
    RegistrationCode.invited => l.kytInvited,
    RegistrationCode.unknown => null,
    RegistrationCode.open => switch (s.occupancy) {
      Occupancy.full => l.kytFull,
      Occupancy.waitlist => l.kytWaitlist,
      _ => null,
    },
  };
}

/// Kapalı düğmenin kısa etiketi (koda göre).
String registrationCta(BuildContext c, RegistrationCode code) {
  final l = c.l10n;
  return switch (code) {
    RegistrationCode.notYetOpen => l.kytCtaNotYetOpen,
    RegistrationCode.salesEnded => l.kytCtaSalesEnded,
    RegistrationCode.programStarted => l.kytCtaProgramStarted,
    _ => l.kytCtaClosed,
  };
}

/// Seans hücresindeki kısa neden.
String registrationCellText(BuildContext c, RegistrationCode code) {
  final l = c.l10n;
  return switch (code) {
    RegistrationCode.notYetOpen => l.kytCellNotYetOpen,
    RegistrationCode.salesEnded || RegistrationCode.programStarted => l.kytCellEnded,
    _ => l.kytCellClosed,
  };
}

/// Liste kartı rozeti (site `KayitDurumRozeti`): ileri tarihli açılış, dolu kontenjan, kapalı kayıt, antrenör seçer.
/// Açık ve yeri olan (ya da bekleme listesi açık) programda null.
String? registrationBadge(BuildContext c, RegistrationStatus? s) {
  if (s == null) return null;
  final l = c.l10n;
  final start = s.salesStart;
  return switch (s.code) {
    RegistrationCode.notYetOpen when start != null =>
      l.kytBadgeOpens(Fmt.pattern('d MMM HH:mm', Localizations.localeOf(c).toString()).format(start)),
    RegistrationCode.notYetOpen || RegistrationCode.salesEnded || RegistrationCode.programStarted || RegistrationCode.closed =>
      l.kytBadgeClosed,
    RegistrationCode.invited => l.kytBadgeInvited,
    RegistrationCode.open when s.occupancy == Occupancy.full => l.kytBadgeFull,
    _ => null,
  };
}

/// Sepet reddinin metni (422 `program.kayit_kapali` → koda göre); başka hata null.
String? registrationErrorText(BuildContext c, AppException? e) => switch (registrationCodeOf(e)) {
  null => null,
  final code => registrationReason(c, RegistrationStatus(code: code)),
};

/// Neden metni + açılış geri sayımı. Denemeler tükendiyse ([exhausted]) "sayfayı yenile" ve [onRefresh].
class RegistrationNotice extends StatelessWidget {
  const RegistrationNotice({
    super.key,
    required this.status,
    this.onOpened,
    this.exhausted = false,
    this.onRefresh,
    this.margin = const EdgeInsets.fromLTRB(20, 12, 20, 0),
  });

  final RegistrationStatus status;
  final VoidCallback? onOpened;
  final bool exhausted;
  final VoidCallback? onRefresh;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final text = registrationReason(context, status);
    if (text == null) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    final blocked = !status.canApply && !status.waitlistOnly;
    final (bg, fg) = status.code == RegistrationCode.notYetOpen
        ? (p.tealS, p.ink)
        : blocked
        ? (p.sf2, p.ink)
        : (p.yelS, p.warningText);
    final opensAt = status.opensAt;
    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppIcon(status.code == RegistrationCode.notYetOpen ? AppIcons.clock : AppIcons.info, size: 16, color: fg, strokeWidth: 2.6),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text, style: AppTypography.body(13, weight: FontWeight.w800, color: fg, height: 1.35)),
              ),
            ],
          ),
          if (status.code == RegistrationCode.notYetOpen && opensAt != null) ...[
            const SizedBox(height: 8),
            if (exhausted)
              Row(
                children: [
                  Expanded(child: Text(l.kytMaybeOpen, style: AppTypography.body(13, color: p.ink))),
                  if (onRefresh != null) AppButton.text(label: l.kytRefresh, onPressed: onRefresh, expand: false),
                ],
              )
            else
              Semantics(
                label: l.kytOpensIn,
                child: Row(
                  children: [
                    Expanded(child: Text(l.kytOpensIn, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut))),
                    RegistrationCountdown(deadline: opensAt, onFinished: onOpened),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Açılışa kalan süre: her adımda bitiş anından yeniden hesaplanır, adım bir sonraki tam saniyeye hizalanır,
/// ön plana dönünce hemen yenilenir. 1 günden az kalınca gün gizlenir; son 60 sn vurgulu (harekete dayanmaz).
class RegistrationCountdown extends StatefulWidget {
  const RegistrationCountdown({super.key, required this.deadline, this.onFinished, this.now, this.builder});

  final DateTime deadline;
  final VoidCallback? onFinished;

  /// Kalan süreyi kendi biçiminde çizer (ör. program sayfasındaki büyük kutular); yoksa tek satır metin.
  final Widget Function(BuildContext context, Duration left)? builder;

  /// Testler için saat kaynağı.
  final DateTime Function()? now;

  @override
  State<RegistrationCountdown> createState() => _RegistrationCountdownState();
}

class _RegistrationCountdownState extends State<RegistrationCountdown> with WidgetsBindingObserver {
  Timer? _timer;
  bool _fired = false;

  Duration get _left {
    final d = widget.deadline.difference(widget.now?.call() ?? DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  @override
  void didUpdateWidget(RegistrationCountdown old) {
    super.didUpdateWidget(old);
    if (old.deadline != widget.deadline) {
      _fired = false;
      _schedule();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _tick();
  }

  void _schedule() {
    _timer?.cancel();
    final ms = _left.inMilliseconds % 1000;
    _timer = Timer(Duration(milliseconds: ms == 0 ? 1000 : ms), _tick);
  }

  void _tick() {
    if (!mounted) return;
    setState(() {});
    if (_left == Duration.zero) {
      if (!_fired) {
        _fired = true;
        widget.onFinished?.call();
      }
      return;
    }
    _schedule();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final left = _left;
    if (widget.builder case final build?) return build(context, left);
    // Yukarı yuvarlanır: 0,4 sn kala "00:01" görünür, "00:00" yalnız sıfırda.
    final total = (left.inMilliseconds / 1000).ceil();
    final days = total ~/ 86400, h = total % 86400 ~/ 3600, m = total % 3600 ~/ 60, s = total % 60;
    final clock = '${_two(h)}:${_two(m)}:${_two(s)}';
    final text = days > 0 ? '${context.l10n.kytDays(days)} $clock' : clock;
    final urgent = total <= 60;
    return Text(text, style: AppTypography.number(urgent ? 18 : 16, color: urgent ? p.pinkT : p.ink));
  }
}
