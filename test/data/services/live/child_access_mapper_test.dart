import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/child_access_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

/// `GET profil/erisim` (`ProfilErisimDto`) → ChildAccess; sözleşme `mobil-cocuk-profili.md` §4.
void main() {
  test('çocuk (KOD): izinler, bağlama yolu, çıkış onayı ve PIN', () {
    final a = ChildAccessMapper.fromJson({
      'profil': 'COCUK',
      'izinler': ['OYUN', 'BUAN', 'FIRSAT'],
      'baglamaYolu': 'KOD',
      'cikisOnayiGerekli': true,
      'pinTanimli': true,
    });
    expect(a.isChild, isTrue);
    expect(a.permissions, {ChildPermission.game, ChildPermission.buan, ChildPermission.opportunity});
    expect(a.allows(ChildPermission.gift), isFalse);
    expect(a.linkPath, ChildLinkPath.code);
    expect(a.logoutApprovalRequired, isTrue);
    expect(a.pinSet, isTrue);
  });

  test('bilinmeyen izin adı yok sayılır (yeni sunucu bölümü uygulamayı bozmaz)', () {
    final a = ChildAccessMapper.fromJson({
      'profil': 'COCUK',
      'izinler': ['OYUN', 'YENI_BOLUM', 42, null],
      'baglamaYolu': 'ATA',
    });
    expect(a.permissions, {ChildPermission.game});
    expect(a.linkPath, ChildLinkPath.assign);
  });

  test('çocukta alanlar eksikse: izin yok, çıkış serbest, PIN yok; bilinmeyen bağlama yolu null', () {
    final a = ChildAccessMapper.fromJson({'profil': 'COCUK', 'baglamaYolu': 'BASKA'});
    expect(a.isChild, isTrue);
    expect(a.permissions, isEmpty);
    for (final p in ChildPermission.values) {
      expect(a.allows(p), isFalse, reason: p.wire);
    }
    expect(a.linkPath, isNull);
    expect(a.logoutApprovalRequired, isFalse);
    expect(a.pinSet, isFalse);
    expect(ChildAccessMapper.fromJson({'profil': 'COCUK', 'baglamaYolu': 'KENDI_GIRISI'}).linkPath, ChildLinkPath.selfLogin);
  });

  test('YETISKIN: her şey açık, izin listesi okunmaz', () {
    final a = ChildAccessMapper.fromJson({
      'profil': 'YETISKIN',
      'izinler': <String>[],
      'baglamaYolu': null,
      'cikisOnayiGerekli': false,
      'pinTanimli': false,
    });
    expect(a, ChildAccess.adult);
    expect(a.isChild, isFalse);
    for (final p in ChildPermission.values) {
      expect(a.allows(p), isTrue, reason: p.wire);
    }
  });

  test('profil alanı yok ya da bilinmiyor → yetişkin', () {
    expect(ChildAccessMapper.fromJson({}), ChildAccess.adult);
    expect(ChildAccessMapper.fromJson({'profil': 'cocuk', 'izinler': <String>[]}), ChildAccess.adult);
  });

  test('§1.1/§4.1: yasGrubu GENC|MINIK|null ve veliBagli; eksikse yaş grubu yok, veli bağlı sayılır', () {
    final teen = ChildAccessMapper.fromJson({'profil': 'COCUK', 'yasGrubu': 'GENC', 'veliBagli': true});
    expect(teen.ageGroup, ChildAgeGroup.teen);
    expect(teen.parentLinked, isTrue);
    final junior = ChildAccessMapper.fromJson({'profil': 'COCUK', 'yasGrubu': 'MINIK', 'veliBagli': false});
    expect(junior.ageGroup, ChildAgeGroup.junior);
    expect(junior.parentLinked, isFalse);
    final old = ChildAccessMapper.fromJson({'profil': 'COCUK', 'yasGrubu': 'BASKA'});
    expect(old.ageGroup, isNull);
    expect(old.parentLinked, isTrue, reason: 'eski sunucu: "Velini davet et" gösterilmez');
    expect(ChildAccessMapper.fromJson({'profil': 'YETISKIN', 'yasGrubu': null, 'veliBagli': false}).ageGroup, isNull);
  });

  test('önbellek (toJson) yeni alanları taşır: gidiş-dönüş aynı', () {
    for (final a in [
      const ChildAccess(isChild: true, permissions: {ChildPermission.game}, ageGroup: ChildAgeGroup.junior, parentLinked: false),
      const ChildAccess(isChild: true, permissions: {}, ageGroup: ChildAgeGroup.teen),
      const ChildAccess(isChild: true, permissions: {}),
    ]) {
      expect(ChildAccessMapper.fromJson(ChildAccessMapper.toJson(a)), a);
    }
    expect(ChildAccessMapper.toJson(const ChildAccess(isChild: true, permissions: {})).containsKey('yasGrubu'), isFalse);
  });

  test('§8: 21 cocuk.* kodu, hepsi önekli; çıkış nedenleri iki 401', () {
    expect(ChildProfileCodes.all, hasLength(21));
    expect(ChildProfileCodes.all.every((c) => c.startsWith('cocuk.')), isTrue);
    expect(ChildProfileCodes.signOutReasons, {'cocuk.oturum_kapandi', 'cocuk.profil_sona_erdi'});
  });
}
