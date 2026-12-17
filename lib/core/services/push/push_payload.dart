import '../../../data/models/home/app_link.dart';
import '../../../data/services/live/mappers/notification_mappers.dart';
import '../../../features/home/home_links.dart';
import '../../router/routes.dart';

/// Push'un `data` alanı. Sunucu sözleşmesi (backend `docs/entegrasyon/mobil-bildirim.md` §7):
///
/// `{bildirimId, olayKodu?, hedefBaglanti?}`: hepsi metin. Bildirim önce `bildirimlerim`'e yazılır, push yalnız
/// haber verir; `bildirimId` oradaki satırın kimliğidir. İçerik (tutar, kod, kişi bilgisi) payload'a konmaz.
/// Eski taslak `hedefTipi/hedefId` de okunur.
class PushPayload {
  const PushPayload({this.notificationId, this.route});

  factory PushPayload.fromData(Map<String, dynamic> data) {
    final id = data['bildirimId']?.toString();
    final link = NotificationMappers.link(data);
    return PushPayload(
      notificationId: id == null || id.isEmpty ? null : id,
      route: routeForTarget(data['hedefBaglanti']?.toString()) ??
          (link == null ? null : routeForLink(link)) ??
          Routes.notifications,
    );
  }

  /// Sunucunun site yolu (`hedefBaglanti`) → mobil ekran; tanınmayan yol → null (bildirim merkezi açılır). Sorgu
  /// yalnız Başvurularım'da okunur: `?durum=` açılacak sekmedir (iptal ve iade bildirimleri `iptal-iade`).
  static String? routeForTarget(String? path) {
    if (path == null || path.isEmpty) return null;
    final noFragment = path.split('#').first;
    final clean = noFragment.split('?').first;
    final route = _targets[clean.endsWith('/') && clean.length > 1 ? clean.substring(0, clean.length - 1) : clean];
    if (route != Routes.applications) return route;
    return routeForLink(AppLink(type: 'applications', id: Uri.tryParse(noFragment)?.queryParameters['durum']));
  }

  static const _targets = {
    '/hesabim/basvurular': Routes.applications,
    '/hesabim/destek': Routes.support,
    '/hesabim/puan': Routes.points,
    '/buan': Routes.buan,
    '/hesabim/hediyelerim': Routes.myGifts,
    '/hesabim/kuponlar': Routes.coupons,
    '/hesabim/bakiye': Routes.coupons, // bakiyeye iade (IADE_BAKIYEYE_EKLENDI); bakiye Kuponlarım'da
    '/hesabim/indirim': Routes.discounts,
    // Genel duyuru (GENEL_DUYURU): yöneticinin panelde seçtiği liste sayfası.
    '/etkinlikler': Routes.events,
    '/programlar': Routes.home, // sitedeki program listesi; mobilde Keşfet
    '/firsatlar': Routes.opportunities,
    '/duyurular': Routes.announcements,
  };

  /// Bildirim merkezi kaydının kimliği (açılınca okundu yapılır).
  final String? notificationId;

  /// Dokununca açılacak ekran; hedefi olmayan / tanınmayan bildirim → bildirim merkezi.
  final String? route;
}
