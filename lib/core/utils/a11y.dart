import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

/// Ekran okuyucu yardımcıları (WCAG 4.1.3 durum mesajları).
extension AnnounceX on BuildContext {
  /// Ekranda beliren ama odak almayan sonucu ekran okuyucuya söyletir ("3 sonuç", "Kupon eklendi", "Süre doluyor").
  /// Snackbar ve `Semantics(liveRegion: true)` zaten okunur; bunları ikinci kez duyurmayın.
  void announce(String message) {
    if (message.isEmpty || !mounted) return;
    SemanticsService.sendAnnouncement(View.of(this), message, Directionality.of(this));
  }
}
