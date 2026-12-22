import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../storage/cache_store.dart';
import 'app_spacing.dart';

/// "Kolay Mod": ileri yaş / düşük teknoloji okuryazarlığı için sadeleştirilmiş arayüz.
/// Açıkken: yazı %20 büyük, animasyonlar kapalı, dokunma hedefleri 56 px,
/// Keşfet'te yalnız 5 büyük kısayol, hikâye/karusel gizli, menüler kısaltılmış.
/// Ayarlar → Görünüm'den açılır; cihazda saklanır.
///
/// Erişilebilirlik tercihleri (WCAG 2.2.1 / 2.2.2, Ayarlar → Görünüm), Kolay Moddan bağımsız:
/// - [reduceMotion]: kayan kartlar, döngüsel süs animasyonları ve geçişler durur (telefonun "hareketi azalt"
///   ayarıyla aynı etki: `context.reduceMotion`).
/// - [keepMessages]: düğmeli mesajlar (ör. "Geri al", "Öde") süre dolunca kapanmaz; kişi kapatır.
class UiPrefsController extends ChangeNotifier {
  UiPrefsController(this._cache)
      : _easy = _cache.readBool(_key) ?? false,
        _reduceMotion = _cache.readBool(_reduceMotionKey) ?? false,
        _keepMessages = _cache.readBool(_keepMessagesKey) ?? false;

  static const _key = 'pref.easyMode';
  static const _reduceMotionKey = 'pref.reduceMotion';
  static const _keepMessagesKey = 'pref.keepMessages';
  final CacheStore _cache;
  bool _easy, _reduceMotion, _keepMessages;

  bool get easyMode => _easy;
  bool get reduceMotion => _reduceMotion;
  bool get keepMessages => _keepMessages;

  /// Kolay modda metin ölçeği.
  double get textScale => _easy ? 1.2 : 1.0;

  Future<void> setEasyMode(bool value) async {
    if (value == _easy) return;
    _easy = value;
    notifyListeners();
    await _cache.writeBool(_key, value: value);
  }

  Future<void> setReduceMotion(bool value) async {
    if (value == _reduceMotion) return;
    _reduceMotion = value;
    notifyListeners();
    await _cache.writeBool(_reduceMotionKey, value: value);
  }

  Future<void> setKeepMessages(bool value) async {
    if (value == _keepMessages) return;
    _keepMessages = value;
    notifyListeners();
    await _cache.writeBool(_keepMessagesKey, value: value);
  }
}

/// Uygulamanın yazı ölçeği ve hareket ayarı (MaterialApp.builder'da tüm sayfaları sarar).
///
/// - Yazı: telefonun yazı boyutu %200'e kadar izlenir (WCAG 1.4.4). Kolay Mod en az %120 verir.
/// - Hareket: telefonda "hareketi azalt", Kolay Mod ya da Ayarlar'daki "Hareketleri azalt" →
///   `MediaQuery.disableAnimations` (→ `context.reduceMotion`).
class AppMediaScope extends StatelessWidget {
  const AppMediaScope({super.key, required this.child});

  final Widget child;

  /// Telefonun yazı ölçeğinin izlendiği üst sınır.
  static const maxTextScale = 2.0;

  /// Kolay Modun en küçük yazı ölçeği.
  static const easyMinTextScale = 1.2;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final prefs = context.watch<UiPrefsController>();
    final base = mq.textScaler.clamp(maxScaleFactor: maxTextScale);
    final scaler = prefs.easyMode
        ? TextScaler.linear((base.scale(1) * prefs.textScale).clamp(easyMinTextScale, maxTextScale))
        : base;
    return MediaQuery(
      data: mq.copyWith(
        textScaler: scaler,
        disableAnimations: mq.disableAnimations || prefs.easyMode || prefs.reduceMotion,
      ),
      child: child,
    );
  }
}

extension EasyModeX on BuildContext {
  /// Widget'lar düzen kararı için: `if (context.easyMode) …`. Yeniden çizim için watch eder.
  bool get easyMode => select<UiPrefsController, bool>((c) => c.easyMode);

  /// Kolay modda büyük dokunma hedefi (56) / normalde 48 (AppSpacing.minTouch).
  double get touchTarget => easyMode ? 56 : AppSpacing.minTouch;

  /// Düğmeli süreli mesaj (snackbar, bildirim kartı) süre dolunca kapanmasın mı (WCAG 2.2.1)? Ekran okuyucu
  /// açıkken, Kolay Modda ya da Ayarlar'da "Mesajlar kendiliğinden kapanmasın" seçiliyken true. Olay anında okunur
  /// (build dışında da çağrılabilir); sağlayıcı olmayan testte yalnız ekran okuyucuya bakar.
  bool get keepMessagesOpen {
    if (MediaQuery.maybeAccessibleNavigationOf(this) ?? false) return true;
    final prefs = Provider.of<UiPrefsController?>(this, listen: false);
    return prefs != null && (prefs.keepMessages || prefs.easyMode);
  }
}
