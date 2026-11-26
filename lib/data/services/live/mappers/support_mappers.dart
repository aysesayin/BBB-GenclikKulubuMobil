import '../../../models/profile/support.dart';

/// Canlı Ticket DTO'ları → destek modelleri. Kaynak: `VatandasTicketOzeti`, `TicketKategoriGorunumu`.
abstract final class SupportMappers {
  /// `{ticketId, ticketNo, kategoriId, konu, durum, oncelik, olusturmaAni}`.
  /// Tür (öneri/şikâyet/talep) canlıda kategori olarak tutulur; [categoryTypes] kategori id → tür.
  static SupportTicket ticket(Map<String, dynamic> j, {Map<String, SupportType> categoryTypes = const {}}) => SupportTicket(
    id: _s(j['ticketId']),
    number: _s(j['ticketNo']),
    subject: _s(j['konu']),
    type: categoryTypes[_s(j['kategoriId'])] ?? SupportType.talep,
    createdAt: _date(j['olusturmaAni']) ?? DateTime.fromMillisecondsSinceEpoch(0),
    status: status(j['durum'] as String?),
  );

  /// TicketDurumu: ACIK, ATANDI, ISLEMDE, YANIT_BEKLIYOR, COZULDU, KAPANDI, IPTAL.
  static TicketStatus status(String? durum) => switch (durum) {
    'ISLEMDE' || 'YANIT_BEKLIYOR' => TicketStatus.inReview,
    'COZULDU' => TicketStatus.answered,
    'KAPANDI' || 'IPTAL' => TicketStatus.closed,
    _ => TicketStatus.received,
  };

  /// Kategori adından tür çıkarımı: "Öneri", "Şikâyet", diğerleri talep.
  static SupportType typeOfCategory(String name) {
    final n = _fold(name);
    if (n.contains('oneri')) return SupportType.oneri;
    if (n.contains('sikayet')) return SupportType.sikayet;
    return SupportType.talep;
  }

  /// `GET ticket-kategorileri` → {kategoriId: tür}.
  static Map<String, SupportType> categoryTypes(List<Map<String, dynamic>> categories) => {
    for (final c in categories) _s(c['kategoriId']): typeOfCategory(_s(c['ad'])),
  };

  /// Mobil tür için en uygun kategori id'si: adı türle eşleşen ilk kategori, yoksa ilk kategori.
  // TODO(varsayım): kategoriler panelden tanımlanır; "Öneri" / "Şikâyet" adlı kategori olmayabilir.
  static String? pickCategory(List<Map<String, dynamic>> categories, SupportType type) {
    for (final c in categories) {
      if (typeOfCategory(_s(c['ad'])) == type) return _s(c['kategoriId']);
    }
    return categories.isEmpty ? null : _s(categories.first['kategoriId']);
  }

  /// Konu satırı: mesajın ilk satırı, en çok 80 karakter (TicketAcIstegi.Konu).
  static String subjectOf(String message) {
    final line = message.trim().split('\n').first.trim();
    return line.length <= 80 ? line : '${line.substring(0, 77)}…';
  }

  static String _fold(String s) => s
      .toLowerCase()
      .replaceAll('ö', 'o')
      .replaceAll('ş', 's')
      .replaceAll('ı', 'i')
      .replaceAll('ğ', 'g')
      .replaceAll('ü', 'u')
      .replaceAll('ç', 'c')
      .replaceAll('â', 'a');

  static String _s(Object? v) => v == null ? '' : v.toString();
  static DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
}
