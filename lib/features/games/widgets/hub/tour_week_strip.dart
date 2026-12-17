import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/tour_reward.dart';
import '../../../../l10n/l10n.dart';
import 'tour_step_row.dart' show TourRepeatTag;

/// Hafta bonusu satırının durumu (karar 17 Ara: pazartesi–pazar 7 günün hepsi hatasızsa bonus).
enum TourBonusStatus {
  /// Kural yok (tutar yazılmaz) ya da sonuç puansız.
  none,

  /// Kalan günler hatasız geçerse bonus gelir: "7/7 olursa +95 BUAN bonus".
  reachable,

  /// Bir gün kaçtı: bu hafta bonus yok.
  missed,

  /// Eşik tuttu, sonuç henüz gelmedi.
  processing,

  /// Kazanıldı.
  won,

  /// Misafir: bonus için giriş gerekir.
  signIn,

  /// Bu haftanın bonusu alındı.
  claimed,

  /// Panel onayından sonra yüklenecek.
  pending;

  /// Sonuç varsa o söyler; yoksa kural ve haftanın durumu.
  static TourBonusStatus of({required TourWeek week, TourRewardRule? rule, GameScoreResult? result}) {
    if (result != null) {
      if (result.awarded > 0) return won;
      if (result.signInRequired) return signIn;
      if (result.pending) return pending;
      if (result.alreadyClaimed) return claimed;
      return none;
    }
    if (rule == null) return none;
    if (!rule.available) return claimed;
    if (week.bonusEarned) return processing;
    if (week.bonusReachable) return reachable;
    return missed;
  }
}

/// Günün Turu kartının hafta şeridi: pazartesiden pazara 7 gün (hatasız ✓, kaçan ✗, tekrarlı gün sarı döngü oku, bugün
/// halka, oynanmayan nokta, gelmeyen soluk), altında "Bu hafta 3/7 hatasız gün" ve hafta bonusu satırı. Kural yoksa şerit yine görünür, yalnız
/// tutar yazmaz. Ekran okuyucu şeridi tek özet olarak okur (renk tek başına bilgi taşımaz). Kolay Modda coin yok.
class TourWeekStrip extends StatelessWidget {
  const TourWeekStrip({super.key, required this.week, this.rule, this.result});

  final TourWeek week;

  /// Haftalık kural (`rules.weekly`).
  final TourRewardRule? rule;

  /// Bugünün haftalık sonucu (`claim.weekly`).
  final GameScoreResult? result;

  /// Ekran okuyucu özeti: sayı, oynanan günler (gelmeyenler söylenmez) ve bonus satırı.
  static String semanticsOf(AppLocalizations l, TourWeek week, String? bonus) {
    final days = [
      for (final d in week.days)
        if (d.state != TourDayState.future)
          (d.isToday ? l.gameTourRewardDayToday : l.gameTourRewardDay)(Fmt.pattern('EEEE', l.localeName).format(d.date), _stateText(l, d.state)),
    ];
    return [l.gameTourRewardWeekCount(week.perfectCount, TourWeek.bonusDays), if (days.isNotEmpty) days.join(', '), ?bonus].join('. ');
  }

  static String _stateText(AppLocalizations l, TourDayState s) => switch (s) {
    TourDayState.perfect => l.gameTourRewardDayPerfect,
    TourDayState.missed => l.gameTourRewardDayMissed,
    TourDayState.repeat => l.gameTourRepeatDay,
    TourDayState.open => l.gameTourRewardDayOpen,
    TourDayState.empty || TourDayState.future => l.gameTourRewardDayEmpty,
  };

  /// Bonus satırının metni; gösterilecek bir şey yoksa null.
  static String? bonusText(AppLocalizations l, TourBonusStatus status, {required int amount}) {
    final a = Fmt.number(amount);
    return switch (status) {
      TourBonusStatus.none => null,
      TourBonusStatus.reachable => l.gameTourRewardWeekBonus(TourWeek.bonusDays, a),
      TourBonusStatus.missed => l.gameTourRewardWeekMissed,
      TourBonusStatus.processing => l.gameTourRewardWeekProcessing,
      TourBonusStatus.won => l.gameTourRewardWeekWon(a),
      TourBonusStatus.signIn => l.gameTourRewardWeekSignIn,
      TourBonusStatus.claimed => l.gameTourRewardWeekClaimed,
      TourBonusStatus.pending => l.gameTourRewardWeekPending,
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = Provider.of<UiPrefsController?>(context)?.easyMode ?? false;
    final status = TourBonusStatus.of(week: week, rule: rule, result: result);
    final bonus = bonusText(l, status, amount: result?.awarded ?? rule?.amount ?? 0);
    return Semantics(
      container: true,
      label: semanticsOf(l, week, bonus),
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
          decoration: BoxDecoration(
            color: p.sf,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: p.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(builder: (context, c) => _days(context, l.localeName, c.maxWidth)),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  l.gameTourRewardWeekCount(week.perfectCount, TourWeek.bonusDays),
                  style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink, height: 1.3),
                ),
              ),
              if (bonus != null) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: _BonusLine(text: bonus, status: status, coin: !easy),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Yedi gün eşit hücrede. Gün adları tek boyda: yazı ölçeğiyle büyür, en geniş ad hücreye sığmazsa hepsi birlikte küçülür
  /// (320 px ve yazı 2.0'da da komşu adlar birbirine değmez). Nokta hücreden dar kalır.
  Widget _days(BuildContext context, String locale, double width) {
    final cell = width / week.days.length;
    final labels = [for (final d in week.days) Fmt.weekdayShort(d.date, locale)];
    var font = MediaQuery.textScalerOf(context).scale(_DayCell.font);
    var widest = 0.0;
    for (final s in labels) {
      final tp = TextPainter(
        text: TextSpan(
          text: s,
          style: AppTypography.body(font, weight: FontWeight.w900),
        ),
        textDirection: Directionality.of(context),
        maxLines: 1,
      )..layout();
      if (tp.width > widest) widest = tp.width;
      tp.dispose();
    }
    final room = cell - 4;
    if (widest > room && widest > 0) font = font * room / widest;
    final dot = (cell - 6).clamp(18.0, _DayCell.dot);
    return Row(
      children: [
        for (var i = 0; i < week.days.length; i++)
          Expanded(
            child: _DayCell(day: week.days[i], label: labels[i], fontSize: font, dotSize: dot),
          ),
      ],
    );
  }
}

/// Hafta bonusu satırı: ulaşılabilir ve kazanılmışta mor (coin ile), kaçtıysa ve bilgi durumlarında soluk.
class _BonusLine extends StatelessWidget {
  const _BonusLine({required this.text, required this.status, required this.coin});

  final String text;
  final TourBonusStatus status;
  final bool coin;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final buan = status == TourBonusStatus.reachable || status == TourBonusStatus.won;
    final won = status == TourBonusStatus.won;
    final line = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (buan && coin) ...[const Padding(padding: EdgeInsets.only(top: 1), child: BuanCoin(size: 18)), const SizedBox(width: 8)],
        Expanded(
          child: Text(
            text,
            style: AppTypography.body(13, weight: won ? FontWeight.w900 : FontWeight.w700, color: buan ? p.purT : p.mut, height: 1.3),
          ),
        ),
      ],
    );
    if (!won) return line;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: p.purS,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.buanGlow),
      ),
      child: line,
    );
  }
}

/// Şeritte bir gün: kısa gün adı ve durum noktası. Bugün kalın ad ve altında kısa turkuaz çizgi.
class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, required this.label, required this.fontSize, required this.dotSize});

  final TourWeekDay day;
  final String label;

  /// Gün adının yazı boyu (ölçek uygulanmış; şerit hesaplar).
  final double fontSize;
  final double dotSize;

  /// Gün adının ölçeksiz yazı boyu.
  static const font = 12.0;

  /// Durum noktasının en büyük çapı.
  static const dot = 28.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          softWrap: false,
          textAlign: TextAlign.center,
          textScaler: TextScaler.noScaling,
          style: AppTypography.body(fontSize, weight: day.isToday ? FontWeight.w900 : FontWeight.w700, color: day.isToday ? p.ink : p.mut, height: 1.2),
        ),
        const SizedBox(height: 6),
        SizedBox.square(dimension: dotSize, child: _dot(p)),
        const SizedBox(height: 4),
        Container(
          width: 14,
          height: 3,
          decoration: BoxDecoration(color: day.isToday ? p.teal : null, borderRadius: BorderRadius.circular(2)),
        ),
      ],
    );
  }

  Widget _dot(AppPalette p) => switch (day.state) {
    TourDayState.perfect => DecoratedBox(
      decoration: BoxDecoration(color: p.success, shape: BoxShape.circle),
      child: Center(child: AppIcon(AppIcons.check, size: 15, color: p.sf, strokeWidth: 3)),
    ),
    TourDayState.missed => DecoratedBox(
      decoration: BoxDecoration(
        color: p.sf2,
        shape: BoxShape.circle,
        border: Border.all(color: p.line, width: 1.5),
      ),
      child: Center(child: AppIcon(AppIcons.close, size: 13, color: p.mut, strokeWidth: 2.6)),
    ),
    // Tekrar: kaçandan ayrı şekil (döngü oku) ve yumuşak sarı; hatasız sayılmaz.
    TourDayState.repeat => DecoratedBox(
      decoration: BoxDecoration(
        color: p.warningSoft,
        shape: BoxShape.circle,
        border: Border.all(color: p.warning, width: 1.5),
      ),
      child: Center(child: AppIcon(TourRepeatTag.icon, size: 13, color: p.warningText, strokeWidth: 2.6)),
    ),
    TourDayState.open => DecoratedBox(
      decoration: BoxDecoration(
        color: p.tealS,
        shape: BoxShape.circle,
        border: Border.all(color: p.teal, width: 2.5),
      ),
      child: Center(
        child: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: p.teal, shape: BoxShape.circle),
        ),
      ),
    ),
    TourDayState.empty => Center(
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: p.mut, shape: BoxShape.circle),
      ),
    ),
    TourDayState.future => DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: p.line, width: 1.5),
      ),
    ),
  };
}
