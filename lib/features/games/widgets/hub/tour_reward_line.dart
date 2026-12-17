import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../data/models/games/tour_reward.dart';
import '../../../../data/repositories/daily_tour_store.dart';
import '../../../../l10n/l10n.dart';
import 'tour_step_row.dart' show TourRepeatTag;

/// Günün Turu kartındaki günlük puan satırının durumu (karar 17 Ara: üç oyun da doğru biterse günlük tur puanı).
enum TourRewardStatus {
  /// Gösterilecek bir şey yok: kural yok (tur puansız) ya da sonuç puansız.
  none,

  /// Tur sürüyor, kayıp yok: "Üçünü de doğru bitir: +15 BUAN".
  earn,

  /// Bir oyun kaybedildi: bugün tur puanı yok (tur yine bitirilir).
  lost,

  /// Doğru biten bir oyunun içeriği daha önceki bir günde de çözülmüştü (tekrar koruması): bugün tur puanı yok.
  repeat,

  /// Üçü de doğru bitti, sonuç henüz gelmedi (istek arka planda).
  processing,

  /// Kazanıldı.
  won,

  /// Misafir: puan için giriş gerekir.
  signIn,

  /// Bugünün puanı alındı (bu cihazda daha önce ya da başka cihazda).
  claimed,

  /// Puan panel onayından sonra yüklenecek.
  pending;

  /// Sonuç varsa o söyler (kural sonradan kapansa da kazanılan puan gösterilir); yoksa kural ve turun durumu. Kayıp
  /// tekrardan önce gelir (ikisi birden varsa "bir oyun kaçtı").
  static TourRewardStatus of({required DailyTour tour, TourRewardRule? rule, GameScoreResult? result}) {
    if (result != null) {
      if (result.awarded > 0) return won;
      if (result.signInRequired) return signIn;
      if (result.pending) return pending;
      if (result.alreadyClaimed) return claimed;
      return none;
    }
    if (rule == null) return none;
    if (!rule.available) return claimed;
    if (tour.lost) return lost;
    if (tour.hasRepeat) return repeat;
    if (tour.perfect) return processing;
    return earn;
  }
}

/// Günün Turu kartında günlük tur puanının satırı: ne kazanılır, kaçtı mı, tekrar mı, kazanıldı mı. Kural yoksa ve sonuç yoksa
/// hiçbir şey çizmez. Kazanılan puan mor hapta coin ile ([GameRewardNote] dili); diğerleri sade bilgi satırı.
/// Kolay Modda coin ve hap yok, düz cümle.
class TourRewardLine extends StatelessWidget {
  const TourRewardLine({super.key, required this.tour, this.rule, this.result});

  final DailyTour tour;

  /// Günlük kural (`rules.daily`).
  final TourRewardRule? rule;

  /// Bugünün günlük sonucu (`claim.daily`).
  final GameScoreResult? result;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = Provider.of<UiPrefsController?>(context)?.easyMode ?? false;
    final status = TourRewardStatus.of(tour: tour, rule: rule, result: result);
    final amount = Fmt.number(result?.awarded ?? rule?.amount ?? 0);
    return switch (status) {
      TourRewardStatus.none => const SizedBox.shrink(),
      TourRewardStatus.earn when easy => _Info(icon: AppIcons.gift, text: l.gameTourRewardDaily(amount)),
      TourRewardStatus.earn => _Earn(lead: l.gameTourRewardDailyLead, amount: amount, label: l.gameTourRewardDaily(amount)),
      TourRewardStatus.lost => _Info(
        icon: AppIcons.refresh,
        text: l.gameTourRewardLost,
        sub: tour.complete ? l.gameTourRewardLostTomorrow : l.gameTourRewardLostKeepGoing,
      ),
      TourRewardStatus.repeat => _Info(
        icon: TourRepeatTag.icon,
        text: l.gameTourRepeatLine,
        sub: tour.complete ? l.gameTourRepeatLineTomorrow : l.gameTourRepeatLineKeepGoing,
        iconColor: p.warningText,
      ),
      TourRewardStatus.processing => _Info(icon: AppIcons.clock, text: l.gameTourRewardProcessing),
      TourRewardStatus.won => _Won(text: l.gameTourRewardWon(amount), coin: !easy),
      TourRewardStatus.signIn => _Info(icon: AppIcons.user, text: l.gameTourRewardSignIn),
      TourRewardStatus.claimed => _Info(icon: AppIcons.check, text: l.gameTourRewardClaimed, iconColor: p.successText),
      TourRewardStatus.pending => _Info(icon: AppIcons.clock, text: l.gameTourRewardPending),
    };
  }
}

/// Kartın açık zeminli satır kutusu (adım satırlarıyla aynı yüzey, gölgesiz).
class _Box extends StatelessWidget {
  const _Box({required this.child, this.color, this.border});

  final Widget child;
  final Color? color;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color ?? p.sf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border ?? p.line),
      ),
      child: child,
    );
  }
}

/// "Üçünü de doğru bitir  [+15 BUAN]": coin, cümle ve mor tutar hapı; büyük yazıda hap alt satıra iner.
class _Earn extends StatelessWidget {
  const _Earn({required this.lead, required this.amount, required this.label});

  final String lead;
  final String amount;

  /// Ekran okuyucu cümlesi.
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Semantics(
      container: true,
      label: label,
      child: ExcludeSemantics(
        child: _Box(
          child: Row(
            children: [
              const BuanCoin(size: 26, ring: true),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      lead,
                      style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink, height: 1.3),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: p.purS,
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        border: Border.all(color: p.buanGlow),
                      ),
                      child: Text(l.buanAmount('+$amount'), style: AppTypography.number(14, color: p.purT, height: 1.2)),
                    ),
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

/// Kazanılan tur puanı: mor zemin, coin ve tutar (oyun sonundaki puan hapıyla aynı renkler).
class _Won extends StatelessWidget {
  const _Won({required this.text, required this.coin});

  final String text;
  final bool coin;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return _Box(
      color: p.purS,
      border: p.buanGlow,
      child: Row(
        children: [
          if (coin) ...[const ExcludeSemantics(child: BuanCoin(size: 26, ring: true)), const SizedBox(width: 10)],
          Expanded(
            child: Text(
              text,
              style: AppTypography.body(15, weight: FontWeight.w900, color: p.purT, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bilgi satırı: ikon, cümle ve (varsa) yumuşak alt cümle.
class _Info extends StatelessWidget {
  const _Info({required this.icon, required this.text, this.sub, this.iconColor});

  final String icon;
  final String text;
  final String? sub;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sub = this.sub;
    return MergeSemantics(
      child: _Box(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: ExcludeSemantics(child: AppIcon(icon, size: 20, color: iconColor ?? p.mut, strokeWidth: 2.3)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink, height: 1.3),
                  ),
                  if (sub != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      style: AppTypography.body(13, weight: FontWeight.w600, color: p.mut, height: 1.3),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
