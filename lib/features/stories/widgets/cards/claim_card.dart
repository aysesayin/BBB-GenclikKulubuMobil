part of '../story_art.dart';

/// Kuponların zemini: koyu kırmızıdan şeftaliye (fırsatın pembesinden sıcak, aciliyet tonu).
const _Look _claimLook = (colors: [Color(0xFF6B1410), Color(0xFFB8361F), Color(0xFFEE7A45)], accent: Color(0xFFFFC9A8));

/// Yakalanmış, henüz kullanılmamış ve süresi yaklaşan kodun kartı. Fırsat kartı ailesinden: solda iş ortağının logosu
/// ve adı, "Henüz kullanmadın", büyük indirim; sağda kullanım koçanı (kasada QR / indirim kodu), kesik çizgi ve çentik.
/// Altta koparılır gibi aciliyet şeridi: saat ikonu, kalan süre ("Bugün bitiyor", "Yarın bitiyor", "Son 3 gün") ve
/// bitiş saati (bugün, yarın) ya da günü. Bugün ve yarın biten kodun şeridi daha koyu kırmızı.
class _ClaimCard extends StatelessWidget {
  const _ClaimCard({required this.slide});

  final StorySlide slide;

  static const size = Size(340, 226);
  static const _stub = 96.0;
  static const _band = 56.0;
  static const _hot = Color(0xFFC42B1C);
  static const _warm = Color(0xFFE2531E);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final lang = _lang(context);
    final qr = slide.usage == 'qr';
    final ends = slide.endsAt?.toLocal();
    final days = slide.count;
    final when = ends == null ? '' : (days <= 1 ? Fmt.time(ends, lang) : Fmt.dayMonth(ends, lang));
    return PhysicalShape(
      clipper: const _ClaimShape(stub: 340 - _stub, tear: 226 - _band),
      color: _paper,
      elevation: 18,
      shadowColor: _shadow,
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(18, 18, 14, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _Logo(text: slide.logo, brand: slide.label, url: slide.logoUrl),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (slide.label.isNotEmpty)
                                    Text(
                                      slide.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.body(16, weight: FontWeight.w900, color: _ink, height: 1.2),
                                    ),
                                  Text(
                                    l.storyClaimUnused,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.body(
                                      12.5,
                                      weight: FontWeight.w700,
                                      color: _muted,
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        if (slide.stamp.isNotEmpty)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              slide.stamp,
                              maxLines: 1,
                              style: AppTypography.display(54, color: _Voucher._berry, height: 1),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // Kullanım koçanı (fırsat kartındaki gibi).
                Container(
                  width: _stub,
                  color: _Voucher._berry,
                  child: CustomPaint(
                    painter: const _Perforation(color: Color(0x59FFFFFF)),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(color: _paper, shape: BoxShape.circle),
                            child: AppIcon(
                              qr ? AppIcons.qr : AppIcons.tag,
                              size: 24,
                              color: _Voucher._berry,
                              strokeWidth: 2.1,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              qr ? l.oppTypeQr : l.oppTypeCode,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.body(12.5, weight: FontWeight.w800, color: _paper, height: 1.2),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Aciliyet şeridi.
          Container(
            height: _band,
            color: days <= 1 ? _hot : _warm,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                const AppIcon(AppIcons.clock, size: 20, color: _paper, strokeWidth: 2.4),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ends == null ? l.storyTagClaim : l.storyClaimLeft(days),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(18, weight: FontWeight.w900, color: _paper, height: 1.2),
                  ),
                ),
                if (when.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      when,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: AppTypography.body(
                        14,
                        weight: FontWeight.w800,
                        color: const Color(0xDEFFFFFF),
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Kuponun silüeti: yuvarlak köşeli kart; koçan çizgisinin ([stub]) üstünde yarım daire çentik, aciliyet şeridinin
/// başladığı yerde ([tear]) iki yanda koparma çentiği.
class _ClaimShape extends CustomClipper<Path> {
  const _ClaimShape({required this.stub, required this.tear});

  final double stub, tear;

  @override
  Path getClip(Size size) => Path.combine(
    PathOperation.difference,
    Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(18))),
    Path()
      ..addOval(Rect.fromCircle(center: Offset(stub, 0), radius: 11))
      ..addOval(Rect.fromCircle(center: Offset(0, tear), radius: 9))
      ..addOval(Rect.fromCircle(center: Offset(size.width, tear), radius: 9)),
  );

  @override
  bool shouldReclip(_ClaimShape oldClipper) => oldClipper.stub != stub || oldClipper.tear != tear;
}
