import 'package:bbb_genclik_kulubu_app/data/models/events/event_detail.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/features/events/view_model/apply_people_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

EventDetail _event({int? min, int? max, List<ApplicationGroup> groups = const []}) => EventDetail(
  id: 'p1',
  title: 'Basketbol',
  categoryId: 'spor',
  categoryLabel: 'Spor',
  startsAt: DateTime(2027, 1, 30),
  ageMin: min,
  ageMax: max,
  groups: groups,
);

const _g79 = ApplicationGroup(id: 'g1', name: 'A', minAge: 7, maxAge: 9, left: 5);
const _g1012 = ApplicationGroup(id: 'g2', name: 'B', minAge: 10, maxAge: 12, left: 5);
const _g79b = ApplicationGroup(id: 'g3', name: 'C', minAge: 7, maxAge: 9, left: 5);

ApplyPerson _p(int? age, {bool child = true}) => ApplyPerson(id: 'x', name: 'Elif', age: age, child: child);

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

    test('doğum gününden önce bir yaş küçük sayılır', () {
      final now = DateTime(2026, 12, 16);
      expect(ProgramAgeRule.ageOn(DateTime(2017, 12, 17), now), 8);
      expect(ProgramAgeRule.ageOn(DateTime(2017, 12, 16), now), 9);
      expect(ProgramAgeRule.ageOn(null, now), isNull);
    });
  });
}
