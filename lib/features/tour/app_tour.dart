import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/di/locator.dart';
import '../../core/storage/cache_store.dart';
import '../../core/widgets/app_icons.dart';
import '../../l10n/l10n.dart';
import 'tour_target.dart';

/// Turun tek adımı: gösterilen yer + kısa başlık ve açıklama.
@immutable
class TourStep {
  const TourStep({required this.spot, required this.icon, required this.title, required this.body});

  final TourSpot spot;
  final String icon, title, body;
}

/// İlk girişte bir kez gösterilen tanıtım turu: ana sayfa, etkinlik başvurusu, fırsatlar, QR kart, BU'AN görevleri, profil.
abstract final class AppTour {
  /// Turun görüldüğünü tutan anahtar. `user.` öneki yok: çıkışta silinmez, cihazda bir kez gösterilir.
  /// Testte önceden yazılarak tur atlanır: `SharedPreferences.setMockInitialValues({AppTour.storeKey: true})`.
  static const storeKey = 'tour.main.v1';

  /// Tur ekrandayken true: panelden gelen popup turun üstüne açılmaz.
  static final ValueNotifier<bool> active = ValueNotifier(false);

  static CacheStore? get _store => sl.isRegistered<CacheStore>() ? sl<CacheStore>() : null;

  /// Depo yoksa (servis bulucu kurulmamış: widget testleri) tur gösterilmez.
  static bool get pending {
    final s = _store;
    return s != null && (_replay || !(s.readBool(storeKey) ?? false));
  }

  static bool _replay = false;

  /// Her [replay] çağrısında artar: ana kabuk turu yeniden beklemeye alır.
  static final ValueNotifier<int> replayRequests = ValueNotifier(0);

  /// Ayarlar'daki "Rehberi tekrar göster": ana sayfa öne gelince tur bir kez daha açılır. "Görüldü" kaydı değişmez.
  static void replay() {
    _replay = true;
    replayRequests.value++;
  }

  static void markSeen() {
    _replay = false;
    final s = _store;
    if (s != null) unawaited(s.writeBool(storeKey, value: true).then<void>((_) {}, onError: (Object _) {}));
  }

  /// Adımlar; ekranda yeri olmayan ([visible] false: gizli sekme, kaydırınca görünen kısayol) adım atlanır.
  /// [guest]: misafire Profil adımında giriş anlatılır.
  static List<TourStep> steps(AppLocalizations l, {required bool guest, required bool Function(TourSpot) visible}) => [
    TourStep(spot: TourSpot.home, icon: AppIcons.compass, title: l.tourHomeTitle, body: l.tourHomeBody),
    TourStep(spot: TourSpot.events, icon: AppIcons.calendar, title: l.tourEventsTitle, body: l.tourEventsBody),
    TourStep(spot: TourSpot.opportunities, icon: AppIcons.tag, title: l.tourOpportunitiesTitle, body: l.tourOpportunitiesBody),
    TourStep(spot: TourSpot.card, icon: AppIcons.qr, title: l.tourCardTitle, body: guest ? l.tourCardBodyGuest : l.tourCardBody),
    TourStep(spot: TourSpot.buan, icon: AppIcons.buanTab, title: l.tourBuanTitle, body: l.tourBuanBody),
    TourStep(
      spot: TourSpot.profile,
      icon: AppIcons.user,
      title: l.tourProfileTitle,
      body: guest ? l.tourProfileBodyGuest : l.tourProfileBody,
    ),
  ].where((s) => visible(s.spot)).toList();
}
