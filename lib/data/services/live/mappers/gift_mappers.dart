import '../../../../core/utils/html_text.dart';
import '../../../../core/utils/server_time.dart';
import '../../../models/buan/buan_reward.dart';
import 'content_mappers.dart';
import 'opportunity_mappers.dart';

/// Canlı hediye pazarı (`hediyeler`, `hediyeler/{id}/al`, `hediyelerim`; katalog ve talep Bursa Hesabı'nda, GK aracı)
/// → mevcut Pazar modelleri. Bakiye `hediye-bakiyem` `harcanabilir`.
abstract final class GiftMappers {
  static String _str(Object? v) => ContentMappers.str(v).trim();
  static String? _opt(Object? v) {
    final s = _str(v);
    return s.isEmpty ? null : s;
  }

  static int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v');

  static GiftDelivery delivery(Object? v) => switch (_str(v).toLowerCase()) {
    'kargo' => GiftDelivery.cargo,
    'elden' => GiftDelivery.inPerson,
    _ => GiftDelivery.code,
  };

  static GiftStatus status(Object? v) => switch (_str(v).toLowerCase()) {
    'alindi' => GiftStatus.received,
    'hazirlaniyor' => GiftStatus.preparing,
    'kargoyaverildi' => GiftStatus.shipped,
    'teslimehazir' => GiftStatus.readyForPickup,
    'teslimedildi' => GiftStatus.delivered,
    'iptaledildi' => GiftStatus.cancelled,
    _ => GiftStatus.unknown,
  };

  /// Kategori adı serbest metin: kimlik de ad da odur; boşsa "Diğer".
  static const otherCategory = 'Diğer';

  /// İkon anahtarı (bkz. `BuanIcons.byKey`) → sözcük kökleri. Sıra önemli: ilk eşleşen kazanır ("maç bileti" kupaya,
  /// "yüzme kursu" dalgaya, "kitap çeki" kitaba gider).
  static const _iconStems = <(String, List<String>)>[
    ('cable', ['teleferik']),
    // Eşya hediyeleri (18 Ara 2026 canlı katalog): "Oyuncu Mouse Klavye…" oyuna değil klavyeye, "Fotoğraf Makinesi"
    // kahve makinesine değil kameraya, "B Kafe Kahve…" fincana gider.
    ('keyboard', ['klavye', 'mouse']),
    ('headphones', ['kulaklık']),
    ('speaker', ['hoparlör']),
    ('battery', ['powerbank', 'şarj']),
    ('watch', ['saat']),
    ('drive', ['ssd', 'bellek', 'harddisk']),
    ('tablet', ['tablet']),
    ('drone', ['drone']),
    ('dryer', ['saç', 'şekillendirici', 'dyson']),
    ('camera', ['fotoğraf', 'kamera']),
    ('coffee', ['makine']),
    ('cup', ['kahve', 'kafe', 'pasta']),
    ('thermos', ['termos', 'matara']),
    ('suitcase', ['valiz', 'bavul']),
    ('plane', ['yurt', 'uçak', 'tatil']),
    ('paw', ['hayvanat', 'hayvan', 'akvaryum']),
    ('boat', ['budo', 'vapur', 'feribot', 'tekne']),
    ('trophy', ['turnuva', 'yarışma', 'kupa', 'maç', 'futbol', 'basketbol', 'voleybol', 'spor', 'forma']),
    ('waves', ['yüzme', 'havuz', 'dalış']),
    ('campfire', ['kamp']),
    ('museum', ['müze', 'sergi']),
    ('music', ['konser', 'müzik', 'festival']),
    ('game', ['oyun', 'dijital', 'steam', 'playstation', 'play', 'sony', 'xbox']),
    ('book', ['kitap', 'kırtasiye', 'dergi', 'roman']),
    ('lunch', ['yemek', 'kahve', 'kahvaltı', 'restoran', 'kafe', 'pizza', 'burger', 'tatlı', 'menü', 'öğle']),
    ('lang', ['ingilizce', 'almanca', 'fransızca', 'ispanyolca', 'arapça', 'japonca', 'dil']),
    ('cap', ['kurs', 'eğitim', 'yks', 'lgs', 'sınav', 'atölye', 'sertifika', 'ders']),
    ('camera', ['fotoğraf', 'kamera']),
    ('shirt', ['tişört', 'giyim', 'kıyafet', 'sweatshirt', 'hoodie', 'şapka']),
    ('bag', ['market', 'alışveriş', 'çeki', 'kupon', 'indirim', 'çanta', 'mağaza']),
    ('star', ['sinema', 'tiyatro', 'gösteri', 'bilet']),
    ('mountain', ['tur', 'gezi', 'seyahat', 'doğa', 'kapadokya', 'uludağ']),
    ('heart', ['bağış']),
  ];

  /// Canlı hediyede ikon yok: önce addan, sonra kategoriden tasarımdaki ödül ikonlarından biri seçilir; bulunamazsa
  /// hediye kutusu. Sözcük başı eşleşir ("turnuva" tura değil kupaya gider).
  static String icon(String title, String category) {
    for (final text in [title, category]) {
      final words = text
          .replaceAll('İ', 'i')
          .replaceAll('I', 'ı')
          .toLowerCase()
          .split(RegExp('[^a-zçğıöşü0-9]+'))
          .where((w) => w.isNotEmpty)
          .toList();
      for (final (key, stems) in _iconStems) {
        if (words.any((w) => stems.any(w.startsWith))) return key;
      }
    }
    return 'gift';
  }

  /// `HediyeKarti` → ödül. Kişi başı sınır önce toplam, sonra gün / hafta / ay.
  static BuanReward reward(Map<String, dynamic> j) {
    final category = _opt(j['kategori']) ?? otherCategory;
    final limits = (j['limitler'] as Map?)?.cast<String, dynamic>() ?? const {};
    final (int? limit, BuanLimitPeriod period) = switch (limits) {
      {'kisiBasiEnCok': final num n} => (n.toInt(), BuanLimitPeriod.total),
      {'gunlukEnCok': final num n} => (n.toInt(), BuanLimitPeriod.day),
      {'haftalikEnCok': final num n} => (n.toInt(), BuanLimitPeriod.week),
      {'aylikEnCok': final num n} => (n.toInt(), BuanLimitPeriod.month),
      _ => (null, BuanLimitPeriod.total),
    };
    final fit = (j['uygunluk'] as Map?)?.cast<String, dynamic>();
    final id = _str(j['id']);
    final title = _str(j['ad']);
    return BuanReward(
      id: id,
      title: title,
      description: HtmlText.orNull(_str(j['aciklama'])) ?? '',
      categoryId: category,
      categoryLabel: category,
      price: _int(j['puanMaliyeti']) ?? 0,
      stock: _int(j['kalanStok']),
      perPersonLimit: limit,
      perPersonPeriod: period,
      tile: ContentMappers.toneIndex(id),
      icon: icon(title, category),
      imageUrl: OpportunityMappers.mediaUrl(j['gorselUrl']),
      delivery: delivery(j['teslimTuru']),
      blockReason: fit == null || fit['uygun'] == true ? null : _opt(fit['neden']),
    );
  }

  /// Katalog → Pazar; kategoriler ilk görülme sırasıyla.
  static BuanMarket market(Object? data) {
    final items = [
      for (final j in (data as List?) ?? const <Object?>[])
        if (j is Map) reward(j.cast<String, dynamic>()),
    ];
    final seen = <String>{};
    return BuanMarket(
      categories: [
        for (final r in items)
          if (seen.add(r.categoryId)) BuanRewardCategory(id: r.categoryId, label: r.categoryLabel),
      ],
      items: items,
    );
  }

  static MyGift gift(Map<String, dynamic> j) => MyGift(
    id: _str(j['id']),
    title: _str(j['hediyeAdi']),
    points: _int(j['puan']) ?? 0,
    createdAt: parseAn(j['olusmaZamani']) ?? DateTime.fromMillisecondsSinceEpoch(0),
    delivery: delivery(j['teslimTuru']),
    status: status(j['durum']),
    code: _opt(j['kod']),
    carrier: _opt(j['kargoFirmasi']),
    trackingNo: _opt(j['kargoTakipNo']),
    refundedPoints: _int(j['iadeEdilenPuan']),
  );

  /// `HediyeAlimSonucu` → takas sonucu (kodsuz talepte kod boş).
  static BuanRedeemResult redeem(Map<String, dynamic> j) {
    final talep = (j['talep'] as Map?)?.cast<String, dynamic>() ?? const {};
    return BuanRedeemResult(
      code: _str(talep['kod']),
      balance: _int(j['kalanBakiye']),
      delivery: delivery(talep['teslimTuru']),
    );
  }

  /// `HediyeCuzdanlari {cocukCuzdaniAcik, kendi: {bakiye, rezerve, harcanabilir}, cocuklar: [{cocukId, ad, harcanabilir,
  /// merkezHesabiVar}]}`. Özellik kapalıyken çocuk listesi yok sayılır; `harcanabilir` null → bilinmiyor.
  static GiftWallets wallets(Map<String, dynamic> j) {
    final open = j['cocukCuzdaniAcik'] == true;
    final own = (j['kendi'] as Map?)?.cast<String, dynamic>() ?? const {};
    return GiftWallets(
      childWalletsOpen: open,
      ownSpendable: _int(own['harcanabilir']),
      children: open
          ? [
              for (final c in (j['cocuklar'] as List?) ?? const <Object?>[])
                if (c is Map && _str(c['cocukId']).isNotEmpty)
                  GiftChildWallet(
                    childId: _str(c['cocukId']),
                    name: _str(c['ad']),
                    spendable: c['harcanabilir'] == null ? null : _int(c['harcanabilir']),
                    hasCentralAccount: c['merkezHesabiVar'] == true,
                  ),
            ]
          : const [],
    );
  }
}
