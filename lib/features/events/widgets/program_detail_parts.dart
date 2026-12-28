import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../../services/widgets/registration_notice.dart';
import 'events_icons.dart';

/// Program sayfasının parçaları (açık tema şablonu Ş1, sayaç G1, uyarı U1–U9, engel U5).

/// "Kayıt açık · Son gün 28 Ocak · 72 yer boş": kayıt durumunun tek satırı. [waitlist] → turuncu "bekleme listesi".
class ProgramStatusLine extends StatelessWidget {
  const ProgramStatusLine({super.key, this.deadline, this.spots, this.waitlist = false});

  final DateTime? deadline;
  final int? spots;
  final bool waitlist;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final loc = Localizations.localeOf(context).toString();
    final parts = [
      if (waitlist) l.pbWaitlist else l.pbOpen,
      if (deadline != null) l.pbDeadline(Fmt.pattern('d MMMM', loc).format(deadline!)),
      if (!waitlist && (spots ?? 0) > 0) l.pbSpots(spots!),
    ];
    final (dot, fg) = waitlist ? (p.warning, p.warningText) : (p.success, p.successText);
    return Semantics(
      container: true,
      label: parts.join(', '),
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsetsDirectional.only(top: 5, end: 8),
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          Expanded(
            child: Text(
              parts.join(' · '),
              style: AppTypography.body(14, weight: FontWeight.w900, color: fg, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

enum ProgramAlertTone { danger, success }

/// Belirgin uyarı: dolu renkli başlık (ikon + başlık), açık zeminde gövde, istenirse altında içerik. Kırmızı: "Kendi
/// adına başvuramazsın" (aile satırlarıyla); yeşil: "Elif eklendi".
class ProgramAlert extends StatelessWidget {
  const ProgramAlert({
    super.key,
    required this.title,
    required this.body,
    this.tone = ProgramAlertTone.danger,
    this.footer,
  });

  final String title, body;
  final ProgramAlertTone tone;

  /// Gövdenin altında (ör. aile satırları).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final danger = tone == ProgramAlertTone.danger;
    final (strong, soft) = danger ? (p.errorText, p.errorSoft) : (p.successText, p.successSoft);
    // Başlık zemini koyu tonda (açık temada koyu kırmızı / yeşil); üstündeki yazı yüzey rengi: açıkta beyaz,
    // koyu temada koyu (ton orada açık).
    final onStrong = p.sf;
    return Semantics(
      container: true,
      liveRegion: !danger,
      child: Container(
        decoration: BoxDecoration(
          color: soft,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: strong, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: strong,
              padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 14, 10),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(color: onStrong, shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: AppIcon(
                      danger ? EventIcons.alert : AppIcons.check,
                      size: 18,
                      color: strong,
                      strokeWidth: 2.8,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(title, style: AppTypography.display(17, color: onStrong, height: 1.2)),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    body,
                    style: AppTypography.body(14, weight: FontWeight.w800, color: strong, height: 1.4),
                  ),
                  if (footer != null) ...[const SizedBox(height: 12), footer!],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// G1 · Kayıtların açılmasına kalan süre: dolu turkuaz kart, dört kutu (gün / saat / dakika / saniye), açılış anı ve
/// "Açılışı takvime ekle". Sıfırda [onOpened]; denemeler tükendiyse ([exhausted]) "sayfayı yenile".
class RegistrationCountdownCard extends StatelessWidget {
  const RegistrationCountdownCard({
    super.key,
    required this.opensAt,
    this.onOpened,
    this.onCalendar,
    this.exhausted = false,
    this.onRefresh,
  });

  final DateTime opensAt;
  final VoidCallback? onOpened, onCalendar, onRefresh;
  final bool exhausted;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final loc = Localizations.localeOf(context).toString();
    final bg = p.teal, fg = p.sf;
    final when = Fmt.pattern('d MMMM EEEE, HH:mm', loc).format(opensAt.toLocal());
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadii.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIcon(AppIcons.clock, size: 18, color: fg, strokeWidth: 2.6),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.pbOpensInTitle,
                  style: AppTypography.body(13, weight: FontWeight.w900, color: fg).copyWith(letterSpacing: .8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (exhausted)
            Row(
              children: [
                Expanded(
                  child: Text(
                    l.kytMaybeOpen,
                    style: AppTypography.body(15, weight: FontWeight.w800, color: fg),
                  ),
                ),
                if (onRefresh != null)
                  AppButton(
                    label: l.kytRefresh,
                    onPressed: onRefresh,
                    variant: AppButtonVariant.outlineLine,
                    size: AppButtonSize.small,
                    expand: false,
                  ),
              ],
            )
          else
            RegistrationCountdown(
              deadline: opensAt,
              onFinished: onOpened,
              builder: (context, left) => _Boxes(left: left, fg: fg),
            ),
          const SizedBox(height: 12),
          Text(
            l.pbOpensAt(when),
            style: AppTypography.body(15, weight: FontWeight.w900, color: fg, height: 1.3),
          ),
          if (onCalendar != null) ...[
            const SizedBox(height: 14),
            _OnTealButton(
              label: l.pbAddOpeningToCalendar,
              icon: EventIcons.calendarPlus,
              fg: bg,
              bg: fg,
              onTap: onCalendar!,
            ),
          ],
        ],
      ),
    );
  }
}

class _Boxes extends StatelessWidget {
  const _Boxes({required this.left, required this.fg});

  final Duration left;
  final Color fg;

  static String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    // Yukarı yuvarlanır: 0,4 sn kala "01" görünür, "00" yalnız sıfırda.
    final total = (left.inMilliseconds / 1000).ceil();
    final d = total ~/ 86400, h = total % 86400 ~/ 3600, m = total % 3600 ~/ 60, s = total % 60;
    final cells = [(d, l.pbDays), (h, l.pbHours), (m, l.pbMinutes), (s, l.pbSeconds)];
    return Semantics(
      label: l.pbCountdownSemantics(d, h, m),
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < cells.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              // Açık örtü turkuaz zemini açıp küçük birim yazısının karşıtlığını düşürüyordu: kutu yalnız çerçeveyle
              // ayrılır, yazı doğrudan turkuaz üstünde (WCAG 1.4.3).
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: fg.withValues(alpha: .5), width: 1.5),
                ),
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(_two(cells[i].$1), style: AppTypography.display(32, color: fg, height: 1)),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        cells[i].$2,
                        style: AppTypography.body(11, weight: FontWeight.w900, color: fg),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Dolu turkuaz zeminde ters renkli düğme.
class _OnTealButton extends StatelessWidget {
  const _OnTealButton({
    required this.label,
    required this.icon,
    required this.fg,
    required this.bg,
    required this.onTap,
  });

  final String label, icon;
  final Color fg, bg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    borderRadius: BorderRadius.circular(24),
    semanticLabel: label,
    child: Container(
      height: 48,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(24)),
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 18, color: fg, strokeWidth: 2.4),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.buttonL.copyWith(color: fg, fontSize: 15),
            ),
          ),
        ],
      ),
    ),
  );
}

/// U5 · Başvurulamayan programda neden ve sonraki adım: solda renkli şerit, ikon, büyük harf etiket, başlık, açıklama.
class ProgramBlockCard extends StatelessWidget {
  const ProgramBlockCard({
    super.key,
    required this.tag,
    required this.title,
    this.body,
    required this.color,
    this.icon = AppIcons.lock,
    this.action,
  });

  final String tag, title;
  final String? body;
  final Color color;
  final String icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      child: Container(
        decoration: BoxDecoration(
          color: p.sf,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.line, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 6, color: color),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(color: color.withValues(alpha: .14), shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: AppIcon(icon, size: 20, color: color, strokeWidth: 2.4),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tag,
                              style: AppTypography.body(
                                12,
                                weight: FontWeight.w900,
                                color: color,
                              ).copyWith(letterSpacing: .6),
                            ),
                            const SizedBox(height: 2),
                            Semantics(
                              header: true,
                              child: Text(
                                title,
                                style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink, height: 1.3),
                              ),
                            ),
                            if (body != null && body!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                body!,
                                style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.4),
                              ),
                            ],
                            if (action != null) ...[const SizedBox(height: 10), action!],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Ayrıntılar" altındaki açılır satır: başlığa dokununca içerik açılır / kapanır.
class DetailFold extends StatefulWidget {
  const DetailFold({super.key, required this.title, required this.child, this.initiallyOpen = false});

  final String title;
  final Widget child;
  final bool initiallyOpen;

  @override
  State<DetailFold> createState() => _DetailFoldState();
}

class _DetailFoldState extends State<DetailFold> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final br = BorderRadius.circular(16);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: p.sf,
        borderRadius: br,
        border: Border.all(color: p.line, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Pressable(
            onTap: () => setState(() => _open = !_open),
            borderRadius: br,
            haptic: PressHaptic.selection,
            child: Semantics(
              button: true,
              expanded: _open,
              label: widget.title,
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 14, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                      ),
                    ),
                    AnimatedRotation(
                      turns: _open ? .25 : 0,
                      duration: AppDurations.chip,
                      child: AppIcon(AppIcons.chevronRight, size: 18, color: p.mut, strokeWidth: 2.4),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: AppDurations.chip,
            alignment: Alignment.topCenter,
            child: _open
                ? Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: widget.child)
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
