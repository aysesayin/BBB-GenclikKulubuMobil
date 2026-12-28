import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/cached_qr.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/application.dart';
import '../../../../l10n/l10n.dart';
import '../../pending_payment/view_model/pending_payments_view_model.dart' show formatPendingCountdown;
import '../../widgets/escort_badge.dart';
import '../../widgets/svc_format.dart';

/// Durum rozeti: renk + ikon + metin (yalnız renge dayanmaz).
/// Ödeme bekleyen kayıtta kalan süre üstteki ödeme şeridiyle aynı saniyeli sayaçtır ("Ödeme bekliyor · 4:12 kaldı"):
/// sunucunun ayırdığı süre dakikalar mertebesinde (sepet rezervi 5 dk), saate yuvarlanınca "1 sa" yazıyordu.
class ApplicationStatusBadge extends StatefulWidget {
  const ApplicationStatusBadge({super.key, required this.app, this.now = DateTime.now});

  final Application app;
  final DateTime Function() now;

  @override
  State<ApplicationStatusBadge> createState() => _ApplicationStatusBadgeState();
}

class _ApplicationStatusBadgeState extends State<ApplicationStatusBadge> {
  Timer? _ticker;

  /// Ödeme son anına kalan süre; ödeme beklemiyorsa ya da son an yoksa null.
  Duration? get _left {
    final due = widget.app.paymentDueAt;
    if (widget.app.status != ApplicationStatus.pendingPayment || due == null) return null;
    final d = due.difference(widget.now());
    return d.isNegative ? Duration.zero : d;
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(ApplicationStatusBadge old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Süre akarken saniyede bir çizilir; sıfırda (ya da ödeme beklemiyorsa) durur.
  void _sync() {
    final ticking = (_left ?? Duration.zero) > Duration.zero;
    if (ticking && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {});
        if ((_left ?? Duration.zero) == Duration.zero) _stop();
      });
    } else if (!ticking) {
      _stop();
    }
  }

  void _stop() {
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final app = widget.app;
    final left = _left;
    final (Color bg, Color fg, String icon, String text) = switch (app.status) {
      ApplicationStatus.approved => (p.grnS, p.grnT, AppIcons.check, app.paid ? l.svcStatusApprovedPaid : l.svcStatusApproved),
      ApplicationStatus.accepted => (p.grnS, p.grnT, AppIcons.check, l.svcStatusAccepted),
      ApplicationStatus.pendingPayment => (
          p.yelS,
          p.warningText,
          AppIcons.clock,
          left == null || left == Duration.zero ? l.svcStatusPendingPaymentNoTime : l.svcStatusPendingPayment(formatPendingCountdown(left)),
        ),
      ApplicationStatus.waitlist => (p.yelS, p.warningText, AppIcons.clock, l.svcStatusWaitlist),
      ApplicationStatus.documentReview => (p.yelS, p.warningText, AppIcons.clock, l.kyiStatusDocumentReview),
      ApplicationStatus.attended => (
          p.sf2,
          p.mut,
          AppIcons.check,
          (app.earnedBuan ?? 0) > 0 ? l.svcStatusAttendedBuan(Fmt.number(app.earnedBuan!)) : l.svcStatusAttended,
        ),
      ApplicationStatus.left => (p.sf2, p.mut, AppIcons.close, l.basvuruStatusLeft),
      ApplicationStatus.paymentIncomplete => (p.yelS, p.warningText, AppIcons.info, l.basvuruStatusIncomplete),
      ApplicationStatus.cancelled => (p.pinkS, p.pinkT, AppIcons.close, app.medicalMakeUp ? l.svcStatusCancelledMakeUp : l.svcStatusCancelled),
      ApplicationStatus.rejected => (p.pinkS, p.pinkT, AppIcons.close, l.svcStatusRejected),
      ApplicationStatus.unknown => (p.sf2, p.mut, AppIcons.info, l.svcStatusUnknown),
    };
    // En az 24 px; büyük yazıda hap uzar, metin kırpılmaz (WCAG 1.4.4).
    return Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 12, color: fg, strokeWidth: 3),
          const SizedBox(width: 4),
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(11, weight: FontWeight.w900, color: fg))),
        ],
      ),
    );
  }
}

/// Kota / indirim / kupon notu kutusu.
class ApplicationNote extends StatelessWidget {
  const ApplicationNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(14)),
      child: Text(text, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
    );
  }
}

/// Turnike QR bileti (kesikli çerçeve).
class ApplicationTicketView extends StatelessWidget {
  const ApplicationTicketView({super.key, required this.ticket});

  final ApplicationTicket ticket;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: CustomPaint(
        painter: _DashedBorder(color: p.line, radius: 18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Semantics(
                image: true,
                label: l.svcTicketSemantics(ticket.code),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: p.paper, borderRadius: BorderRadius.circular(12)),
                  child: CachedQr(data: ticket.qrToken, size: 96),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UnbrokenText(l.svcTicketHint, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
                    const SizedBox(height: 4),
                    Text(ticket.code.split('').join(' '), style: AppTypography.display(24, color: p.ink).copyWith(letterSpacing: 2)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  _DashedBorder({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 10) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}

/// Alt satır (tesis · tarih · saat · grup); çocuk adına kayıtta sonuna "Çocuk".
String applicationSubtitle(AppLocalizations l, Application a) =>
    [a.subtitle, if (a.forChild && a.childId != null) l.aplForChild].where((s) => s.isNotEmpty).join(' · ');

/// Kart başlığı: ikon karosu + başlık + alt satır + durum.
class ApplicationHeader extends StatelessWidget {
  const ApplicationHeader({super.key, required this.app, required this.icon, this.now = DateTime.now});

  final Application app;
  final String icon;

  /// Ödeme sayacının saati (testte sabit saat).
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon: icon, color: SvcFmt.tile(p, app.tile), size: 48, radius: 16, iconSize: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(app.title, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
                const SizedBox(height: 3),
                if (applicationSubtitle(context.l10n, app) case final s when s.isNotEmpty) Text(s, style: AppTypography.body(12, color: p.mut)),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ApplicationStatusBadge(app: app, now: now),
                    if (app.escort != Escort.none) EscortBadge(escort: app.escort),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
