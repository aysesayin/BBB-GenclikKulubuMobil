import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/home/home_items.dart';
import '../home_links.dart';
import 'home_icons.dart';

part 'story_rings/free_ring.dart';
part 'story_rings/lesson_ring.dart';
part 'story_rings/waitlist_ring.dart';
part 'story_rings/claim_ring.dart';

/// Hikâye kaynağının halka rengi (görülmemiş dilim); bilinmeyen tür → null (eski tek hikâye: marka gradyanı).
Color? storyKindColor(AppPalette p, String kind) => switch (kind) {
  'opportunity' => p.pink,
  'event' => p.grn,
  'news' => p.tealB,
  'announcement' => p.pur,
  'registration' => p.yel,
  'free' => _freeRingColor(p),
  'lesson' => _lessonRingColor(p),
  'waitlist' => _waitlistRingColor(p),
  'claim' => _claimRingColor(p),
  _ => null,
};

/// Halkanın pastel diski. Duyuru diski koyu temada da açık leylak (çizim koyu çizgili).
Color _disc(AppPalette p, HomeStory story) => switch (story.kind) {
  'opportunity' => p.tile6,
  'event' => p.tile5,
  'news' => p.tile4,
  'announcement' => AppPalette.light.purS,
  'registration' => AppPalette.light.yelS,
  'free' => _freeRingDisc(p),
  'lesson' => _lessonRingDisc(p),
  'waitlist' => _waitlistRingDisc(p),
  'claim' => _claimRingDisc(p),
  _ => toneColor(p, story.tone),
};

/// Kaynağa göre hikâye halkası (tasarım A, 15 Ara 2026): halka, hikâyedeki segment sayısı kadar dilime bölünür;
/// görülmemiş dilim kaynağın renginde, görülmüş dilim çizgi renginde. İçte pastel disk ve kaynağın renkli çizimi
/// (kupon, takvim, kayıt panosu, gazete, megafon); etkinlik takviminde en yakın etkinliğin günü yazar. Türü olmayan (eski) hikâye
/// tek dilimdir: görülmemişse marka gradyanı, diskte ton rengi ve çizgi ikon.
class HomeStoryRing extends StatelessWidget {
  const HomeStoryRing({super.key, required this.story, this.size = 80});

  final HomeStory story;

  /// Dış çap (tasarım 80; dar ekranda küçülür).
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final art = size * .5;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _SegmentsPainter(
          seen: [for (var i = 0; i < story.segments; i++) story.segmentSeen(i)],
          lit: storyKindColor(p, story.kind),
          gradient: p.storyRing,
          unlit: p.line,
        ),
        child: Padding(
          padding: EdgeInsets.all(size * 10 / 80),
          child: DecoratedBox(
            decoration: BoxDecoration(shape: BoxShape.circle, color: _disc(p, story)),
            child: Center(
              child:
                  storyKindArt(story.kind, day: story.badge, size: art) ??
                  AppIcon(HomeIcons.of(story.icon), size: size * 26 / 80, color: p.onTile, strokeWidth: 2),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kaynağın renkli çizimi (halkanın diski, hikâye sahnesindeki çıkartma): kupon, takvim ([day] yazılı), kayıt panosu,
/// gazete, megafon, tesis. Bilinmeyen tür → null.
Widget? storyKindArt(String kind, {String day = '', required double size}) => switch (kind) {
  'event' => _Calendar(day: day, size: size),
  final k when _art.containsKey(k) => SvgArt(_art[k]!, width: size, height: size),
  _ => null,
};

/// Takvim yaprağı; gün varsa gövdesine yazılır, yoksa gövdede gün noktaları çizilir.
class _Calendar extends StatelessWidget {
  const _Calendar({required this.day, required this.size});

  final String day;
  final double size;

  @override
  Widget build(BuildContext context) {
    final page = SvgArt(day.isEmpty ? _calendarDots : _calendar, width: size, height: size);
    if (day.isEmpty) return page;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        children: [
          page,
          Positioned(
            left: size * 9 / 40,
            right: size * 9 / 40,
            top: size * 16.5 / 40,
            height: size * 16 / 40,
            child: FittedBox(
              child: Text(
                day,
                textScaler: TextScaler.noScaling,
                style: AppTypography.display(size * 13 / 40, color: _ink, height: 1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _ink = Color(0xFF14121F);

/// Kaynak çizimleri (40×40, koyu çizgili, temadan bağımsız renkler; disk her temada pastel).
const _art = {
  'opportunity':
      '<svg viewBox="0 0 40 40"><g transform="rotate(-14 20 20)">'
      '<path d="M6 12h28v5a3 3 0 0 0 0 6v5H6v-5a3 3 0 0 0 0-6z" fill="#E0609A" stroke="#14121F" stroke-width="1.8" stroke-linejoin="round"/>'
      '<path d="M14 13v14" stroke="#14121F" stroke-width="1.4" stroke-dasharray="2 2"/>'
      '<circle cx="20.5" cy="17" r="2" fill="#FFFFFF" stroke="#14121F" stroke-width="1.2"/>'
      '<circle cx="27.5" cy="23" r="2" fill="#FFFFFF" stroke="#14121F" stroke-width="1.2"/>'
      '<path d="M28.5 15.5 19.5 24.5" stroke="#14121F" stroke-width="1.8" stroke-linecap="round"/></g></svg>',
  'news':
      '<svg viewBox="0 0 40 40">'
      '<path d="M9 8h20a2 2 0 0 1 2 2v20a3 3 0 0 0 3 3H11a3 3 0 0 1-3-3V9a1 1 0 0 1 1-1z" fill="#FFFFFF" stroke="#14121F" stroke-width="1.8" stroke-linejoin="round"/>'
      '<path d="M31 15h2a1 1 0 0 1 1 1v14a3 3 0 0 1-3 3" fill="#FFFFFF" stroke="#14121F" stroke-width="1.8" stroke-linejoin="round"/>'
      '<rect x="11.5" y="11.5" width="16" height="4" rx="1" fill="#2BB3C0"/>'
      '<rect x="11.5" y="18.5" width="7" height="7" rx="1.2" fill="#F5A800"/>'
      '<path d="M21 19.5h6.5M21 23h6.5M11.5 29h16" stroke="#14121F" stroke-width="1.5" stroke-linecap="round"/></svg>',
  'announcement':
      '<svg viewBox="0 0 40 40">'
      '<path d="M8 17v6a2 2 0 0 0 2 2h3l12 6V9l-12 6h-3a2 2 0 0 0-2 2z" fill="#6E0B75" stroke="#14121F" stroke-width="1.8" stroke-linejoin="round"/>'
      '<path d="M13 25l2 7h4l-2-7" fill="#FFFFFF" stroke="#14121F" stroke-width="1.6" stroke-linejoin="round"/>'
      '<path d="M29 16.5a5 5 0 0 1 0 7M32 13a9 9 0 0 1 0 14" stroke="#F5A800" stroke-width="2.2" stroke-linecap="round" fill="none"/></svg>',
  // Kayıt panosu: sarı mandal, yeşil onay.
  'registration':
      '<svg viewBox="0 0 40 40">'
      '<rect x="9" y="8" width="22" height="27" rx="3" fill="#FFFFFF" stroke="#14121F" stroke-width="1.8"/>'
      '<rect x="15" y="5.5" width="10" height="5.5" rx="1.8" fill="#F5A800" stroke="#14121F" stroke-width="1.6"/>'
      '<path d="M14 21.5l3.8 3.8 8-8.3" stroke="#8CC63F" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round" fill="none"/>'
      '<path d="M14 30.5h12" stroke="#14121F" stroke-width="1.5" stroke-linecap="round"/></svg>',
  'free': _freeRingArt,
  'lesson': _lessonRingArt,
  'waitlist': _waitlistRingArt,
  'claim': _claimRingArt,
};

const _calendarPage =
    '<rect x="7" y="9" width="26" height="25" rx="4" fill="#FFFFFF" stroke="#14121F" stroke-width="1.8"/>'
    '<path d="M7 13a4 4 0 0 1 4-4h18a4 4 0 0 1 4 4v3H7z" fill="#8CC63F" stroke="#14121F" stroke-width="1.8" stroke-linejoin="round"/>'
    '<path d="M13 6v6M27 6v6" stroke="#14121F" stroke-width="2" stroke-linecap="round"/>';

const _calendar = '<svg viewBox="0 0 40 40">$_calendarPage</svg>';

const _calendarDots =
    '<svg viewBox="0 0 40 40">$_calendarPage'
    '<path d="M12.5 22h3M18.5 22h3M24.5 22h3M12.5 28h3M18.5 28h3" stroke="#14121F" stroke-width="2.2" stroke-linecap="round"/></svg>';

/// Dilimli halka: tasarımda 80 px'te yarıçap 36, kalınlık 4,5, dilimler arası 12 px (yuvarlak uçlarla ~7,5 px görünür).
/// Tek dilim tam çember. Görülmemiş dilim [lit] (yoksa [gradient]), görülmüş dilim [unlit].
class _SegmentsPainter extends CustomPainter {
  _SegmentsPainter({required this.seen, required this.lit, required this.gradient, required this.unlit});

  final List<bool> seen;
  final Color? lit;
  final Gradient gradient;
  final Color unlit;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.shortestSide / 80;
    final stroke = 4.5 * k;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: 36 * k);
    Paint paintFor({required bool seen}) {
      // Görülmüş dilim yalnız renkle değil incelikle de ayrılır (WCAG 1.4.1): görülmemiş kalın ve renkli.
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = seen ? stroke * .45 : stroke
        ..strokeCap = StrokeCap.round;
      if (seen) return paint..color = unlit;
      return lit == null ? (paint..shader = gradient.createShader(rect)) : (paint..color = lit!);
    }

    final n = seen.length;
    if (n <= 1) {
      canvas.drawOval(rect, paintFor(seen: n == 1 && seen.first));
      return;
    }
    final slot = 2 * math.pi / n;
    final gap = 12 * k / (36 * k);
    for (var i = 0; i < n; i++) {
      canvas.drawArc(rect, -math.pi / 2 + gap / 2 + i * slot, slot - gap, false, paintFor(seen: seen[i]));
    }
  }

  @override
  bool shouldRepaint(_SegmentsPainter old) =>
      old.lit != lit || old.unlit != unlit || old.gradient != gradient || !_sameFlags(old.seen, seen);

  static bool _sameFlags(List<bool> a, List<bool> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
