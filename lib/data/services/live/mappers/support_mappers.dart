import '../../../models/profile/support.dart';

/// Canlı Ticket DTO'ları → destek modelleri. Kaynak: `VatandasTicketOzeti`, `TicketKategoriGorunumu`.
abstract final class SupportMappers {
  /// Uygulamanın eski sürümlerinin talep açıklamasına eklediği sabit konu etiketi (`[facilities] ` gibi). Konu artık
  /// kategoridir; etiket eski kayıtlarda gösterilmesin diye süzülür.
  static final _topicTag = RegExp(r'^\[(facilities|opportunities|buan|appBug|kvkk)\]\s*');

  /// `TicketKategoriGorunumu {kategoriId, ad, aciklama}` → [SupportCategory]. Adı boş kategori listeye alınmaz.
  static SupportCategory? category(Map<String, dynamic> j) {
    final id = _s(j['kategoriId']), name = _s(j['ad']).trim();
    if (id.isEmpty || name.isEmpty) return null;
    final about = _s(j['aciklama']).trim();
    return SupportCategory(id: id, name: name, description: about.isEmpty ? null : about);
  }

  /// `VatandasTicketDetayi {ozet, aciklama, mesajlar[{mesajId, yazarTipi, icerik, olusturmaAni}]}`. Eski sürümlerin
  /// açıklamaya eklediği konu etiketi gösterilmez.
  static SupportTicketDetail detail(Map<String, dynamic> j, {List<SupportCategory> categories = const []}) =>
      SupportTicketDetail(
        ticket: ticket(((j['ozet'] as Map?) ?? const {}).cast<String, dynamic>(), categories: categories),
        description: _s(j['aciklama']).replaceFirst(_topicTag, ''),
        messages: [
          for (final m in (j['mesajlar'] as List?) ?? const [])
            if (m is Map)
              SupportMessage(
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

  /// `{ticketId, ticketNo, kategoriId, konu, durum, oncelik, olusturmaAni}`. Konu adı [categories]'ten (kategori
  /// kapatılmışsa listede yoktur → boş).
  static SupportTicket ticket(Map<String, dynamic> j, {List<SupportCategory> categories = const []}) {
    final categoryId = _s(j['kategoriId']);
    return SupportTicket(
      id: _s(j['ticketId']),
      number: _s(j['ticketNo']),
      subject: _s(j['konu']),
      category: categories.where((c) => c.id == categoryId).firstOrNull?.name ?? '',
      createdAt: _date(j['olusturmaAni']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      status: status(j['durum'] as String?),
    );
  }

  /// TicketDurumu: ACIK, ATANDI, ISLEMDE, YANIT_BEKLIYOR, COZULDU, KAPANDI, IPTAL.
  static TicketStatus status(String? durum) => switch (durum) {
    'ISLEMDE' || 'YANIT_BEKLIYOR' => TicketStatus.inReview,
    'COZULDU' => TicketStatus.answered,
    'KAPANDI' || 'IPTAL' => TicketStatus.closed,
    _ => TicketStatus.received,
  };

  /// KVKK hesap silme talebinin açılacağı konu (kişi seçmez; site silmeyi Destek'e yönlendirir). Panelde adı
  /// KVKK / hesap / kişisel veri / silme geçen konu varsa o, yoksa "… Diğer" konusu, o da yoksa ilk konu.
  static SupportCategory? deletionCategory(List<SupportCategory> categories) {
    for (final words in const [
      ['kvkk', 'hesap', 'kisisel veri', 'silme'],
      ['diger'],
    ]) {
      for (final c in categories) {
        final n = _fold(c.name);
        if (words.any(n.contains)) return c;
      }
    }
    return categories.firstOrNull;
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
