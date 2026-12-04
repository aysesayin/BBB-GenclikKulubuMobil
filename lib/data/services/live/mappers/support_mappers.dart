import '../../../models/profile/support.dart';

/// Canlı Ticket DTO'ları → destek modelleri. Kaynak: `VatandasTicketOzeti`, `TicketKategoriGorunumu`.
abstract final class SupportMappers {
  /// Uygulamanın talep açıklamasına eklediği konu etiketi: `[konu] ` (bkz. LiveSupportService.submit).
  static final _topicTag = RegExp(r'^\[[^\]\n]*\]\s*');

  /// `VatandasTicketDetayi {ozet, aciklama, mesajlar[{mesajId, yazarTipi, icerik, olusturmaAni}]}`. Uygulamanın açtığı
  /// talebin açıklamasındaki konu etiketi (`[konu] `) gösterilmez.
  static SupportTicketDetail detail(Map<String, dynamic> j, {Map<String, SupportType> categoryTypes = const {}}) =>
      SupportTicketDetail(
        ticket: ticket(((j['ozet'] as Map?) ?? const {}).cast<String, dynamic>(), categoryTypes: categoryTypes),
        description: _s(j['aciklama']).replaceFirst(_topicTag, ''),
        messages: [
          for (final m in (j['mesajlar'] as List?) ?? const [])
            if (m is Map)
              SupportMessage(
                id: _s(m['mesajId']),
                author: switch (_s(m['yazarTipi'])) {
                  'VATANDAS' => SupportAuthor.citizen,
                  'SISTEM' => SupportAuthor.system,
                  _ => SupportAuthor.staff,
                },
                text: _s(m['icerik']),
                createdAt: _date(m['olusturmaAni']) ?? DateTime.fromMillisecondsSinceEpoch(0),
              ),
        ],
      );

  /// CMS sayfasındaki `SSS` blokları (`BlokGorunumu.tip == "SSS"`) → [FaqItem]. Blok içeriği sitenin sözleşmesidir:
  /// `{"sorular":[{"soru","cevap"}]}`; `ogeler` anahtarı ya da düz dizi de kabul edilir (site okuyucusu gibi). Soru ya
  /// da cevabı boş öğe atlanır. Cevaplar düz metindir.
  static List<FaqItem> faqFromBlocks(Map<String, dynamic> page) {
    final out = <FaqItem>[];
    final blocks = page['bloklar'];
    if (blocks is! List) return out;
    for (final b in blocks.whereType<Map>()) {
      if (b['tip'] != 'SSS') continue;
      final c = b['icerik'];
      final rows = c is List ? c : (c is Map ? (c['sorular'] ?? c['ogeler']) : null);
      if (rows is! List) continue;
      for (final q in rows.whereType<Map>()) {
        final question = '${q['soru'] ?? ''}'.trim(), answer = '${q['cevap'] ?? ''}'.trim();
        if (question.isEmpty || answer.isEmpty) continue;
        out.add(FaqItem(id: 'sss-${out.length}', question: question, answer: answer));
      }
    }
    return out;
  }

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
