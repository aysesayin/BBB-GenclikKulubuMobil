import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';

/// Holografik dijital kart: mor gradyan, blob'lar, BU'AN üçgeni ve cihaz
/// eğimine göre kayan parlama (sensors_plus). Sensör yoksa ya da "hareketi azalt"
/// açıksa tasarımdaki sabit eğimle (4°) çizilir.
class HoloCard extends StatefulWidget {
  const HoloCard({
    super.key,
    required this.name,
    required this.memberNo,
    this.userCode,
    this.levelLabel,
    this.staff = false,
    required this.semanticLabel,
    this.live = true,
    this.qrBadge = false,
  });

  final String name, memberNo, semanticLabel;

  /// Kullanıcı kodu, ekran biçiminde (`ABCD-EFGH`): adın altındaki satırda yazar. Yoksa orada üye no, o da yoksa satır
  /// gizlenir. Üyelik durumu ve katılış tarihi kart yüzünde yok (yalnız "Kart bilgileri"nde).
  final String? userCode;

  /// Seviye rozeti (BUAN): yalnız seviye adı (`GET buan/seviye`); yoksa gizlenir. Uzun ad rozette tek satırda kısalır
  /// (satırın en çok %40'ı), tam adı [semanticLabel] okur.
  final String? levelLabel;

  /// Belediye personeli: marka başlığının altında "Personel" etiketi (site `GenclikKarti.vue`). Çocuk oturumunda
  /// çağıran false verir; kurum kodu yazılmaz.
  final bool staff;

  /// Seviye rozetinin başlık satırındaki en büyük payı: uzun seviye adı (15+ seviye, panelden serbest ad) marka
  /// başlığını ve QR simgesini itmez, kısalır.
  static const levelMaxShare = .4;

  /// false → sensör dinlenmez (sekme gizli, misafir önizlemesi).
  final bool live;

  /// Sağ üst köşede (seviye rozetinin sağında) küçük QR simgesi: kartın arkasında QR olduğunu gösterir (kart zaten
  /// dokununca döner; simge ayrı bir düğme değildir). Misafir önizlemesinde yok.
  final bool qrBadge;

  @override
  State<HoloCard> createState() => _HoloCardState();
}

class _HoloCardState extends State<HoloCard> {
  static const _static = 4.0;
  StreamSubscription<AccelerometerEvent>? _sub;
  // Eğim (dx: yatay, dy: dikey) setState yerine burada: sensör örneği yalnız dönüşümü ve parlamayı yeniler.
  final _tilt = ValueNotifier<Offset>(const Offset(_static, 0));
  double? _baseY;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(HoloCard old) {
    super.didUpdateWidget(old);
    if (old.live != widget.live) _sync();
  }

  void _sync() {
    final want = widget.live && !context.reduceMotion;
    if (want && _sub == null) {
      try {
        _sub = accelerometerEventStream(
          samplingPeriod: const Duration(milliseconds: 50),
        ).listen(_onEvent, onError: (Object _) => _stop(), cancelOnError: true);
      } on Object {
        _stop();
      }
    } else if (!want) {
      _stop();
    }
  }

  void _stop() {
    _sub?.cancel();
    _sub = null;
    // Değer aynıysa ValueNotifier dinleyicileri uyarmaz (eski "değiştiyse" koşulu).
    if (mounted) _tilt.value = const Offset(_static, 0);
  }

  void _onEvent(AccelerometerEvent e) {
    _baseY ??= e.y;
    final ex = _tilt.value.dx, ey = _tilt.value.dy;
    final tx = (-e.x * 2).clamp(-12.0, 12.0);
    final ty = ((e.y - _baseY!) * 2).clamp(-12.0, 12.0);
    final nx = ex + (tx - ex) * .2, ny = ey + (ty - ey) * .2;
    if ((nx - ex).abs() < .05 && (ny - ey).abs() < .05) return;
    if (mounted) _tilt.value = Offset(nx, ny);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _tilt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    const deg = math.pi / 180;
    final white = p.paper;
    return Semantics(
      label: widget.semanticLabel,
      image: true,
      excludeSemantics: true,
      // Eğim değişince yalnız Transform yeniden kurulur; kart `child` olarak bir kez kurulur. RepaintBoundary: dönüşüm
      // değişince kart yeniden boyanmaz, katmanı yeniden kullanılır.
      child: ValueListenableBuilder<Offset>(
        valueListenable: _tilt,
        builder: (context, t, card) => Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 1 / 900)
            ..rotateX((t.dx * .4 + t.dy * .4) * deg)
            ..rotateY(-t.dx * deg),
          child: RepaintBoundary(child: card),
        ),
        child: AspectRatio(
          aspectRatio: 1 / .595,
          child: Container(
            decoration: BoxDecoration(
              gradient: p.buanGradient,
              borderRadius: BorderRadius.circular(26),
              boxShadow: [BoxShadow(color: p.buanShadow.withValues(alpha: .4), blurRadius: 36, offset: const Offset(0, 18))],
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                SvgArt(
                  '<svg viewBox="0 0 353 210" preserveAspectRatio="xMidYMid slice">'
                  '<path d="M250 -40c90 0 140 60 120 140s-90 100-160 80-80-90-50-150 0-70 90-70z" fill="${p.coinMark.hex}" fill-opacity=".45"/>'
                  '<path d="M-40 150c50-40 130-30 150 20s-40 90-100 80-100-60-50-100z" fill="${p.secondary.hex}" fill-opacity=".4"/>'
                  '<path d="M262 120 L310 148 L262 176 Z" fill="${p.coinMark.hex}" stroke="${p.coinMark.hex}" stroke-width="6" '
                  'stroke-linejoin="round" fill-opacity=".9" stroke-opacity=".9"/></svg>',
                  fit: BoxFit.cover,
                ),
                // Parlama eğimle kayar: yalnız bu kutu yeniden kurulur; kendi katmanında boyanır, SVG/yazılar yeniden boyanmaz.
                RepaintBoundary(
                  child: ValueListenableBuilder<Offset>(
                    valueListenable: _tilt,
                    builder: (context, t, _) {
                      final sheen = (110 + t.dx * 4) * deg;
                      final dir = Alignment(math.sin(sheen), -math.cos(sheen));
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: -dir,
                            end: dir,
                            colors: [
                              white.withValues(alpha: 0),
                              white.withValues(alpha: .28),
                              white.withValues(alpha: .12),
                              white.withValues(alpha: .2),
                              white.withValues(alpha: 0),
                            ],
                            stops: const [.3, .45, .52, .58, .72],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                // Kart oranı sabit: büyük yazıda (1.35 / Kolay Mod) yazılar karta sığmazsa kart yüzü orantılı küçülür.
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                  child: ShrinkToFit(
                    fillHeight: true,
                    alignment: AlignmentDirectional.centerStart,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Satır genişliği ShrinkToFit'ten gelir (sınırlı): rozetin en büyük genişliği ondan hesaplanır.
                        LayoutBuilder(
                          builder: (context, c) => Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    UnbrokenText(l.brandCity, style: AppTypography.script(20, color: p.secondary)),
                                    UnbrokenText(l.brandClub, style: AppTypography.display(18, height: .95, color: p.onBuan).copyWith(letterSpacing: .6)),
                                    if (widget.staff) const _StaffTag(),
                                  ],
                                ),
                              ),
                              if (widget.levelLabel case final level?)
                                ConstrainedBox(
                                  constraints: BoxConstraints(maxWidth: c.maxWidth * HoloCard.levelMaxShare),
                                  child: Transform.rotate(
                                    angle: 4 * deg,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: p.cta,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: p.onTile, width: 2),
                                      ),
                                      child: Text(
                                        level,
                                        maxLines: 1,
                                        softWrap: false,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.body(12, weight: FontWeight.w900, color: p.onCta),
                                      ),
                                    ),
                                  ),
                                ),
                              if (widget.qrBadge) ...[const SizedBox(width: 10), const _QrBadge()],
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                widget.name,
                                maxLines: 1,
                                style: AppTypography.display(26, height: 1, color: p.onBuan),
                              ),
                            ),
                            // Adın altında kullanıcı kodu; yoksa üye no (canlıda yok); ikisi de yoksa satır gizlenir.
                            if (widget.userCode case final code? when code.isNotEmpty)
                              _NumberLine(label: l.cardUserCodeLabel, value: code)
                            else if (widget.memberNo.isNotEmpty)
                              _NumberLine(label: l.cardMemberNoLabel, value: widget.memberNo),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Marka başlığının altındaki "Personel" etiketi: koyu zeminde açık yazı, küçük yuvarlak köşeli çip (site
/// `genclik-karti-personel`). Dar kartta tek satırda kısalır.
class _StaffTag extends StatelessWidget {
  const _StaffTag();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: p.onTile, borderRadius: BorderRadius.circular(8)),
      child: Text(
        context.l10n.cardStaffTag,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.body(11, weight: FontWeight.w900, color: p.paper, height: 1.25),
      ),
    );
  }
}

/// Sağ üst köşedeki küçük QR simgesi: buzlu cam kare içinde beyaz QR çizgisi.
class _QrBadge extends StatelessWidget {
  const _QrBadge();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: 34,
      height: 34,
      margin: const EdgeInsets.only(top: 2),
      decoration: BoxDecoration(
        color: p.onBuan.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.onBuan.withValues(alpha: .28)),
      ),
      alignment: Alignment.center,
      child: AppIcon(AppIcons.qr, size: 18, color: p.onBuan, strokeWidth: 2),
    );
  }
}

/// Adın altındaki numara: banka kartındaki gibi küçük, soluk etiket ("KULLANICI KODU") ve altında düzgün aralıklı,
/// sabit genişlikli rakamlarla kod ("K7M2-X9PA"). Büyük yazıda kartı taşırmaz, küçülür.
class _NumberLine extends StatelessWidget {
  const _NumberLine({required this.label, required this.value});

  final String label, value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Mor zeminde soluk ve 9 px etiket okunmuyordu: düz renk, 11 px (WCAG 1.4.3).
            Text(
              label,
              maxLines: 1,
              style: AppTypography.body(
                11,
                weight: FontWeight.w800,
                color: p.onBuan,
                height: 1.2,
              ).copyWith(letterSpacing: 1.4),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              style: AppTypography.number(
                13,
                weight: FontWeight.w700,
                color: p.onBuan,
                height: 1.1,
              ).copyWith(letterSpacing: 2.4),
            ),
          ],
        ),
      ),
    );
  }
}
