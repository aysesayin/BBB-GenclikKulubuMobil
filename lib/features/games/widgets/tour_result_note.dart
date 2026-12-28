import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/di/locator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/games/game.dart';
import '../../../data/models/games/tour_reward.dart';
import '../../../data/repositories/daily_tour_store.dart';
import '../../../l10n/l10n.dart';
import 'frame/game_gap_column.dart';
import 'frame/game_surface.dart';
import 'game_reward_note.dart';

/// Oyun sonu ekranında Günün Turu'nun durumu ve puanı (karar 17 Ara: puan tek tek oyunlardan değil turdan gelir).
/// `TourNextButton` bunu "Sıradaki" / "Tur tamam" düğmesinin üstüne koyar.
///
/// Yalnız oyun bugünün turundaysa ve bittiyse çizilir; yoksa yüksekliği 0 kalır. Kart: "Günün Turu: 2/3 doğru" ve adım
/// işaretleri (✓ doğru, ✗ kaçtı, boş halka: sırada), altında duruma göre:
/// - tur sürüyor, kayıp yok: "3 oyunun hepsi doğru biterse +15 BUAN." (bugünün hakkı duruyorsa);
/// - bu oyun (ya da önceki biri) kaçtı: bugün tur puanı yok, tur yine bitirilebilir;
/// - tur bitti ama hatasız değil: "Tur bitti. Bugün puan yok, yarın yeni tur.";
/// - kayıp yok ama bir adım tekrar (daha önceki bir günde çözülen içerik): "Bu bulmacayı daha önce çözmüştün: bugün tur
///   puanı yok." (kural yokken puan sözü olmadan; tekrar koruması, karar 17 Ara);
/// - tur hatasız bitti: günlük puan ("Tur puanın işleniyor…" → `GameRewardNote`), kazanıldıysa hafta bonusu hapı ve
///   hafta satırı ("Bu hafta 4/7 hatasız gün · 7/7 olursa +95 bonus"; Kolay Modda yok).
///
/// Günlük kural yoksa (panelde kapalı) yalnız başlık satırı: puan sözü yok. Oyunun kendi puan satırı
/// (`GameResultPanel.result`) ayrı durur; burada yalnız tur puanı yazılır.
///
/// Turu dinler: puan isteği arka planda bitince ([DailyTourController.claim]) kendiliğinden güncellenir; sonuç canlı
/// bölgeyle duyurulur. Tur DI'da kayıtlı değilse (oyun testleri) hiçbir şey çizmez.
class TourResultNote extends StatelessWidget {
  const TourResultNote({super.key, required this.gameId});

  final String gameId;

  @override
  Widget build(BuildContext context) {
    if (!sl.isRegistered<DailyTourController>()) return const SizedBox.shrink();
    final tour = sl<DailyTourController>();
    return ListenableBuilder(
      listenable: tour,
      builder: (context, _) {
        final today = tour.today;
        final step = today?.stepOf(gameId);
        if (today == null || step == null || !step.finished) return const SizedBox.shrink();
        return _TourEndCard(tour: tour, today: today, step: step);
      },
    );
  }
}

class _TourEndCard extends StatelessWidget {
  const _TourEndCard({required this.tour, required this.today, required this.step});

  final DailyTourController tour;
  final DailyTour today;

  /// Bu oyunun adımı (bitmiş).
  final TourStep step;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    // Kolay Modda hafta satırı yok (sağlayıcısız testte normal görünüm).
    final easy = Provider.of<UiPrefsController?>(context)?.easyMode ?? false;
    final rules = tour.rules;
    final daily = rules.daily;
    final total = today.steps.length;
    // Puan parçaları yalnız hatasız ve tekrarsız turda.
    final rewardable = today.rewardable;
    // Tek açıklama satırı; günlük kural yoksa puan sözü yok (tekrar yine söylenir: gün hatasız sayılmaz). Hedef yalnız
    // bugünün hakkı duruyorsa.
    final message = switch (daily) {
      _ when today.hasRepeat && !today.lost => _repeatMessage(l, ruled: daily != null),
      null => null,
      _ when rewardable => null,
      _ when today.complete => l.gameTourEndDoneMissed,
      _ when !step.success => l.gameTourEndLostThis,
      _ when today.lost => l.gameTourEndLostEarlier,
      TourRewardRule(available: true, :final amount) => l.gameTourEndGoal(total, Fmt.number(amount)),
      _ => null,
    };
    final claim = rewardable ? tour.claim : TourClaim.empty;
    return GameSurface(
      radius: AppRadii.md,
      padding: const EdgeInsets.all(14),
      // Yüksekliği 0 çıkan parça (ör. puan yanıtında gösterilecek bir şey yok) boşluğuyla düşer.
      child: GameGapColumn(
        spacing: 10,
        children: [
          _StatusRow(today: today),
          if (message != null) _Message(text: message),
          if (rewardable && daily != null) _dailyReward(l, claim.daily),
          if (rewardable) ?_weeklyReward(l, claim.weekly),
          if (rewardable && daily != null && !easy) _WeekLine(week: tour.week, bonus: rules.weekly),
        ],
      ),
    );
  }

  /// Tekrar açıklaması (kayıp yokken): bu oyun mu tekrardı, turdaki başka biri mi; kural varsa puan sözüyle ve tur
  /// sürüyorsa "yine bitirebilirsin", bittiyse "yarın yeni tur".
  String _repeatMessage(AppLocalizations l, {required bool ruled}) {
    if (!ruled) return step.repeat ? l.gameTourRepeatEndThisNoRule : l.gameTourRepeatEndEarlierNoRule;
    final which = step.repeat ? l.gameTourRepeatEndThis : l.gameTourRepeatEndEarlier;
    return '$which ${today.complete ? l.gameTourRepeatEndTomorrow : l.gameTourRepeatEndKeepGoing}';
  }

  /// Günlük tur puanı: istek sürüyor → "işleniyor…"; yanıt → `GameRewardNote` (hap / giriş / onay bekliyor). "Zaten
  /// alındı"nın oyun metni ("Bu oyunun puanını…") tura uymaz: turun kendi metni.
  Widget _dailyReward(AppLocalizations l, GameScoreResult? r) {
    if (r == null) return _Pending(text: l.gameTourEndProcessing);
    if (r.alreadyClaimed && r.awarded <= 0) return _InfoBox(text: l.gameTourEndAlreadyClaimed, icon: AppIcons.check);
    return GameRewardNote(result: r);
  }

  /// Hafta bonusu: kazanıldıysa hap, istenmesi gerekiyorsa "işleniyor…", onay bekliyorsa bilgi kutusu; yoksa null.
  /// "Giriş yap" günlük puanın notunda zaten yazar, tekrarlanmaz.
  Widget? _weeklyReward(AppLocalizations l, GameScoreResult? r) {
    if (r != null && r.awarded > 0) return _BonusPill(amount: r.awarded);
    if (r == null && tour.weeklyClaimDue) return _Pending(text: l.gameTourEndWeekProcessing);
    if (r != null && r.pending) return _InfoBox(text: l.gameTourEndWeekPending, icon: AppIcons.clock);
    return null;
  }
}

/// "Günün Turu: 2/3 doğru" ve adım işaretleri; ekran okuyucuya tek özet ("3 oyundan 2 tanesi doğru, 1 tanesi kaçtı").
class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.today});

  final DailyTour today;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final total = today.steps.length;
    final correct = today.correctCount;
    final lost = today.steps.where((s) => s.finished && !s.success).length;
    final left = total - today.doneCount;
    final label = [
      l.gameTourEndStatusLabel(correct, total),
      if (lost > 0) l.gameTourEndStatusLost(lost),
      if (left > 0) l.gameTourEndStatusLeft(left),
    ].join(', ');
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Row(
        children: [
          Expanded(
            child: Text(
              l.gameTourEndStatus(correct, total),
              style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink, height: 1.3),
            ),
          ),
          const SizedBox(width: 10),
          for (final (i, s) in today.steps.indexed) ...[if (i > 0) const SizedBox(width: 6), _StepMark(step: s)],
        ],
      ),
    );
  }
}

/// Adımın işareti: doğru ✓ (yeşil), kaçtı ✗ (kırmızı), sırada boş halka. Anlam renkle birlikte şekille de taşınır.
class _StepMark extends StatelessWidget {
  const _StepMark({required this.step});

  final TourStep step;

  static const size = 24.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (!step.finished) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: p.borderStrong, width: 1.5),
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: step.success ? p.success : p.error, shape: BoxShape.circle),
      child: AppIcon(step.success ? AppIcons.check : AppIcons.close, size: 13, color: p.sf, strokeWidth: 3),
    );
  }
}

/// Duruma göre tek açıklama (hedef, kaçtı, tur bitti).
class _Message extends StatelessWidget {
  const _Message({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: AppTypography.body(14, weight: FontWeight.w700, color: context.palette.mut, height: 1.4),
  );
}

/// "Tur puanın işleniyor…": hareketsiz saat ikonu ve metin; yanıt gelince yerini puan alır (canlı bölge).
class _Pending extends StatelessWidget {
  const _Pending({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          ExcludeSemantics(child: AppIcon(AppIcons.clock, size: 18, color: p.mut, strokeWidth: 2.3)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

/// `GameRewardNote`'un bilgi kutusuyla aynı görünüm, turun kendi metniyle.
class _InfoBox extends StatelessWidget {
  const _InfoBox({required this.text, required this.icon});

  final String text;
  final String icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(AppRadii.md)),
        child: Row(
          children: [
            ExcludeSemantics(child: AppIcon(icon, size: 20, color: p.mut, strokeWidth: 2.3)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut, height: 1.35),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "+95 BUAN hafta bonusu": günlük puan hapının (`GameRewardNote`) diliyle, bir boy küçük.
class _BonusPill extends StatelessWidget {
  const _BonusPill({required this.amount});

  final int amount;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      child: Center(
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 18, 8),
          decoration: BoxDecoration(
            color: p.purS,
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: Border.all(color: p.buanGlow),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ExcludeSemantics(child: BuanCoin(size: 28, ring: true)),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  context.l10n.gameTourEndBonus(Fmt.signed(amount)),
                  textAlign: TextAlign.center,
                  style: AppTypography.body(16, weight: FontWeight.w900, color: p.purT, height: 1.25),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Bu hafta 4/7 hatasız gün · 7/7 olursa +95 bonus". Bonus parçası yalnız hafta kuralı varken ve bonus hâlâ
/// yetişebilirken (kaçan gün yok, henüz kazanılmadı).
class _WeekLine extends StatelessWidget {
  const _WeekLine({required this.week, required this.bonus});

  final TourWeek week;
  final TourRewardRule? bonus;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    const days = TourWeek.bonusDays;
    final count = week.perfectCount;
    final amount = bonus == null || week.bonusEarned || !week.bonusReachable ? null : Fmt.number(bonus!.amount);
    final text = [l.gameTourEndWeek(count, days), if (amount != null) l.gameTourEndWeekBonus(days, amount)].join(' · ');
    final label = [l.gameTourEndWeekLabel(count, days), if (amount != null) l.gameTourEndWeekBonusLabel(days, amount)].join('. ');
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: AppIcon(AppIcons.calendar, size: 16, color: p.mut, strokeWidth: 2.3),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
