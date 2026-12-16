import '../../../core/base/base_view_model.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/ui_prefs_controller.dart';

/// A0 · Görünüm tercihi: Normal ya da Kolay görünüm seçilir (ilk açılışta ve Ayarlar › Ekran görünümü'nden). Seçim
/// ekranda bekler, "Devam" / "Kaydet" ile [UiPrefsController.setEasyMode]'a yazılır (cihazda saklanır).
class AppearanceViewModel extends BaseViewModel {
  AppearanceViewModel(this._prefs) : _easy = _prefs.easyMode;

  final UiPrefsController _prefs;
  bool _easy;

  /// Seçili kart: true → Kolay, false → Normal. Başlangıçta kayıtlı tercih (ilk açılışta Normal).
  bool get easy => _easy;

  void select({required bool easy}) {
    if (easy == _easy) return;
    _easy = easy;
    notify();
  }

  /// Seçimi kaydeder ve sonraki ekranı verir: Normal → tanıtım hikâyesi; Kolay → doğrudan karşılama (sade hâli var).
  /// Hikâye kinetik başlık, dokunmalı coin ve sabit yerleşimli metinle Kolay Moda uygun değil (büyük yazı haritanın
  /// altında kalır); Kolay Mod Keşfet'te de hikâyeleri gizler.
  Future<String> confirm() async {
    await save();
    return _easy ? Routes.welcome : Routes.onboarding;
  }

  /// Seçimi kaydeder (Ayarlar › Ekran görünümü'nden açıldığında "Kaydet").
  Future<void> save() => _prefs.setEasyMode(_easy);
}
