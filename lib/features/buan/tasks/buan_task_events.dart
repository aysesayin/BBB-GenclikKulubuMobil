import 'package:flutter/foundation.dart';

/// Bir BU'AN görevi sunucuda ilerlediğinde (tamamlandı, çark çevrildi, adım/giriş bildirildi, QR ile geliş) ateşlenir.
/// Görev listesi ve bakiye gösteren ekranlar ([BuanViewModel] ve benzerleri) dinler, sessizce yeniden yükler; kullanıcı
/// geri döndüğünde eski "Yapılabilir" durumu ya da eski bakiye görünmez.
abstract final class BuanTaskEvents {
  static final ValueNotifier<int> _version = ValueNotifier<int>(0);

  /// Her değişiklikte bir artar; dinleyiciler yalnız değişimin olduğunu bilir.
  static ValueListenable<int> get changes => _version;

  /// Görev durumu ya da bakiye sunucuda değişti.
  static void changed() => _version.value++;
}
