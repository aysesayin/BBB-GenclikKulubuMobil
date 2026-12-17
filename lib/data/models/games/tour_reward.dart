import 'package:flutter/foundation.dart';

import 'game.dart';

/// Günün Turu puanı (karar 17 Ara): puan tek tek oyunlardan değil turdan gelir.
///
/// - **Günlük:** turun 3 oyununun üçü de doğru (kazanılmış) biterse panel kuralı `oyun-gunun-turu` (günde 1).
/// - **Haftalık bonus:** pazartesi–pazar [TourWeek.bonusDays] günün hepsi hatasızsa `oyun-haftalik-tur` (haftada 1).
///
/// Tutarlar panelden gelir; kural yoksa ya da kapalıysa tur puansız oynanır (hafta şeridi yine görünür).
/// Hafta sunucuda da pazartesi başlar (web `GorevDonemi`, Europe/Istanbul).
enum TourRewardKind {
  daily('oyun-gunun-turu'),
  weekly('oyun-haftalik-tur');

  const TourRewardKind(this.taskCode);

  /// BU'AN görev kodu (`tur: OYUN`).
  final String taskCode;
}

/// Bir tur puanı kuralı: tutar ve bu dönemin (gün/hafta) hakkı.
@immutable
class TourRewardRule {
  const TourRewardRule({required this.amount, this.available = true, this.nextAvailableAt});

  /// Kazanılacak BU'AN.
  final int amount;

  /// Bu dönemin hakkı duruyor (başka cihazda alınmadı).
  final bool available;

  /// Hak dolduysa yenileneceği an (görevin `sonrakiZaman`ı).
  final DateTime? nextAvailableAt;

  @override
  bool operator ==(Object other) =>
      other is TourRewardRule && other.amount == amount && other.available == available && other.nextAvailableAt == nextAvailableAt;

  @override
  int get hashCode => Object.hash(amount, available, nextAvailableAt);
}

/// Turun iki puan kuralı; olmayan null.
@immutable
class TourRewardRules {
  const TourRewardRules({this.daily, this.weekly});

  /// Kural yok: tur puansız.
  static const none = TourRewardRules();

  final TourRewardRule? daily;
  final TourRewardRule? weekly;

  bool get any => daily != null || weekly != null;

  TourRewardRule? of(TourRewardKind kind) => switch (kind) {
    TourRewardKind.daily => daily,
    TourRewardKind.weekly => weekly,
  };

  @override
  bool operator ==(Object other) => other is TourRewardRules && other.daily == daily && other.weekly == weekly;

  @override
  int get hashCode => Object.hash(daily, weekly);
}

/// Hafta şeridinde bir günün durumu.
enum TourDayState {
  /// Üç oyun da doğru bitti.
  perfect,

  /// Oynandı ama hatasız bitmedi: bir oyun kaybedildi (bugünse tur sürse de puan kaçtı) ya da geçmiş günde yarım kaldı.
  missed,

  /// Tekrar (karar 17 Ara): kayıp yok ama doğru biten bir oyunun içeriği daha önceki bir günde de çözülmüştü. Hatasız
  /// sayılmaz, tur puanı yok (bugünse tur sürse de). Kayıp da varsa gün [missed].
  repeat,

  /// Bugün, tur sürüyor ve henüz kayıp yok.
  open,

  /// Geçmiş gün, hiç oynanmadı.
  empty,

  /// Henüz gelmedi.
  future,
}

/// Haftanın bir günü.
@immutable
class TourWeekDay {
  const TourWeekDay({required this.date, required this.state, this.isToday = false});

  /// Yerel takvim günü (saat 00:00).
  final DateTime date;
  final TourDayState state;
  final bool isToday;
}

/// Bu haftanın tur şeridi: pazartesiden pazara 7 gün.
@immutable
class TourWeek {
  const TourWeek({required this.days});

  /// Haftalık bonus için gereken hatasız gün (karar 17 Ara: 7/7).
  static const bonusDays = 7;

  /// Pazartesiden pazara.
  final List<TourWeekDay> days;

  /// Hatasız gün sayısı (tekrarlı gün sayılmaz).
  int get perfectCount => days.where((d) => d.state == TourDayState.perfect).length;

  /// Eşiğe ulaşıldı.
  bool get bonusEarned => perfectCount >= bonusDays;

  /// Kalan günlerin hepsi hatasız geçse eşiğe yetişir mi (kaçan ya da tekrarlı gün varsa bu hafta bonus yok).
  bool get bonusReachable =>
      perfectCount + days.where((d) => d.state == TourDayState.open || d.state == TourDayState.future).length >= bonusDays;
}

/// Bugünün tur puanı sonuçları (cihazda, günün kaydında). Henüz istenmeyen null.
@immutable
class TourClaim {
  const TourClaim({this.daily, this.weekly});

  static const empty = TourClaim();

  /// Günlük tur puanının sonucu.
  final GameScoreResult? daily;

  /// Haftalık bonusun sonucu (bonus bu gün kazanıldıysa).
  final GameScoreResult? weekly;

  /// İki puandan bugün kazanılan toplam BU'AN.
  int get awarded => (daily?.awarded ?? 0) + (weekly?.awarded ?? 0);
}
