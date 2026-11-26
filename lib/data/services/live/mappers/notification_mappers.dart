import '../../../models/notifications/app_notification.dart';

/// Canlı `BildirimOzeti` → [AppNotification].
/// `{bildirimId, olayKodu, kanal, alici, baslik, icerik, durum, iletimDurumu, acildiMi, gonderilmeTarihi, olusturmaAni}`.
abstract final class NotificationMappers {
  static const inAppChannels = {'UYGULAMA_ICI', 'PUSH'};

  /// Canlıda bildirim kanal bazlı loglanır (SMS, e-posta, push…). Aynı olay birden çok kanalda
  /// yazılabildiği için uygulama içi / push kayıtları öncelenir; hiç yoksa tüm kanallar gösterilir.
  // TODO(varsayım): sunucu "bildirim merkezi" ayrımı yapmıyor; kanal filtresi istemcide.
  static List<Map<String, dynamic>> preferInApp(List<Map<String, dynamic>> all) {
    final inApp = all.where((j) => inAppChannels.contains(j['kanal'])).toList();
    return inApp.isEmpty ? all : inApp;
  }

  /// [readIds]: canlıda "okundu" ucu olmadığından yerelde işaretlenen kimlikler.
  static AppNotification notification(Map<String, dynamic> j, {Set<String> readIds = const {}}) {
    final id = _s(j['bildirimId']);
    final cat = category(j['olayKodu'] as String?);
    final body = _s(j['icerik']).trim();
    final title = (j['baslik'] as String?)?.trim();
    return AppNotification(
      id: id,
      category: cat,
      title: title != null && title.isNotEmpty ? title : _firstLine(body),
      body: body,
      createdAt: _date(j['gonderilmeTarihi']) ?? _date(j['olusturmaAni']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      unread: j['acildiMi'] != true && !readIds.contains(id),
      icon: _icon[cat]!,
      tone: _tone[cat]!,
      // Olay kodundan rota hedefi türetilmiyor: bağlantı yok (satır yalnız okunur).
    );
  }

  /// `olayKodu` (ör. `kayit.onaylandi`, `bekleme.teklif`, `odeme.basarili`, `duyuru.genel`) → kategori.
  static NotificationCategory category(String? code) {
    final c = (code ?? '').toLowerCase();
    if (c.contains('kayit') || c.contains('rezervasyon') || c.contains('bekleme') || c.contains('odeme') || c.contains('iade')) {
      return NotificationCategory.reservation;
    }
    if (c.contains('program') || c.contains('ders') || c.contains('etkinlik') || c.contains('telafi')) {
      return NotificationCategory.event;
    }
    if (c.contains('kupon') || c.contains('indirim') || c.contains('kampanya')) return NotificationCategory.opportunity;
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
  static DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
}
