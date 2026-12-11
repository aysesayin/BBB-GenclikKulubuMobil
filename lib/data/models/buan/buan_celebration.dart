/// Kazanım kutlaması (`GET buan/kutlamalar`): sunucunun "görüldü" damgasından sonraki olaylar, eskiden yeniye,
/// en çok 20. Damga kişi başına tektir; sitede görülen kutlama uygulamada yeniden çıkmaz (ve tersi).
class BuanCelebration {
  const BuanCelebration({required this.items, required this.total, this.lastAt, this.streak});

  final List<BuanCelebrationItem> items;

  /// Öğelerin tutar toplamı (kart başlığı "+85 BU'AN").
  final int total;

  /// Kart kapanınca `buan/kutlamalar/goruldu {an}`'a olduğu gibi geri gönderilen an (sunucu metni).
  final String? lastAt;

  /// Yalnız öğelerde giriş kazanımı ya da seri bonusu varsa dolar.
  final BuanCelebrationStreak? streak;

  bool get isEmpty => items.isEmpty;
}

enum BuanCelebrationType { points, streak, level, badge, league, unknown }

class BuanCelebrationItem {
  const BuanCelebrationItem({
    required this.type,
    required this.title,
    this.amount = 0,
    this.at,
    this.taskType,
    this.icon,
    this.levelRank,
    this.leagueMove,
    this.leagueRank,
    this.streakDays,
  });

  final BuanCelebrationType type;

  /// PUAN: görev adı · SEVIYE: seviye adı · ROZET: rozet adı · LIG: yeni kademe adı.
  final String title;
  final int amount;
  final DateTime? at;
  final String? taskType, icon, leagueMove;
  final int? levelRank, leagueRank, streakDays;
}

/// "Seri: 3/7 gün" ([target] seri bonusu kapalıysa null → "Seri: 3. gün").
class BuanCelebrationStreak {
  const BuanCelebrationStreak({required this.days, this.target});

  final int days;
  final int? target;
}
