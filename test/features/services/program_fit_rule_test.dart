import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_extras.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/session.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/view_model/program_fit_rule.dart';
import 'package:flutter_test/flutter_test.dart';

ProgramFitInfo _event({int? min, int? max, List<ApplicationGroup> groups = const []}) =>
    ProgramFitInfo(ageMin: min, ageMax: max, groups: groups);

const _g79 = ApplicationGroup(id: 'g1', name: 'A', minAge: 7, maxAge: 9, left: 5);
const _g1012 = ApplicationGroup(id: 'g2', name: 'B', minAge: 10, maxAge: 12, left: 5);
const _g79b = ApplicationGroup(id: 'g3', name: 'C', minAge: 7, maxAge: 9, left: 5);

ApplyPerson _p(int? age, {bool child = true, Gender? gender}) =>
    ApplyPerson(id: 'x', name: 'Elif', age: age, child: child, gender: gender);

// Canlıdaki "Yüzme Bilen Üye – 5. Dönem" düzeni: seanslar kadın / erkek diye ayrılmış, yaşı yok.
const _kadin = ApplicationGroup(id: 'k1', name: 'Salı–Perşembe 20:00–21:00 · Kadın', days: [2, 4], left: 12, gender: Gender.female);
const _erkek = ApplicationGroup(id: 'e1', name: 'Çarşamba–Cuma 20:00–21:00 · Erkek', days: [3, 5], left: 12, gender: Gender.male);
const _erkek2 = ApplicationGroup(id: 'e2', name: 'Cumartesi–Pazar 08:00–09:00 · Erkek', days: [6, 7], left: 42, gender: Gender.male);

void main() {
  group('ProgramAgeRule', () {
    test('yaş sınırı yoksa herkes uyar', () {
      expect(ProgramAgeRule.of(_event(), _p(40, child: false)).fit, AgeFit.fits);
    });

    test('aralığın dışı: küçük ve büyük ayrı nedenle', () {
      final e = _event(min: 7, max: 15);
      final young = ProgramAgeRule.of(e, _p(5));
      expect(young.fit, AgeFit.tooYoung);
      expect(young.min, 7);
      expect(ProgramAgeRule.of(e, _p(24, child: false)).fit, AgeFit.tooOld);
    });

    test('yaşı bilinmeyen kişide karar sunucuya kalır (başvurabilir)', () {
      final fit = ProgramAgeRule.of(_event(min: 7, max: 15), _p(null));
      expect(fit.fit, AgeFit.unknown);
      expect(fit.ok, isTrue);
    });

    test('seanslı programda önce kişi: tek seansa uyuyorsa o, birkaçına uyuyorsa yalnız onlar', () {
      final e = _event(min: 7, max: 12, groups: [_g79, _g1012, _g79b]);
      final eleven = ProgramAgeRule.of(e, _p(11));
      expect(eleven.groups.map((g) => g.id), ['g2']);
      expect(eleven.group?.id, 'g2');
      final eight = ProgramAgeRule.of(e, _p(8));
      expect(eight.groups.map((g) => g.id), ['g1', 'g3']);
      expect(eight.group, isNull);
    });

    test('program aralığında ama hiçbir seansa uymuyorsa seansların aralığıyla katılamaz', () {
      final e = _event(min: 5, max: 15, groups: [_g79, _g1012]);
      final fit = ProgramAgeRule.of(e, _p(14));
      expect(fit.ok, isFalse);
      expect((fit.min, fit.max), (7, 12));
    });

    test('kadın seansı erkeğe sunulmaz: yalnız erkek seansları kalır', () {
      final e = _event(min: 13, groups: [_kadin, _erkek, _erkek2]);
      final man = ProgramAgeRule.of(e, _p(30, child: false, gender: Gender.male));
      expect(man.fit, AgeFit.fits);
      expect(man.groups.map((g) => g.id), ['e1', 'e2']);
      final woman = ProgramAgeRule.of(e, _p(30, child: false, gender: Gender.female));
      expect(woman.groups.map((g) => g.id), ['k1']);
      expect(woman.group?.id, 'k1');
    });

    test('bütün seanslar kadınlara: erkek katılamaz, nedeni yalnız kadınlar', () {
      final e = _event(groups: [_kadin]);
      final fit = ProgramAgeRule.of(e, _p(30, child: false, gender: Gender.male));
      expect(fit.fit, AgeFit.noGroup);
      expect(fit.ok, isFalse);
      expect(fit.reason, NoGroupReason.womenOnly);
    });

    test('hesapta cinsiyet yoksa tek cinsiyetli seansa uymaz; cinsiyeti bilinmeyen çocukta karar sunucunun', () {
      final e = _event(groups: [_kadin, _erkek]);
      final none = ProgramAgeRule.of(e, _p(30, child: false, gender: Gender.unknown));
      expect(none.fit, AgeFit.noGroup);
      expect(none.reason, NoGroupReason.genderMissing);
      expect(ProgramAgeRule.of(e, _p(10)).groups.map((g) => g.id), ['k1', 'e1']);
    });

    test('sunucunun seans kararı yerel kuralın önüne geçer (başvuru ekranıyla aynı)', () {
      final e = _event(groups: [_kadin, _erkek, _erkek2]);
      final server = {
        'k1': const GroupAvailability(groupId: 'k1', available: false, message: 'Bu grup yalnız kadın katılımcılar içindir.'),
        'e1': const GroupAvailability(groupId: 'e1'),
        'e2': const GroupAvailability(groupId: 'e2', available: false),
      };
      // Çocuğun cinsiyeti uygulamada bilinmiyor: sunucu e1'e uyduğunu söylüyor, o tek seans kendiliğinden seçilir.
      final child = ProgramAgeRule.of(e, _p(15), server: server);
      expect(child.groups.map((g) => g.id), ['e1']);
      expect(child.group?.id, 'e1');
      final blocked = ProgramAgeRule.of(e, _p(15), server: {for (final g in [_kadin, _erkek, _erkek2]) g.id: GroupAvailability(groupId: g.id, available: false)});
      expect(blocked.fit, AgeFit.noGroup);
      expect(blocked.reason, NoGroupReason.other);
    });

    test('başvuru ekranının kişisi: kendi hesabında cinsiyet yoksa "yok", çocukta "bilinmiyor"', () {
      const self = Participant(id: 's', name: 'Ayşe', age: 30, gender: Gender.unknown, relation: Relation.self);
      const kid = Participant(id: 'c', name: 'Elif', age: null, gender: Gender.unknown, relation: Relation.child);
      expect(ApplyPerson.of(self).gender, Gender.unknown);
      expect(ApplyPerson.of(self).age, 30);
      expect(ApplyPerson.of(kid).gender, isNull);
      expect(ApplyPerson.of(kid).age, isNull);
      expect(ApplyPerson.of(kid).child, isTrue);
      const man = Participant(id: 'm', name: 'Ali', age: 30, gender: Gender.male, relation: Relation.self);
      expect(ApplyPerson.of(man).gender, Gender.male);
    });

    test('0 yaş bilinmiyor sayılmaz: bebek kendi yaş aralığına uyar, büyük aralığa uymaz', () {
      const baby = Participant(id: 'b', name: 'Can', age: 0, relation: Relation.child);
      final who = ApplyPerson.of(baby);
      expect(who.age, 0);
      expect(ProgramAgeRule.of(_event(min: 0, max: 3), who).fit, AgeFit.fits);
      expect(ProgramAgeRule.of(_event(max: 3), who).fit, AgeFit.fits);
      final young = ProgramAgeRule.of(_event(min: 4, max: 6), who);
      expect(young.fit, AgeFit.tooYoung);
      expect(young.min, 4);
      const g03 = ApplicationGroup(id: 'g0', name: 'Bebek', minAge: 0, maxAge: 3, left: 5);
      expect(ProgramAgeRule.of(_event(groups: [g03, _g79]), who).groups.map((g) => g.id), ['g0']);
    });

    test('doğum gününden önce bir yaş küçük sayılır', () {
      final now = DateTime(2026, 12, 16);
      expect(ProgramAgeRule.ageOn(DateTime(2017, 12, 17), now), 8);
      expect(ProgramAgeRule.ageOn(DateTime(2017, 12, 16), now), 9);
      expect(ProgramAgeRule.ageOn(null, now), isNull);
    });
  });
}
