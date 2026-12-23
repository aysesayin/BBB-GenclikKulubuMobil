import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/payment.dart';
import '../../../../l10n/l10n.dart';

/// Red nedeninin vatandaş metni (sitenin `hata.odeme.red_*` metinleri). Ham banka kodu / iletisi gösterilmez.
String rejectionMessageFor(AppLocalizations l, PaymentRejection r) => switch (r) {
  PaymentRejection.cancelled => l.svcPayRejectCancelled,
  PaymentRejection.cardNot3dEnrolled => l.svcPayRejectNot3d,
  PaymentRejection.notVerified => l.svcPayRejectNotVerified,
  PaymentRejection.bankDeclined => l.svcPayRejectBank,
  PaymentRejection.connection => l.svcPayRejectConnection,
  PaymentRejection.notCompleted => l.svcPayRejectIncomplete,
  PaymentRejection.other => l.svcPayRejectOther,
};

/// Banka reddinden sonra yerin tutulduğu son an ve kalan süre (sitenin `OdemeSuresi`'i). Süre redle uzamaz. Sayaç
/// saniyede bir değişir ama ekran okuyucuya duyurulmaz (son an metinde yazılı); sıfırlanınca [onExpired] bir kez.
class HoldCountdown extends StatefulWidget {
  const HoldCountdown({super.key, required this.until, required this.left, required this.onExpired, this.color});

  final DateTime until;

  /// Kalan süre (görünüm modelinin saatiyle).
  final Duration Function() left;
  final VoidCallback onExpired;
  final Color? color;

  /// "14:05"; bir saatten uzun sürede (yedekten asile geçen kayıt) "23:14:05".
  static String format(Duration d) {
    final s = d.inSeconds < 0 ? 0 : d.inSeconds;
    String two(int v) => v.toString().padLeft(2, '0');
    final h = s ~/ 3600, m = s % 3600 ~/ 60, sec = s % 60;
    return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
  }

  @override
  State<HoldCountdown> createState() => _HoldCountdownState();
}

class _HoldCountdownState extends State<HoldCountdown> {
  Timer? _timer;
  bool _expired = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _tick());
  }

  void _tick() {
    if (!mounted || _expired) return;
    if (widget.left() <= Duration.zero) {
      _expired = true;
      _timer?.cancel();
      widget.onExpired();
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final color = widget.color ?? context.palette.ink;
    final locale = Localizations.localeOf(context).toString();
    final style = AppTypography.body(13, weight: FontWeight.w800, color: color, height: 1.35);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.svcPayHoldUntil(Fmt.dayMonth(widget.until, locale), Fmt.time(widget.until, locale)), style: style),
        const SizedBox(height: 2),
        ExcludeSemantics(
          child: Text(
            l.svcPayHoldLeft(HoldCountdown.format(widget.left())),
            style: style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
      ],
    );
  }
}

/// Banka reddi, yer hâlâ tutuluyor ([PaymentStatus.pending] + `yenidenDenenebilir`): neden, son an + kalan süre ve
/// "Başka kartla dene". Süresiz kayıtta ([holdUntil] null) sayaç yok.
class PaymentRejectedPanel extends StatelessWidget {
  const PaymentRejectedPanel({
    super.key,
    required this.rejection,
    required this.holdUntil,
    required this.left,
    required this.onRetry,
    required this.onExpired,
  });

  final PaymentRejection rejection;
  final DateTime? holdUntil;
  final Duration Function() left;
  final VoidCallback onRetry, onExpired;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final until = holdUntil;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: p.pinkS, borderRadius: BorderRadius.circular(22)),
          child: Semantics(
            liveRegion: true,
            container: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(l.svcPayRejectedTitle, style: AppTypography.display(22, color: p.pinkT))),
                const SizedBox(height: 8),
                Text(rejectionMessageFor(l, rejection), style: AppTypography.body(15, weight: FontWeight.w700, color: p.pinkT, height: 1.4)),
                if (until != null) ...[
                  const SizedBox(height: 10),
                  HoldCountdown(until: until, left: left, onExpired: onExpired, color: p.pinkT),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        AppButton(label: l.svcPayRetryOtherCard, onPressed: onRetry),
      ],
    );
  }
}
