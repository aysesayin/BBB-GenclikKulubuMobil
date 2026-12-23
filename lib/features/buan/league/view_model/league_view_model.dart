import 'dart:async';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/buan/buan_league.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../view_model/soon_when_unavailable.dart';
import '../../widgets/buan_ui.dart';

enum LeagueZone { promotion, safe, relegation }

/// E4 · Haftalık lig. Kapsam (Genel / İlçe) sunucuya sorgu olarak
/// gider; yanıt istenen kapsama ait değilse (mock) istemci süzer ve yeniden sıralar.
///
/// Canlıda (`buan/lig`) katılım açık rızayla: katılmayan kişi başlangıç kademesinin sıralamasını önizler ve ilçe +
/// onayla katılır ([join]); katılan ilçesini ayda bir değiştirir ya da ayrılır ([leave]). İlçe sıralaması kişinin kendi
/// ilçesidir; bölgeler satırlarda sunucudan gelir. Uç yayında değilse ya da kapalıysa ([soon]) sayfa açık durmaz,
/// BU'AN'a döner (`LeaveWhenUnavailable`); kapsam değişimi de yeniden istemez. Diğer kademeler ([setTier]) sitedeki gibi
/// merdivenden seçilir ve Genel'de salt okunur izlenir; katılmayan da bakabilir.
class LeagueViewModel extends LoadableViewModel<BuanLeague> with SoonWhenUnavailable<BuanLeague> {
  LeagueViewModel(this._repo) {
    _repo.balance.addListener(notify);
  }

  final BuanRepository _repo;

  /// `puanlarim` kazanılan toplamı: harcanabilir bakiye okunamazken [total] için.
  int? _earned;

  /// Toplam puan bu ekranda okundu; kapsam ya da kademe değişince yeniden istenmez.
  bool _totalRead = false;

  /// Kişinin toplam BU'AN puanı: BU'AN ekranının üstündekiyle aynı kaynak (harcanabilir bakiye, okunamazsa kazanılan
  /// toplam). Sıralamadaki puan ([BuanLeagueEntry.points]) yalnız bu haftanındır. Okunamadıysa null (yazılmaz).
  int? get total => _repo.balance.value ?? _earned;

  @override
  Future<void> load() async {
    await super.load();
    await _readTotal();
  }

  @override
  Future<void> refresh() {
    _totalRead = false;
    return load();
  }

  /// Yalnız sıralamada yeri olan kişi için (toplam "Sen" satırında yazar).
  Future<void> _readTotal() async {
    if (isDisposed || _totalRead || me == null) return;
    _totalRead = true;
    // Tek kaynak BU'AN özeti: cüzdan okunduysa harcanabilir puan paylaşılan bakiyeye yazılır, okunamadıysa toplam
    // kazanılan. Özet ucu yoksa (eski sunucu) ya da okunamazsa eski türetme (`hediye-bakiyem`, `puanlarim`).
    if ((await _repo.summary()).dataOrNull case final s?) {
      if (isDisposed) return;
      if (!s.hasSpendable) _earned = s.totalEarned;
      notify();
      return;
    }
    if (isDisposed) return;
    await _repo.loadGiftBalance();
    if (isDisposed || _repo.balance.value != null) return;
    _earned = (await _repo.points()).dataOrNull?.earned ?? _earned;
    _totalRead = _earned != null;
    notify();
  }

  @override
  void dispose() {
    _repo.balance.removeListener(notify);
    super.dispose();
  }

  BuanLeagueScope _scope = BuanLeagueScope.global;
  String? _districtId;

  /// İzlenen kademe; null: kişinin kendi ligi.
  int? _tier;

  BuanLeagueScope get scope => _scope;

  /// Son gelen merdiven ve kişinin kademesi: başka kademe yüklenirken ya da yüklenemezken seçici yerinde kalır.
  List<BuanLeagueTier> _ladder = const [];
  int? _own;

  /// Lig merdiveni, alttan üste (her kapsamda); tek kademe varsa ya da gelmediyse seçici yok.
  List<BuanLeagueTier> get tiers {
    final t = state.dataOrPrevious?.tiers ?? _ladder;
    return t.length > 1 ? t : const [];
  }

  int? get _ownTier => state.dataOrPrevious?.ownTier ?? _own;

  /// Seçili kademe: istenen, yoksa kişinin kendi kademesi.
  int? get selectedTier => _tier ?? _ownTier;

  /// Başka bir ligin sıralaması açık ("izliyorsun").
  bool get watching => _tier != null;

  bool _busy = false;

  /// Katıl / ilçe kaydet / ayrıl isteği sürüyor.
  bool get busy => _busy;

  /// Kişi lige katılıyor (mock'ta hep).
  bool get joined => (state.dataOrNull?.join ?? BuanLeagueJoin.joined) == BuanLeagueJoin.joined;

  /// Kapsam sekmeleri yalnız katılana (katılmayan başlangıç kademesini önizler).
  bool get showScopes => joined && !watching;

  /// İlçe şimdi değiştirilebilir mi.
  bool get districtChangeable => state.dataOrNull?.districtChangeAt == null;

  /// Lige katıl ya da (katılıyorsa) ilçeyi değiştir. Yanıt Genel lig görünümüdür; hata → null değil, ekran gösterir.
  Future<AppException?> join(String districtId) => _act(() => _repo.joinLeague(districtId: districtId));

  /// Ligden ayrıl: sıralamalardan hemen çıkar (kademe saklanır).
  Future<AppException?> leave() => _act(_repo.leaveLeague);

  Future<AppException?> _act(Future<ApiResult<BuanLeague>> Function() call) async {
    if (_busy) return null;
    _busy = true;
    notify();
    final r = await call();
    _busy = false;
    if (isDisposed) return null;
    switch (r) {
      case Success(:final data):
        _scope = data.scope;
        _districtId = data.districtId;
        _tier = null;
        state = ViewSuccess(_localize(data));
        unawaited(_readTotal());
        return null;
      case Failure(:final error):
        notify();
        return error;
    }
  }

  /// İlçe kapsamında seçili ilçe (varsayılan: kullanıcının ilçesi).
  String? get districtId => _districtId;

  @override
  Object? get memoKey => (_scope, _districtId, _tier);

  @override
  Future<ApiResult<BuanLeague>> fetch() async {
    final res = await _repo.leaderboard(
      scope: _scope,
      districtId: _scope == BuanLeagueScope.district ? districtId : null,
      tier: _tier,
    );
    return res.map(_localize);
  }

  Future<void> setScope(BuanLeagueScope s) async {
    if (s == _scope) return;
    _scope = s;
    _tier = null;
    // Uç kapalı: sayfa zaten kapanıyor, yeniden istenmez.
    if (soon) return notify();
    await load();
  }

  /// Kademe seç: başka kademe Genel'de salt okunur açılır, kişinin kendi kademesi (ya da null) kendi ligine döndürür.
  Future<void> setTier(int? order) async {
    final next = order == _ownTier ? null : order;
    if (next == _tier) return;
    _tier = next;
    _scope = BuanLeagueScope.global;
    await load();
  }

  Future<void> setDistrict(String id) async {
    if (id == districtId && _scope == BuanLeagueScope.district) return;
    _districtId = id;
    await load();
  }

  BuanLeague _localize(BuanLeague data) {
    _ladder = data.tiers;
    _own = data.ownTier;
    // Canlıda ilçe kişinin kendi ilçesidir (gezilemez); mock'ta seçim korunur.
    if (!data.districtBrowsable) _districtId = data.districtId;
    _districtId ??= data.districtId;
    final sorted = [...data.entries]..sort((a, b) => b.points.compareTo(a.points));
    var list = sorted.map((e) => e.copyWith(name: kvkkShortName(e.name))).toList();
    final localFiltered = data.scope != _scope;
    if (localFiltered) {
      final d = districtId;
      list = switch (_scope) {
        BuanLeagueScope.global => list,
        BuanLeagueScope.district => list.where((e) => d == null || e.districtId == d).toList(),
      };
      list = [for (var i = 0; i < list.length; i++) list[i].copyWith(rank: i + 1)];
    }
    final me = data.me?.copyWith(name: kvkkShortName(data.me!.name));
    final meRanked = list.where((e) => e.isMe).firstOrNull;
    return data.copyWith(entries: list, scope: _scope, me: localFiltered ? meRanked : (meRanked ?? me));
  }

  List<BuanLeagueEntry> get entries => state.dataOrNull?.entries ?? const [];

  /// Podyum: ilk üç (1., 2., 3. sırada).
  List<BuanLeagueEntry> get podium => entries.take(3).toList();
  List<BuanLeagueEntry> get rest => entries.skip(3).toList();
  BuanLeagueEntry? get me => state.dataOrNull?.me;

  /// Bölgeler yalnız Genel kapsamda anlamlıdır (lig grubu). En üst ligde yalnız düşme, en altta yalnız yükselme vardır.
  bool get showZones {
    final d = state.dataOrNull;
    return d != null && _scope == BuanLeagueScope.global && (d.promoteCount > 0 || d.relegateCount > 0);
  }

  LeagueZone? zoneOf(int rank) {
    final d = state.dataOrNull;
    if (d == null || !showZones) return null;
    if (d.serverZones) {
      final row = [...entries, ?me].where((e) => e.rank == rank).firstOrNull;
      return switch (row?.zone) {
        BuanLeagueZone.promotion => LeagueZone.promotion,
        BuanLeagueZone.relegation => LeagueZone.relegation,
        null => LeagueZone.safe,
      };
    }
    if (rank <= d.promoteCount) return LeagueZone.promotion;
    if (d.relegateCount > 0 && rank > entries.length - d.relegateCount) return LeagueZone.relegation;
    return LeagueZone.safe;
  }

  /// Bu satırın üstüne bölge başlığı çizilmeli mi? (podyum sonrası ilk satır ve bölge geçişleri)
  LeagueZone? zoneHeaderBefore(int index) {
    final list = rest;
    final z = zoneOf(list[index].rank);
    if (z == null) return null;
    if (index == 0) return z;
    return zoneOf(list[index - 1].rank) == z ? null : z;
  }

  bool get inPromotion => me != null && zoneOf(me!.rank) == LeagueZone.promotion;

  /// Seçili ilçenin adı ("Bursa dışı" kodu için null döner; ekran yerelleştirir, bkz. [isOutsideBursa]).
  String? get districtName {
    final d = state.dataOrNull;
    final id = districtId;
    if (d == null || id == null) return null;
    return d.districts.where((x) => x.id == id).firstOrNull?.name;
  }

  /// Sitenin "Bursa dışı" seçeneği.
  static bool isOutsideBursa(String id) => id == outsideBursaCode;
  static const outsideBursaCode = 'BURSA_DISI';
}
