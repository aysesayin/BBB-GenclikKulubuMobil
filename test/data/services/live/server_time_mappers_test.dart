import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/application_detail_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/application_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/buan_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/coupon_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/opportunity_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/profile_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/support_mappers.dart';
import 'package:flutter_test/flutter_test.dart';

/// Canlı mapper'lar: an (`…Z`) yerel saatle, gün (`yyyy-MM-dd`) kaymadan gelir.
void main() {
  const an = '2026-12-30T21:30:00Z';
  final local = DateTime.utc(2026, 12, 30, 21, 30).toLocal();

  final instants = <String, DateTime? Function()>{
    "BU'AN hareketi": () => BuanMappers.transaction({'tarih': an}).createdAt,
    'bakiye hareketi': () => CouponMappers.movement({'tarih': an}).date,
    'kupon bitişi': () => CouponMappers.coupon({'gecerlilikBitis': an}).expiresAt,
    'fırsat bitişi': () => OpportunityMappers.summary({'bitisAni': an}).endsAt,
    'kupon kullanımı': () => OpportunityMappers.walletItem({'kullanimAni': an}).usedAt,
    'destek talebi': () => SupportMappers.ticket({'olusturmaAni': an}).createdAt,
    'oturum': () => ProfileMappers.session({'sonKullanim': an}).lastUsed,
    'belge yükleme': () => ProfileMappers.document({'olusturmaAni': an}).createdAt,
    'bekleme teklifi': () => ApplicationMappers.offer({'sonYanitZamani': an}).deadline,
    'iptal talebi': () => ApplicationMappers.cancelRequest({'talepTarihi': an}).requestedAt,
    'iade talebi': () => ApplicationDetailMappers.refund({'talepTarihi': an}).createdAt,
  };
  for (final MapEntry(:key, :value) in instants.entries) {
    test('an yerel saatle: $key', () {
      final d = value()!;
      expect(d.isUtc, isFalse);
      expect(d, local);
    });
  }

  final days = <String, DateTime? Function()>{
    'doğum tarihi': () => ProfileMappers.userProfile({'dogumTarihi': '2026-12-31'}).birthDate,
    'belge geçerliliği': () => ProfileMappers.document({'gecerlilikBitis': '2026-12-31'}).validUntil,
    'indirim bitişi': () => ProfileMappers.discount({'bitis': '2026-12-31'}).validUntil,
    'ders tarihi': () => ApplicationDetailMappers.attendance({'dersTarihi': '2026-12-31'}).date,
  };
  for (final MapEntry(:key, :value) in days.entries) {
    test('gün kaymaz: $key', () => expect(value(), DateTime(2026, 12, 31)));
  }
}
