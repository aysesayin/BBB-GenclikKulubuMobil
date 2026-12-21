import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../data/models/profile/child_access.dart';
import '../../data/services/live/mappers/child_access_mapper.dart';
import '../network/api_result.dart';
import '../network/app_exception.dart';
import '../network/interceptors/child_access_interceptor.dart';
import '../storage/cache_store.dart';
import 'session_controller.dart';

/// Oturumun çocuk profili erişimi (`GET profil/erisim`): menü, sekmeler ve rota koruması buna bakar
/// (`ChildAccessPolicy`, `ChildAccessScope`).
///
/// Yenileme: girişte ve `restore`'da (oturum açık hâle gelince), uygulama ön plana dönünce ve bir istek 403
/// `cocuk.izin_kapali` alınca ([onPermissionOff]). Çıkışta silinir.
///
/// **Son bilinen erişim:** başarılı okuma kişiye bağlı olarak [CacheStore]'a yazılır (`user.` öneki: çıkışta silinir).
/// Açılışta (restore) önce o değer kullanılır, yetişkin menüsü bir an bile çizilmez; sonra sunucudan yenilenir.
/// Geçici hatada (ağ, zaman aşımı, 5xx, 429) son bilinen erişim korunur. Yalnız uç yoksa (eski sunucu, 404) ya da hiç
/// bilinen erişim yoksa [ChildAccess.adult] geçerlidir; asıl karar her istekte sunucudadır.
///
/// B2: [access]`.logoutApprovalRequired` true ise "Çıkış yap" PIN/veli onayı ekranını açar (`ChildSignOutFlow`).
class ChildAccessController extends ChangeNotifier {
  ChildAccessController({
    required SessionController session,
    required Future<ApiResult<ChildAccess>> Function() fetch,
    CacheStore? cache,
    Duration permissionOffCooldown = const Duration(seconds: 3),
    DateTime Function()? clock,
  }) : _session = session,
       _fetch = fetch,
       _cache = cache,
       _cooldown = permissionOffCooldown,
       _clock = clock ?? DateTime.now;

  /// Son bilinen erişim (`{owner, access}`); `user.` öneki çıkışta (`clearApiCache`) silinir.
  static const cacheKey = 'user.child_access';

  final SessionController _session;
  final CacheStore? _cache;
  final Future<ApiResult<ChildAccess>> Function() _fetch;
  final Duration _cooldown;
  final DateTime Function() _clock;

  ChildAccess _access = ChildAccess.adult;

  /// Bu hesap için sunucudan (ya da önbellekten) okunmuş bir erişim var: geçici hatada o korunur.
  bool _known = false;
  AppLifecycleListener? _lifecycle;
  String? _owner; // erişimin ait olduğu hesap (oturum değişince eski yanıt yazılmaz)
  Future<void>? _inFlight;
  bool _again = false;
  DateTime? _lastPermissionOff;
  bool _disposed = false;

  ChildAccess get access => _access;
  bool get isChild => _access.isChild;
  bool allows(ChildPermission p) => _access.allows(p);

  /// Oturumu ve ön plana dönüşü dinlemeye başlar; oturum açıksa hemen okur.
  void start({bool listenLifecycle = true}) {
    _session.addListener(_onSession);
    if (listenLifecycle) _lifecycle = AppLifecycleListener(onResume: () => unawaited(refresh()));
    _onSession();
  }

  void _onSession() {
    final owner = _session.isAuthenticated ? _session.user?.id ?? '' : null;
    if (owner == _owner) return;
    _owner = owner;
    _known = false;
    if (owner == null) {
      _set(ChildAccess.adult);
    } else {
      // Başka hesapla giriş: önceki kişinin erişimi bir an bile kullanılmaz; aynı kişinin son bilinen erişimi
      // (açılış) hemen kullanılır.
      final cached = _readCache(owner);
      _known = cached != null;
      _set(cached ?? ChildAccess.adult);
      unawaited(refresh());
    }
  }

  ChildAccess? _readCache(String owner) {
    try {
      final j = _cache?.readJson(cacheKey);
      final access = j?['access'];
      if (j == null || j['owner'] != owner || access is! Map) return null;
      return ChildAccessMapper.fromJson(access.cast<String, dynamic>());
    } on Object catch (e) {
      debugPrint('[child-access] cache: $e');
      return null;
    }
  }

  Future<void> _writeCache(String owner, ChildAccess access) async {
    try {
      await _cache?.writeJson(cacheKey, {'owner': owner, 'access': ChildAccessMapper.toJson(access)});
    } on Object catch (e) {
      debugPrint('[child-access] cache: $e');
    }
  }

  /// Hata sonrası erişim: uç yok (404) → yetişkin; geçici hata → son bilinen erişim, o da yoksa yetişkin.
  ChildAccess _afterError(AppException? error) => error is NotFoundException || !_known ? ChildAccess.adult : _access;

  /// Erişimi sunucudan yeniden okur. Süren okuma varsa bittikten sonra bir kez daha okunur (403 sonrası güncel durum).
  /// Hata fırlatmaz.
  Future<void> refresh() {
    if (_session.isGuest) {
      _set(ChildAccess.adult);
      return Future.value();
    }
    if (_inFlight != null) {
      _again = true;
      return _inFlight!;
    }
    return _inFlight = _run().whenComplete(() => _inFlight = null);
  }

  Future<void> _run() async {
    do {
      _again = false;
      final owner = _owner;
      final ApiResult<ChildAccess> result;
      try {
        result = await _fetch();
      } on Object catch (e) {
        debugPrint('[child-access] $e');
        if (_owner == owner && !_session.isGuest) _set(_afterError(null));
        continue;
      }
      // Okuma sürerken çıkış yapıldı ya da başka hesapla girildi: yanıt yazılmaz.
      if (_owner != owner || _session.isGuest) return;
      switch (result) {
        case Success(:final data):
          _known = true;
          _set(data);
          if (owner != null) await _writeCache(owner, data);
        case Failure(:final error):
          final next = _afterError(error);
          if (error is NotFoundException) {
            _known = false;
            await _cache?.remove(cacheKey);
          }
          _set(next);
      }
    } while (_again && !_disposed);
  }

  /// Bir istek 403 `cocuk.izin_kapali` aldı (ağ katmanı çağırır): veli bölümü kapattı, menü yenilenir. Aynı anda
  /// gelen 403'ler tek okumaya iner ([permissionOffCooldown] içinde bir kez).
  void onPermissionOff() {
    final now = _clock();
    final last = _lastPermissionOff;
    if (last != null && now.difference(last) < _cooldown) return;
    _lastPermissionOff = now;
    unawaited(refresh());
  }

  /// Kullanıcının başlattığı işlem (GET dışı) çocuk kısıtı 403'ü aldı: kabuk "Velinin işi" kutusunu açar
  /// (`ChildRestrictionListener`; site `CocukKisitDiyalogu`). Sayfa yüklemeleri (GET) kutu açmaz: ekran kendi hata
  /// durumunu gösterir, yol koruması zaten kapalı sayfaya sokmaz. Yetişkinde hiç dolmaz.
  final restriction = ValueNotifier<ChildRestriction?>(null);

  /// Ağ katmanı çağırır ([ChildAccessInterceptor.onRestricted]).
  void onRestricted(ChildRestriction r) {
    if (_disposed || r.method == 'GET' || !_access.isChild) return;
    // Aynı kısıt arka arkaya gelse de dinleyen tetiklensin: önce boşaltılır.
    restriction.value = null;
    restriction.value = r;
  }

  void _set(ChildAccess next) {
    if (_disposed || next == _access) return;
    _access = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    restriction.dispose();
    _session.removeListener(_onSession);
    _lifecycle?.dispose();
    super.dispose();
  }
}

/// Ekranların erişimi okuduğu kapsam (uygulama kökünde, `MaterialApp`'in üstünde). Değişince bağlı ekranlar yeniden
/// çizilir. Kapsam yoksa (ekran testleri) yetişkin.
class ChildAccessScope extends InheritedNotifier<ChildAccessController> {
  const ChildAccessScope({super.key, required ChildAccessController controller, required super.child}) : super(notifier: controller);

  /// Geçerli erişim; [context] değişimi dinler.
  static ChildAccess of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ChildAccessScope>()?.notifier?.access ?? ChildAccess.adult;

  /// Geçerli erişim, dinlemeden (dokunma işleyicileri gibi build dışı yerler için).
  static ChildAccess read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ChildAccessScope>()?.notifier?.access ?? ChildAccess.adult;
}
