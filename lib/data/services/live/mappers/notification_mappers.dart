import '../../../models/home/app_link.dart';
import '../../../models/notifications/app_notification.dart';

/// Canlı `BildirimOzeti` → [AppNotification].
/// `{bildirimId, olayKodu, kanal, alici, baslik, icerik, durum, iletimDurumu, acildiMi, gonderilmeTarihi, olusturmaAni,
///   hedefTipi?, hedefId?}`.
abstract final class NotificationMappers {
  // PUSH yok: sunucu her uygulama içi bildirimin push kopyasını ayrı satır yazar; listede iki kez görünmesin.
  static const inAppChannels = {'UYGULAMA_ICI'};

  /// `hedefTipi` → mobil [AppLink] türü (`features/home/home_links.dart`). ANKET → anket listesi (hedefId'nin gönderim
  /// kimliği olduğu belgelenmediği için forma değil listeye açılır).
  static const linkTypes = {
    'PROGRAM': 'event',
    'KAYIT': 'applications',
    'ODEME': 'applications',
    'TICKET': 'support',
    'ANKET': 'surveys',
  };

  /// `hedefBaglanti` (site içi göreli yol) → [AppLink] türü; bilinmeyen yol yok sayılır.
  static const targetLinks = {
    '/hesabim/basvurular': 'applications',
    '/hesabim/destek': 'support',
    '/hesabim/puan': 'points', // Puan hareketleri (BU'AN + program tamamlama)
    '/buan': 'buan',
    '/hesabim/hediyelerim': 'myGifts',
    '/hesabim/kuponlar': 'coupons',
    '/hesabim/bakiye': 'coupons',
    '/hesabim/indirim': 'discounts',
    // Genel duyuru (GENEL_DUYURU): yöneticinin panelde seçtiği liste sayfası.
    '/etkinlikler': 'events',
    '/programlar': 'home', // sitedeki program listesi; mobilde Keşfet
    '/firsatlar': 'opportunities',
    '/duyurular': 'announcements',
    // Favori fırsat hatırlatmaları (FIRSAT_FAVORI_BITIYOR, FIRSAT_FAVORI_STOK_AZ): `?tur=firsat` sekmesi.
    '/hesabim/favoriler': 'favorites',
    '/hesabim/aidatlar': 'dues',
    '/hesabim/sinav-sonuclari': 'examResults', // SINAV_SONUCU_ACIKLANDI
    // Çocuk profili olayları (`COCUK_*`, mobil-cocuk-profili §7): Çocuklarım (parametre yok).
    '/hesabim/cocuk': 'children',
  };

  /// Sorgudaki sekme değeri taşınan hedefler: Başvurularım `?durum=`, Favorilerim `?tur=`.
  static const _tabParams = {'applications': 'durum', 'favorites': 'tur'};

  /// Sunucunun hedef bağlantı yazmadığı olaylar (`olayKodu`) → [AppLink] türü. Kayıt belgesi kararları (proje kararı
  /// 0013) sitede bağlantısız gelir; mobilde Başvurularım'a açılır (belge orada yeniden yüklenir). Antrenman üye onayı
  /// (GK-038) da bağlantısızdır: bekleyen kayıt, hatırlatması ve kabulden sonraki "kayıt onaylandı" Aidatlarım'a açılır
  /// (kart orada; metin "Aidatlarım sayfasında onaylayın" der).
  static const eventLinks = {
    'KAYIT_BELGE_INCELEMEDE': 'applications',
    'KAYIT_BELGE_UYGUN': 'applications',
    'KAYIT_BELGE_GERI_CEVRILDI': 'applications',
    'ANTRENMAN_ONAY_BEKLIYOR': 'dues',
    'ANTRENMAN_ONAY_HATIRLATMA': 'dues',
    'ANTRENMAN_ESLESTI': 'dues',
    // Sistemin iptal ettiği ödenmiş kaydın iadesi personel onayında (GK-043); sunucu `?durum=iptal-iade` hedefini yazar.
    'IADE_INCELEMEDE': 'applications',
  };

  /// Önce `hedefBaglanti`, yoksa eski `hedefTipi/hedefId`, o da yoksa olay kodu → [AppLink]; bilinmeyen / boş hedef →
  /// null. Kimlik yalnız detay hedefinde (PROGRAM) ve Başvurularım sekmesinde (`?durum=iptal-iade`: iptal ve iade
  /// bildirimleri) taşınır.
  static AppLink? link(Map<String, dynamic> j) {
    final raw = _s(j['hedefBaglanti']).split('#').first;
    final path = raw.split('?').first;
    final clean = path.length > 1 && path.endsWith('/') ? path.substring(0, path.length - 1) : path;
    if (targetLinks[clean] case final t?) {
      final param = _tabParams[t];
      final tab = param == null ? null : Uri.tryParse(raw)?.queryParameters[param];
      return AppLink(type: t, id: tab == null || tab.isEmpty ? null : tab);
    }
    // Fırsat detayı sitedeki adresle (`/firsatlar/{slug}`).
    final segments = [...?Uri.tryParse(clean)?.pathSegments.where((s) => s.isNotEmpty)];
    if (segments.length == 2 && segments.first == 'firsatlar') return AppLink(type: 'opportunitySlug', id: segments[1]);
    final type = linkTypes[_s(j['hedefTipi']).toUpperCase()];
    if (type == null) {
      final byEvent = eventLinks[_s(j['olayKodu']).toUpperCase()];
      return byEvent == null ? null : AppLink(type: byEvent);
    }
    final id = _s(j['hedefId']);
    return AppLink(type: type, id: type == 'event' && id.isNotEmpty ? id : null);
  }

  /// Canlıda bildirim kanal bazlı loglanır (SMS, e-posta, push…). Aynı olay birden çok kanalda
  /// yazılabildiği için uygulama içi / push kayıtları öncelenir; hiç yoksa tüm kanallar gösterilir.
  // TODO(varsayım): sunucu "bildirim merkezi" ayrımı yapmıyor; kanal filtresi istemcide.
  static List<Map<String, dynamic>> preferInApp(List<Map<String, dynamic>> all) {
    final inApp = all.where((j) => inAppChannels.contains(j['kanal'])).toList();
    return inApp.isEmpty ? all : inApp;
  }

  /// [readIds]: sunucu "okundu" ucu henüz yoksa yerelde işaretlenen kimlikler.
  static AppNotification notification(Map<String, dynamic> j, {Set<String> readIds = const {}}) {
    final id = _s(j['bildirimId']);
    final code = j['olayKodu'] as String?;
    final cat = category(code);
    final body = _s(j['icerik']).trim();
    final title = (j['baslik'] as String?)?.trim();
    return AppNotification(
      id: id,
      category: cat,
      title: title != null && title.isNotEmpty ? title : _firstLine(body),
      body: body,
      createdAt: _date(j['gonderilmeTarihi']) ?? _date(j['olusturmaAni']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      unread: j['acildiMi'] != true && !readIds.contains(id),
      icon: eventIcons[(code ?? '').toUpperCase()] ?? _icon[cat]!,
      tone: _tone[cat]!,
      link: link(j),
    );
  }

  /// Olaya özgü ikon (`HomeIcons` anahtarı); yoksa kategorinin ikonu. Çocuk profili olayları (`COCUK_*`, veliye;
  /// metin sunucudan gelir).
  static const eventIcons = {
    'COCUK_CIHAZ_BAGLANDI': 'phone',
    'COCUK_PROFIL_CIKIS': 'logout',
    'COCUK_PIN_HATALI': 'lock',
    'COCUK_CIKIS_ISTEGI': 'bell',
    'COCUK_FIRSAT_KODU': 'tag',
    'COCUK_HEDIYE_ALDI': 'gift',
    'COCUK_PUANI_KULLANILDI': 'coin',
    'COCUK_IZIN_DEGISTI': 'settings',
    'COCUK_HAFTALIK_OZET': 'child',
    // Antrenman üye onayı (GK-038).
    'ANTRENMAN_ONAY_BEKLIYOR': 'bell',
    'ANTRENMAN_ONAY_HATIRLATMA': 'bell',
    'ANTRENMAN_ESLESTI': 'calendar',
  };

  /// `olayKodu` (ör. `kayit.onaylandi`, `bekleme.teklif`, `odeme.basarili`, `duyuru.genel`) → kategori.
  static NotificationCategory category(String? code) {
    final c = (code ?? '').toLowerCase();
    // Çocuk profili olayları: fırsat kodu fırsatlarda, hediye ve puan kazanımda, öbürleri duyuruda.
    if (c.startsWith('cocuk_')) {
      if (c == 'cocuk_firsat_kodu') return NotificationCategory.opportunity;
      if (c == 'cocuk_hediye_aldi' || c == 'cocuk_puani_kullanildi') return NotificationCategory.earn;
      return NotificationCategory.announcement;
    }
    if (c.contains('kayit') ||
        c.contains('rezervasyon') ||
        c.contains('bekleme') ||
        c.contains('odeme') ||
        c.contains('iade') ||
        c.contains('iptal_talebi')) {
      return NotificationCategory.reservation;
    }
    if (c.contains('program') || c.contains('ders') || c.contains('etkinlik') || c.contains('telafi')) {
      return NotificationCategory.event;
    }
    // Fırsat olayları (FIRSAT_FAVORI_BITIYOR, FIRSAT_FAVORI_STOK_AZ …) fırsat ikonuyla.
    if (c.contains('kupon') || c.contains('indirim') || c.contains('kampanya') || c.startsWith('firsat')) {
      return NotificationCategory.opportunity;
    }
    if (c.startsWith('buan') || c.contains('hediye')) return NotificationCategory.earn;
    return NotificationCategory.announcement;
  }

  static const _icon = {
    NotificationCategory.earn: 'coin',
    NotificationCategory.opportunity: 'tag',
    NotificationCategory.event: 'calendar',
    NotificationCategory.reservation: 'ticket',
    NotificationCategory.announcement: 'megaphone',
  };
  static const _tone = {
    NotificationCategory.earn: 4,
    NotificationCategory.opportunity: 1,
    NotificationCategory.event: 2,
    NotificationCategory.reservation: 3,
    NotificationCategory.announcement: 5,
  };

  static String _firstLine(String s) {
    final line = s.split('\n').first.trim();
    return line.length <= 80 ? line : '${line.substring(0, 77)}…';
  }

  static String _s(Object? v) => v == null ? '' : v.toString();

  /// Sunucu anı UTC'dir (`…Z`); liste saati ve Bugün / Dün ayrımı telefonun yerel saatine göre.
  static DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
}
