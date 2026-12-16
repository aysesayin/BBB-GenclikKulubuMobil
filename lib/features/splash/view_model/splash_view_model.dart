import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/utils/app_version.dart';
import '../../../data/repositories/app_repository.dart';

enum SplashPhase { loading, maintenance, updateRequired, ready }

/// A1 · Açılış: oturumu geri yükler + uzak yapılandırmayı çeker, sonra
/// gidilecek yolu belirler: onboarding görülmediyse görünüm tercihi (sonra hikâye), üye ise Keşfet,
/// değilse karşılama. Bakım modunda bekleme ekranı; kurulu sürüm yapılandırmadaki
/// en düşük sürümün altındaysa zorunlu güncelleme ekranı (bakım önceliklidir).
class SplashViewModel extends BaseViewModel {
  /// [installedVersion]: kurulu sürüm kaynağı (testte sahte; varsayılan [platformVersion]).
  /// [prefetchHome]: Keşfet akışını önceden ister; üye Keşfet'e gidecekse animasyon sürerken çağrılır.
  SplashViewModel(this._session, this._app, {Future<String> Function()? installedVersion, void Function()? prefetchHome})
    : _installedVersion = installedVersion ?? platformVersion,
      _prefetchHome = prefetchHome;

  final SessionController _session;
  final AppRepository _app;
  final Future<String> Function() _installedVersion;
  final void Function()? _prefetchHome;
  bool _prefetched = false;

  /// Kurulu sürüm, derleme numarası olmadan (`pubspec` `version: 1.0.0+1` → "1.0.0").
  static Future<String> platformVersion() async => (await PackageInfo.fromPlatform()).version;

  SplashPhase _phase = SplashPhase.loading;
  SplashPhase get phase => _phase;

  String? _destination;

  /// [phase] `ready` olduğunda gidilecek yol.
  String? get destination => _destination;

  String? _maintenanceMessage;

  /// Panelden gelen bakım mesajı (yoksa görünüm genel metni gösterir).
  String? get maintenanceMessage => _maintenanceMessage;

  String _storeUrl = '';

  /// Zorunlu güncellemede açılacak mağaza adresi; boşsa görünüm buton göstermez.
  String get storeUrl => _storeUrl;

  Future<void> start() async {
    _phase = SplashPhase.loading;
    notify();
    final restoring = _session.restore();
    final installing = _readInstalledVersion();
    final configuring = _app.fetchConfig();
    await restoring;
    // Animasyon (2,2 sn) boşa geçmesin: Keşfet'e gidecek üyenin akışı şimdiden istenir, Keşfet açılınca hazır olur.
    if (!_prefetched && _session.onboardingSeen && _session.isAuthenticated) {
      _prefetched = true;
      _prefetchHome?.call();
    }
    final config = await configuring;
    final installed = await installing;
    if (isDisposed) return;

    final maintenance = switch (config) {
      Failure(:final MaintenanceException error) => (true, error.serverMessage),
      _ => (false, null),
    };
    final current = config.dataOrNull ?? _app.current;
    if (maintenance.$1 || current.maintenance) {
      _maintenanceMessage = maintenance.$2 ?? current.maintenanceMessage;
      _phase = SplashPhase.maintenance;
      notify();
      return;
    }
    // Kurulu sürüm okunamazsa (null) kullanıcı engellenmez.
    if (installed != null && AppVersion.isBelow(installed, current.minVersion)) {
      _storeUrl = current.storeUrl;
      _phase = SplashPhase.updateRequired;
      notify();
      return;
    }
    // İlk açılış: önce görünüm tercihi (Normal / Kolay), oradan tanıtım hikâyesi.
    _destination = !_session.onboardingSeen
        ? Routes.appearance
        : (_session.isAuthenticated ? Routes.home : Routes.welcome);
    _phase = SplashPhase.ready;
    notify();
  }

  /// Yapılandırmayla paralel okunur; hata fırlatmaz (okunamazsa null).
  Future<String?> _readInstalledVersion() async {
    try {
      return await _installedVersion();
    } on Object {
      return null;
    }
  }
}
