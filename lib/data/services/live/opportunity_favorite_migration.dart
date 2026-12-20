import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/storage/cache_store.dart';
import 'live_opportunity_service.dart';

/// Eski sürümün cihazda tuttuğu favori fırsatlarını ([LiveOpportunityService.favoritesKey]) bir kez hesaba taşır
/// (web `docs/entegrasyon/mobil-firsat.md` › Geçiş). Oturum açıkken uygulama açılınca ve her girişte çalışır:
///
/// 1. Hesaptaki favori fırsatlar tek istekle okunur (`favorilerim?hedefTipi=FIRSAT`; yayından kalkanlar da listede).
///    Okunamazsa hiçbir şey gönderilmez, sonraki açılışta yeniden denenir.
/// 2. Hesapta olmayan her kimlik için `POST favori` (aç/kapa): zaten favoride olan ASLA gönderilmez (gönderilse
///    favoriden çıkardı). 404 (yayından kalkmış, bilinmeyen) atlanır; geçici hata (ağ, 5xx, 429) kimliği cihazda bırakır.
/// 3. Bitenler cihaz listesinden düşer; liste boşalınca kayıt silinir.
///
/// Cihaz listesi hesaba bağlı değildi (çıkışta silinmezdi). Başka hesaba taşınmasın diye ilk çalıştığı hesap
/// ([ownerKey]) yazılır; liste o hesap dışında bir oturumda bulunursa taşınmadan silinir. Güncellemeden sonra ilk
/// oturum açan hesap listeyi sahiplenir.
///
/// Tek uçuş: süren geçiş varken gelen tetik onu bekler; oturum değişirse yarıda bırakılır (kalanlar cihazda).
class OpportunityFavoriteMigration {
  OpportunityFavoriteMigration({required SessionController session, required CacheStore cache, required LiveOpportunityService service})
    : _session = session,
      _cache = cache,
      _service = service;

  final SessionController _session;
  final CacheStore _cache;
  final LiveOpportunityService _service;

  /// Cihaz listesinin sahibi olan hesabın kimliği (çıkışta silinmez; liste bitince silinir).
  static const ownerKey = 'opportunities.favorites.owner';

  Future<void>? _running;

  void start() {
    _session.addListener(_check);
    _check();
  }

  void dispose() => _session.removeListener(_check);

  void _check() {
    if (_session.isAuthenticated) unawaited(run());
  }

  /// Geçişi çalıştırır; süren varsa onu bekler. Hata fırlatmaz.
  Future<void> run() => _running ??= _run().catchError((Object e) => debugPrint('[firsat-favori-gecis] $e')).whenComplete(() => _running = null);

  Future<void> _run() async {
    final user = _session.user?.id;
    if (!_session.isAuthenticated || user == null) return;
    final ids = _service.legacyFavorites.toSet().toList();
    if (ids.isEmpty) {
      if (_cache.readString(ownerKey) != null) await _cache.remove(ownerKey);
      return;
    }
    final owner = _cache.readString(ownerKey);
    if (owner != null && owner != user) {
      // Liste başka hesabın: bu hesaba taşınmaz.
      await _finish(const []);
      return;
    }
    if (owner == null) await _cache.writeString(ownerKey, user);
    final existing = await _service.favoriteIds();
    if (existing case Failure()) return;
    final onServer = existing.dataOrNull!;
    final left = <String>[];
    for (final (i, id) in ids.indexed) {
      // Oturum değişti (çıkış, hesap değişimi): kalanlar cihazda kalır, sahibi aynı.
      if (_session.user?.id != user) {
        await _service.writeLegacyFavorites([...left, ...ids.skip(i)]);
        return;
      }
      if (onServer.contains(id)) continue;
      final r = await _service.toggleFavorite(id);
      switch (r) {
        case Success(data: true):
          break;
        case Success():
          // Hesap listesi okunduktan sonra başka yerde eklenmiş: aç/kapa çıkardı, geri eklenir.
          final back = await _service.toggleFavorite(id);
          if (back case Success(data: true) || Failure(error: NotFoundException())) break;
          left.add(id);
        case Failure(error: NotFoundException()):
          break; // yayından kalkmış ya da bilinmeyen fırsat
        case Failure():
          left.add(id); // ağ / sunucu / hız sınırı: sonraki açılışta yeniden
      }
    }
    await _finish(left);
  }

  Future<void> _finish(List<String> left) async {
    await _service.writeLegacyFavorites(left);
    if (left.isEmpty) await _cache.remove(ownerKey);
  }
}
