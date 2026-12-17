import 'dart:async';

import '../../../../core/utils/haptics.dart';

/// Oyunların dokunsal geri bildirimi: her oyunda aynı olay aynı şiddette titrer (tasarım sistemi §7, [Haptics]).
///
/// Hepsi "ateşle ve unut": beklenmez, hata fırlatmaz. Platform kanalı yanıt vermese de (widget testi) ya da hata verse
/// de (web, titreşimsiz cihaz) oyun akışı etkilenmez.
abstract final class GameFeedback {
  /// Düğmeye / karoya dokunuş (hafif).
  static void tap() => _fire(Haptics.light);

  /// Seçim değişti: karo seçildi ya da bırakıldı, harf yazıldı.
  static void select() => _fire(Haptics.selection);

  /// Doğru cevap, bulunan grup, yerine oturan parça (orta).
  static void correct() => _fire(Haptics.medium);

  /// Yanlış cevap (titreşim); görselde [GameShake] ile birlikte kullanılır.
  static void wrong() => _fire(Haptics.error);

  /// Oyun kazanıldı (güçlü). Yalnız bitiş anında bir kez çağrılır; biten güne yeniden girildiğinde çağrılmaz.
  static void win() => _fire(Haptics.heavy);

  static void _fire(Future<void> Function() haptic) {
    try {
      unawaited(haptic().then<void>((_) {}, onError: (Object _) {}));
    } on Object {
      // Platform yok (test, web): sessizce geç.
    }
  }
}
