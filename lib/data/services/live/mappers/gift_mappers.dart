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
    return BuanReward(
      id: id,
      title: _str(j['ad']),
      description: _str(j['aciklama']),
      categoryId: category,
      categoryLabel: category,
      price: _int(j['puanMaliyeti']) ?? 0,
      stock: _int(j['kalanStok']),
      perPersonLimit: limit,
      perPersonPeriod: period,
      tile: ContentMappers.toneIndex(id),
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
    createdAt: DateTime.tryParse(_str(j['olusmaZamani'])) ?? DateTime.fromMillisecondsSinceEpoch(0),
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
}
