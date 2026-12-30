import 'package:flutter/foundation.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import '../../data/game_records.dart';
import '../../speed_tap/speed_tap_format.dart';
import '../game_cards.dart' show gameNextPlayText;
import '../game_reward_note.dart';
import 'game_category.dart';

/// Oyun kartının metinleri (ızgara ve yatay kart aynısını kullanır) ve ekran okuyucu etiketi.
@immutable
class GameCardInfo {
  const GameCardInfo({
    required this.title,
    required this.tagline,
    required this.category,
    required this.cadence,
    required this.daily,
    required this.playedToday,
    required this.isNew,
    this.earnedToday = false,
    this.best,
    this.reward,
    this.plays,
    this.next,
  });

  factory GameCardInfo.of(
    AppLocalizations l,
    Game game, {
    GameRecord? record,
    bool playedToday = false,
    bool isNew = false,
    bool? canEarn,
    bool earnedToday = false,
    DateTime? now,
  }) {
    final daily = GameKindInfo.isDaily(game.kind);
    final unlimited = GameKindInfo.isUnlimited(game.kind);
    // Olağan kural günde bir puan: hak ayrıca yazılmaz, "Bugün alındı" yeter. Panelden başka sıklık seçildiyse hak yazılır.
    final onceADay = game.playsPerDay == 1 && game.period == GamePeriod.day;
    return GameCardInfo(
      title: game.localTitle(l),
      tagline: GameKindInfo.tagline(l, game),
      category: GameCategory.of(game.kind)?.label(l),
      cadence: daily ? l.gameHubDaily : (unlimited ? l.gameHubUnlimited : null),
      daily: daily,
      // "Bugün oynandı" günlük bulmacada anlamlı (her gün yenisi); sınırsız oyunda rekor yazar.
      playedToday: playedToday && daily && !earnedToday,
      earnedToday: earnedToday,
      isNew: isNew,
      best: bestText(l, game, record),
      reward: canEarn ?? game.earnableReward > 0 ? game.reward : null,
      plays: game.reward <= 0 || onceADay
          ? null
          : game.playsPerDay == null
          ? l.gameUnlimited
          : l.gamePlaysLeft(game.playsLeft, game.playsPerDay!, game.period.name),
      next: onceADay ? null : gameNextPlayText(l, game, now: now),
    );
  }

  final String title;

  /// Kısa tanıtım ("5 harf, 6 tahmin").
  final String tagline;

  /// Kategori adı ("Kelime"); kategorisiz oyunda null.
  final String? category;

  /// "Günlük" ya da "Sınırsız" (bilinmeyen türde null).
  final String? cadence;
  final bool daily;
  final bool playedToday;
  final bool isNew;

  /// Kişisel rekor ("En iyi 18,42 sn", "Rekor 32 doğru").
  final String? best;

  /// Bugünün puanı alındı ("Bugün alındı").
  final bool earnedToday;

  /// Şu an kazanılabilecek BU'AN (puansız oyunda, puan alındıysa ya da hak bittiyse null).
  final int? reward;

  /// Hak satırı ("Bu hafta 1/2 hak", "Sınırsız pratik"); puansız oyunda ve olağan günde-bir kuralında null.
  final String? plays;

  /// Hak bittiyse yenilenme anı ("Yeni hak: yarın").
  final String? next;

  /// Ekran okuyucu: ad, kategori, durum; ardından ödül ve hak.
  String semanticLabel(AppLocalizations l) => [
    title,
    ?category,
    ?cadence,
    if (isNew) l.gameHubNew,
    if (earnedToday) l.gameEarnedToday,
    if (playedToday) l.gamePlayedToday,
    ?best,
    if (reward case final r?) l.buanAmount(Fmt.signed(r)),
    ?plays,
    ?next,
  ].join(', ');

  /// Rekor metni: süre (küçük iyi; Hızlı Parmak) Hızlı Parmak'ın biçimiyle ("18,42 sn"), Hızlı Hesap doğru, Satranç
  /// galibiyet sayısıyla (daha kazanılmadıysa yok).
  static String? bestText(AppLocalizations l, Game game, GameRecord? record) {
    if (record == null) return null;
    if (game.kind == GameKind.speedTap || record.lowerIsBetter) {
      // Oyunun kendi biçimi: listedeki süre oyun içindekiyle aynı (salise kesilir).
      return l.gameHubBestTime(l.gameTapSeconds(SpeedTapFormat.millis(record.best, l.localeName)));
    }
    if (game.kind == GameKind.mathSprint) return l.gameHubBestCorrect(Fmt.number(record.best));
    if (game.kind == GameKind.chess) return record.best > 0 ? l.gameHubBestWins(record.best) : null;
    return l.gameHubBestValue(Fmt.number(record.best));
  }

  /// "Yeni" rozeti: yeni eklenen oyun, rekor kaydında oynanışı yok, bugün bitmedi ve hiç açılmadı.
  static bool isNewFor(Game game, {GameRecord? record, bool playedToday = false, bool opened = false}) =>
      GameKindInfo.newKinds.contains(game.kind) && (record?.plays ?? 0) == 0 && !playedToday && !opened;
}
