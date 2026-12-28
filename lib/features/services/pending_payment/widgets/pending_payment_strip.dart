import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_icon.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../../core/widgets/pressable.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/pending_payments_view_model.dart';

/// Banka kartı çizimi (şerit ve ayrıntı penceresi).
const pendingPayCardIcon = 'M4.5 5h15A2.5 2.5 0 0 1 22 7.5v9a2.5 2.5 0 0 1-2.5 2.5h-15A2.5 2.5 0 0 1 2 16.5v-9A2.5 2.5 0 0 1 4.5 5zM2 10h20M6 15h4';

/// Onay işaretli pano çizimi: yer teklifi (web şeridindeki `clipboard`).
const pendingOfferIcon =
    'M9 3.5h6a1 1 0 0 1 1 1V6a1 1 0 0 1-1 1H9a1 1 0 0 1-1-1V4.5a1 1 0 0 1 1-1zM8 5H6.5A1.5 1.5 0 0 0 5 6.5v13A1.5 1.5 0 0 0 6.5 21h11a1.5 1.5 0 0 0 1.5-1.5v-13A1.5 1.5 0 0 0 17.5 5H16M9 14l2 2 4-4';

/// Kalan süre: ödemede saniyeli sayaç (`12:34`), teklifte saat/dakika (`5 sa 12 dk`; son yanıt saatler sonra olabilir).
String pendingTimeLeft(AppLocalizations l, PendingTask task, Duration left) {
  if (task.isPayment) return formatPendingCountdown(left);
  final minutes = (left.inSeconds / 60).ceil().clamp(1, 1 << 30);
  return minutes >= 60 ? l.pendOfferHours(minutes ~/ 60, minutes % 60) : l.pendOfferMinutes(minutes);
}

/// Süreli işler şeridi (tasarım A, 16 Ara 2026): ekranın en üstünde, durum çubuğunun altına kadar uzanır.
/// Solda ikon, ortada "ÖDEME BEKLİYOR · 12:34 kaldı" ve başvurunun adı, sağda "Öde"; alt kenarda kalan süre çizgisi.
/// Ödemede son 2 dakikada kırmızıya döner. Yer teklifinde "YER AÇILDI · 5 sa 12 dk kaldı" ve "Yanıtla" (Başvurularım,
/// teklif kartı orada). Birden çok işte "2 ÖDEME BEKLİYOR" / "2 SÜRELİ İŞİN VAR", "… ve 1 başvuru daha" ve "Gör".
/// Kapatma yok. Süre ödemeye ayrılan yerin sunucudaki süresidir (WCAG 2.2.1 istisnası); son 2 dakikaya girince
/// "Süre doluyor" etikette yazar ve ekran okuyucuya bir kez söylenir (4.1.3).
class PendingPaymentStrip extends StatefulWidget {
  const PendingPaymentStrip({super.key, required this.vm, required this.onPay, required this.onOpen, required this.onList});

  final PendingPaymentsViewModel vm;

  /// Tek ödeme: "Öde".
  final VoidCallback onPay;

  /// Tek ödeme: şeride dokunma → ayrıntı penceresi.
  final VoidCallback onOpen;

  /// Yer teklifi ya da birden çok iş: şerit ve düğme → Başvurularım.
  final VoidCallback onList;

  @override
  State<PendingPaymentStrip> createState() => _PendingPaymentStripState();
}

class _PendingPaymentStripState extends State<PendingPaymentStrip> {
  /// Acil uyarısı söylenmiş iş: aynı iş için ikinci kez söylenmez.
  String? _urgentKey;

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final task = vm.first;
    if (task == null) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    final many = vm.count > 1;
    final payment = task.isPayment && !many;
    final urgent = vm.isUrgent(task);
    final left = vm.remaining(task);
    final bg = urgent ? p.errorSoft : p.warningSoft;
    final fg = urgent ? p.errorText : p.warningText;
    final accent = urgent ? p.error : p.warning;
    final tile = Color.alphaBlend(accent.withValues(alpha: .22), bg);
    final minutes = (left.inSeconds / 60).ceil().clamp(1, 1 << 30);
    final time = pendingTimeLeft(l, task, left);
    final label = switch (task) {
      _ when many => vm.onlyPayments ? l.pendPayLabelMany(vm.count) : l.pendTaskLabelMany(vm.count),
      PendingTask(isPayment: true) => urgent ? l.pendPayLabelUrgent : l.pendPayLabel,
      _ => l.pendOfferLabel,
    };
    final title = many ? l.pendPayMore(task.title, vm.count - 1) : task.title;
    final base = switch (task) {
      _ when many => vm.onlyPayments ? l.pendPayA11yMany(vm.count, minutes) : l.pendTaskA11yMany(vm.count, time),
      PendingTask(isPayment: true) => l.pendPayA11y(task.title, minutes),
      _ => l.pendOfferA11y(task.title, time),
    };
    // Kırmızı uyarı yalnız renkle değil, etikette de (WCAG 1.4.1); acile girince bir kez duyurulur.
    final semantics = urgent ? '${l.a11yServicesPendingUrgent} $base' : base;
    if (!urgent) {
      _urgentKey = null;
    } else if (_urgentKey != task.key) {
      _urgentKey = task.key;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.announce(semantics);
      });
    }

    return Material(
      color: bg,
      // Klavye / anahtarla da odaklanır ve Enter ile açılır (WCAG 2.1.1); "Öde" düğmesi kendi düğümünde kalır.
      child: Pressable(
        onTap: payment ? widget.onOpen : widget.onList,
        scale: PressScale.none,
        semanticLabel: semantics,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(16, MediaQuery.paddingOf(context).top + 8, 12, 8),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: tile, borderRadius: BorderRadius.circular(11)),
                      alignment: Alignment.center,
                      child: switch (task) {
                        _ when many => Text('${vm.count}', style: AppTypography.display(18, color: fg)),
                        PendingTask(isPayment: true) => AppIcon(urgent ? AppIcons.clock : pendingPayCardIcon, size: 19, color: fg),
                        _ => AppIcon(pendingOfferIcon, size: 19, color: fg),
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: label, style: const TextStyle(letterSpacing: .66)),
                                const TextSpan(text: '  ·  '),
                                TextSpan(
                                  text: l.pendPayLeft(time),
                                  style: AppTypography.number(12, color: fg),
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.body(11, weight: FontWeight.w800, color: fg),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 72),
                    child: AppButton(
                      label: many ? l.pendPayView : (payment ? l.pendPayPay : l.pendOfferReply),
                      size: AppButtonSize.small,
                      expand: false,
                      busy: payment && vm.isPaying(task.application!.id),
                      onPressed: payment ? widget.onPay : widget.onList,
                    ),
                  ),
                ],
              ),
            ),
            _TimeLine(value: vm.progress(task), color: accent, track: fg.withValues(alpha: .16)),
          ],
        ),
      ),
    );
  }
}

/// Alt kenardaki kalan süre çizgisi (3 px).
class _TimeLine extends StatelessWidget {
  const _TimeLine({required this.value, required this.color, required this.track});

  final double value;
  final Color color, track;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 3,
    width: double.infinity,
    child: ColoredBox(
      color: track,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: FractionallySizedBox(widthFactor: value, heightFactor: 1, child: ColoredBox(color: color)),
      ),
    ),
  );
}
