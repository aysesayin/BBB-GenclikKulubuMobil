// Canlı `programlar?sporDali=tenis` satırı (18 Ara 2026, "3. Açık Kort Kiralama") + `tesisler` → Tenis sayfası kartı.
import 'package:bbb_genclik_kulubu_app/data/models/services/facility.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/services_mappers.dart';
import 'package:flutter_test/flutter_test.dart';

const _facility = '01a23b9d-526a-7a10-8e30-f6b009527287';

Map<String, dynamic> _program({String model = 'SEANS', bool paid = true}) => {
  'id': '01a273cb-ab8d-71ad-ba97-53056b72a022',
  'ad': '3. Açık Kort Kiralama',
  'kategoriAdi': 'Açık Kort',
  'donemAdi': '1. Dönem Tenis Kortları',
  'tesisAdi': 'Hüdavendigar Spor Tesisleri',
  'baslangicTarihi': '2026-12-15',
  'bitisTarihi': '2026-12-15',
  'baslangicSaati': '08:00:00',
  'bitisSaati': '22:00:00',
  'dersGunleri': [2],
  'seansGunleri': [2],
  'seansSaatleri': [
    {'gun': 2, 'baslangic': '08:00:00', 'bitis': '09:00:00'},
    {'gun': 2, 'baslangic': '09:00:00', 'bitis': '10:00:00'},
  ],
  'ucretliMi': paid,
  'ucret': 300.0,
  'kontenjan': 1,
  'kalanKontenjan': 1,
  'kayitModeli': model,
  'kategoriKodu': null,
  'sporDaliSlug': 'tenis',
  'minYas': 18,
  'maksYas': null,
  'kayitDurumu': {'kod': 'ACIK', 'satisBaslangici': '2026-12-01T08:00:00Z', 'satisKapanis': '2027-01-15T23:00:00Z'},
  'doluluk': 'YER_VAR',
  'tesisId': _facility,
};

const _tesis = {
  'id': _facility,
  'ad': 'Hüdavendigar Spor Tesisleri',
  'adres': 'Hüdavendigar, 14. Sk. No:44, 16090 Osmangazi̇/Bursa',
  'kapak': {'medyaId': '01a2735c-7cec-7721-b950-3c384a2854a5'},
};

void main() {
  test('kort kiralama: tesis, ilçe, fotoğraf, tek gün, saat aralığı, seans süresi, ücret seans başına, kayıt açık', () {
    final t = FacilityMappers.tennisProduct(_program(), tesisler: {_facility: _tesis});
    expect(t.name, '3. Açık Kort Kiralama');
    expect(t.category, 'Açık Kort');
    expect((t.facilityId, t.facility, t.district), (_facility, 'Hüdavendigar Spor Tesisleri', 'Osmangazi'));
    expect(t.facilityImageUrl, endsWith('/medya/01a2735c-7cec-7721-b950-3c384a2854a5/icerik?boy=800'));
    expect((t.firstDay, t.lastDay), (DateTime(2026, 12, 15), DateTime(2026, 12, 15)));
    expect(t.weekdays, [2]);
    expect((t.start, t.end, t.slotMinutes), ('08:00', '22:00', 60));
    expect((t.minAge, t.maxAge), (18, null));
    expect((t.price, t.priceUnit), (300, PriceUnit.session));
    expect(t.registration?.code, RegistrationCode.open);
    expect(t.open, isTrue);
    expect(t.sessionSale, isTrue);
  });

  test('tesis listesi yoksa ilçe ve fotoğraf boş; dönemlik ders dönem başına; ücretsiz → 0', () {
    final t = FacilityMappers.tennisProduct(_program(model: 'DONEMLIK', paid: false));
    expect((t.facility, t.district, t.facilityImageUrl), ('Hüdavendigar Spor Tesisleri', '', null));
    expect((t.price, t.priceUnit, t.sessionSale), (0, PriceUnit.term, false));
  });
}
