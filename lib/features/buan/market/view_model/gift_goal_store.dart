import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../data/models/buan/point_movement.dart';
import '../../../../data/repositories/buan_repository.dart';

/// Son 7 günün kazancı: günlük ortalama ve haftalık toplam. Puan hareketlerinin ilk sayfası haftanın tamamını
/// kapsamıyorsa toplam bilinmez ([week] null); ortalama kapsanan günlerden hesaplanır.
typedef GiftPace = ({int daily, int? week});

/// BU'AN Pazar hedefi (A tasarımı, 18 Ara 2026).
///
/// "Hedefim yap" ile seçilen hediye cihazda, kişiye göre saklanır; seçilmemişse pazar en ucuz, henüz alınamayan hediyeyi
/// hedef gösterir ([pick]). Ayrıca son 7 günün kazancı ([recentPace], puan hareketlerinden): hediye sayfasında "bu
/// hızla yaklaşık N gün", pazarın bakiye bandında "Son 7 gün" ve "Günde" yazar; bilinmiyorsa yazılmaz.
class GiftGoalStore extends ChangeNotifier {
  /// [cache] yoksa (testler) seçim yalnız bellekte durur.
  GiftGoalStore(this._repo, {CacheStore? cache, String? Function()? userId, DateTime Function()? now})
    : _cache = cache,
      _userId = userId ?? _noUser,
      _now = now ?? DateTime.now;

  final BuanRepository _repo;
  final CacheStore? _cache;
  final String? Function() _userId;
  final DateTime Function() _now;
  final Map<String, String> _memory = {};

  static String? _noUser() => null;

  String get _key => 'buan.giftGoal.${_userId() ?? 'misafir'}';

  /// Kişinin seçtiği hediye; seçmediyse null.
  String? get goalId => _memory[_key] ?? _cache?.readString(_key);

  Future<void> setGoal(String id) async {
    if (goalId == id) return;
    _memory[_key] = id;
    notifyListeners();
    await _cache?.writeString(_key, id);
  }

  /// Pazarda gösterilecek hedef: seçilen hediye (alınabilir durumdaysa), yoksa en ucuz henüz alınamayan, o da yoksa
  /// en ucuz alınabilen. Tükenen ya da kişi sınırı dolan hediye hedef olmaz.
  static BuanReward? pick(Iterable<BuanReward> items, {required int balance, String? chosenId}) {
    final open = choices(items);
    if (open.isEmpty) return null;
    for (final r in open) {
      if (r.id == chosenId) return r;
    }
    for (final r in open) {
      if (r.price > balance) return r;
    }
    return open.first;
  }

  /// Hedef olabilecek hediyeler, ucuzdan pahalıya.
  static List<BuanReward> choices(Iterable<BuanReward> items) =>
      items.where((r) => !r.soldOut && !r.limitReached).toList()..sort((a, b) => a.price.compareTo(b.price));

  static const _paceTtl = Duration(minutes: 10);
  ({String? user, DateTime at, GiftPace? pace})? _pace;

  /// Son 7 günde kazanılan puanın günlük ortalaması; okunamazsa ya da kazanç yoksa null.
  Future<int?> dailyPace() async => (await recentPace())?.daily;

  /// Son 7 günün kazancı; okunamazsa ya da kazanç yoksa null. 10 dakika bellekte tutulur (pazar ve hediye sayfası
  /// arasında gidip gelirken yeniden istenmez).
  Future<GiftPace?> recentPace() async {
    final user = _userId();
    final now = _now();
    final cached = _pace;
    if (cached != null && cached.user == user && now.difference(cached.at) < _paceTtl) return cached.pace;
    try {
      final res = await _repo.pointMovements();
      if (res case Success(:final data)) {
        final pace = paceOf(data, now: now);
        _pace = (user: user, at: now, pace: pace);
        return pace;
      }
    } on Object {
      // Hız yalnız bilgi: okunamazsa satır çizilmez.
    }
    return null;
  }

  /// [page] yeniden eskiye. Yalnız kazanımlar (harcama, iade, süre dolumu değil) toplanır. Sayfa 7 günün tamamını
  /// kapsamıyorsa (hepsi pencerede, sonraki sayfa var) toplam kapsanan günlere bölünür, haftalık toplam yazılmaz.
  @visibleForTesting
  static GiftPace? paceOf(PointMovementPage page, {required DateTime now}) {
    final since = now.subtract(const Duration(days: 7));
    var sum = 0;
    DateTime? oldest;
    var whole = true;
    for (final m in page.items) {
      if (m.at.isBefore(since)) {
        whole = false;
        continue;
      }
      if (oldest == null || m.at.isBefore(oldest)) oldest = m.at;
      if (m.type == PointMovementType.earn && m.amount > 0) sum += m.amount;
    }
    if (sum <= 0) return null;
    final partial = whole && page.nextPage != null && oldest != null;
    final days = partial ? max(1, now.difference(oldest).inHours / 24).clamp(1, 7).toDouble() : 7.0;
    return (daily: (sum / days).round(), week: partial ? null : sum);
  }

  /// Hedefe kaç gün kaldığı; hız bilinmiyorsa ya da bir yıldan uzunsa null (çok uzak tahmin yazılmaz).
  static int? daysTo(int missing, int? pace) {
    if (pace == null || pace <= 0 || missing <= 0) return null;
    final days = (missing / pace).ceil();
    return days > 365 ? null : days;
  }

  /// Karttaki yüzde: alınamıyorsa en çok 99 (yuvarlama "%100" yazıp yanıltmasın).
  static int percent(int balance, int price) {
    if (price <= 0 || balance >= price) return 100;
    return min(99, (balance * 100) ~/ price);
  }
}
