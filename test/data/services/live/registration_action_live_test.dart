import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/cart_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/content_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/registration_mappers.dart';
import 'package:flutter_test/flutter_test.dart';

/// `kayitEylemi` (GK-031, ortak karar 0071): KAYDOL | BASVUR | YOK; bilinmeyen ya da eksik → KAYDOL.
void main() {
  group('RegistrationMappers.action', () {
    test('sunucu değerleri', () {
      expect(RegistrationMappers.action('KAYDOL'), RegistrationAction.register);
      expect(RegistrationMappers.action('BASVUR'), RegistrationAction.apply);
      expect(RegistrationMappers.action('YOK'), RegistrationAction.none);
    });

    test('eksik, boş ya da bilinmeyen değer KAYDOL', () {
      expect(RegistrationMappers.action(null), RegistrationAction.register);
      expect(RegistrationMappers.action(''), RegistrationAction.register);
      expect(RegistrationMappers.action('KURA'), RegistrationAction.register);
      expect(RegistrationMappers.action(42), RegistrationAction.register);
    });

    test('kayıt durumuyla birlikte okunur; alan yoksa KAYDOL', () {
      final kayit = {'kayitDurumu': {'kod': 'ACIK'}, 'doluluk': 'YER_VAR'};
      expect(RegistrationMappers.status({...kayit, 'kayitEylemi': 'BASVUR'}).action, RegistrationAction.apply);
      expect(RegistrationMappers.status({...kayit, 'kayitEylemi': 'YOK'}).action, RegistrationAction.none);
      expect(RegistrationMappers.status(kayit).action, RegistrationAction.register);
      // Eski yanıt (kayitDurumu yok) da alanı taşıyabilir.
      expect(RegistrationMappers.status({'kayitAlinabilirMi': true, 'kayitEylemi': 'BASVUR'}).action, RegistrationAction.apply);
    });
  });

  test('ProgramDetayDto → EventDetail: kayıt eylemi', () {
    Map<String, dynamic> detay(Object? eylem) => {
      'id': 'p1',
      'ad': 'Gençlik Kampı',
      'kayitDurumu': {'kod': 'ACIK'},
      'kayitEylemi': ?eylem,
    };
    expect(ContentMappers.eventDetail(detay('BASVUR')).registration?.action, RegistrationAction.apply);
    expect(ContentMappers.eventDetail(detay('YOK')).registration?.action, RegistrationAction.none);
    expect(ContentMappers.eventDetail(detay(null)).registration?.action, RegistrationAction.register);
  });

  test('ProgramDetayDto → ProgramApplication: kayıt eylemi ve ücretli', () {
    final a = ProgramApplicationMappers.application({'id': 'p1', 'ad': 'Kurs', 'kayitEylemi': 'BASVUR', 'ucretliMi': true});
    expect((a.action, a.paid), (RegistrationAction.apply, true));
    final b = ProgramApplicationMappers.application({'id': 'p2', 'ad': 'Atölye', 'ucretliMi': false});
    expect((b.action, b.paid), (RegistrationAction.register, false));
    expect(ProgramApplicationMappers.application({'id': 'p3', 'kayitEylemi': 'YOK'}).action, RegistrationAction.none);
  });

  test('mock JSON: bilinmeyen eylem register okunur', () {
    expect(RegistrationStatus.fromJson({'action': 'apply'}).action, RegistrationAction.apply);
    expect(RegistrationStatus.fromJson({'action': 'lottery'}).action, RegistrationAction.register);
    expect(RegistrationStatus.fromJson(const {}).action, RegistrationAction.register);
  });
}
