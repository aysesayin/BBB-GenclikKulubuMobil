import 'dart:math' as math;

import '../../../../data/models/services/program_application.dart';
import '../../../../data/models/services/program_extras.dart';
import '../../../../data/models/services/session.dart';

/// Başvurabilecek kişi: hesabın sahibi ya da çocuğu (başvuru ekranının katılımcısı). [age] ya da [gender] null →
/// bilinmiyor; uygunluğa sunucu karar verir. [Gender.unknown] → hesapta cinsiyet yok (tek cinsiyetli seansa uymaz).
class ApplyPerson {
  const ApplyPerson({required this.id, required this.name, this.age, this.child = false, this.gender});

  /// Başvuru ekranının katılımcısı. Kişinin kendi hesabında cinsiyet yoksa [Gender.unknown] (site de öyle sayar);
  /// çocuğun cinsiyeti gelmediyse bilinmiyor (null).
  factory ApplyPerson.of(Participant x) {
    final child = x.relation == Relation.child;
    final known = x.gender == Gender.female || x.gender == Gender.male;
    return ApplyPerson(
      id: x.id,
      name: x.name,
      age: x.age > 0 ? x.age : null,
      child: child,
      gender: known ? x.gender : (child ? null : Gender.unknown),
    );
  }

  final String id, name;
  final int? age;
  final bool child;
  final Gender? gender;
}

/// [noGroup]: yaşı uyuyor ama hiçbir seans kişiye açık değil (cinsiyet ya da sunucunun başka bir kuralı).
enum AgeFit { fits, tooYoung, tooOld, unknown, noGroup }

/// [AgeFit.noGroup] nedeni: seanslar yalnız kadınlara / erkeklere, hesapta cinsiyet yok ya da başka bir kural.
enum NoGroupReason { womenOnly, menOnly, genderMissing, other }

/// Kişinin programa uyumu. [groups]: seanslı programda kişiye açık seanslar (yaş, cinsiyet ve sunucunun seans kararı);
/// [min]/[max]: yaşı uymuyorsa gösterilecek sınır; [reason]: [AgeFit.noGroup] nedeni.
class PersonFit {
  const PersonFit(this.fit, {this.groups = const [], this.min, this.max, this.reason});

  final AgeFit fit;
  final List<ApplicationGroup> groups;
  final int? min, max;
  final NoGroupReason? reason;

  /// Başvurabilir (yaşı bilinmiyorsa da: karar sunucunun).
  bool get ok => fit == AgeFit.fits || fit == AgeFit.unknown;

  /// Yaşı programın (ya da seanslarının) sınırına uymuyor.
  bool get ageBlocked => fit == AgeFit.tooYoung || fit == AgeFit.tooOld;

  /// Kişiye uyan tek seans; birden çoksa ya da hiç yoksa null.
  ApplicationGroup? get group => groups.length == 1 ? groups.single : null;
}

/// Uyum kuralının program bilgisi: yaş aralığı (`uygunluk`), seanslar ve çocuk ekleme penceresinin etiketi
/// (spor dalı, yoksa kategori).
class ProgramFitInfo {
  const ProgramFitInfo({this.ageMin, this.ageMax, this.groups = const [], this.sport = '', this.categoryLabel = ''});

  factory ProgramFitInfo.of(ProgramApplication p) => ProgramFitInfo(
    ageMin: p.minAge,
    ageMax: p.maxAge,
    groups: p.groups,
    sport: p.sport,
    categoryLabel: p.categoryLabel,
  );

  final int? ageMin, ageMax;
  final List<ApplicationGroup> groups;
  final String sport, categoryLabel;
}

/// Katılım kuralı: önce programın yaş aralığı, seanslı programda kişiye açık seanslar. Seansın kararı sunucudan
/// ([server], `gruplar/uygunluk`: başvuru ekranındaki seans satırlarıyla aynı kaynak); gelmediyse seansın yaş ve
/// cinsiyet kuralı. Kesin karar yer tutmada sunucunundur.
abstract final class ProgramAgeRule {
  static AgeFit fit(int? age, int? min, int? max) {
    if (min == null && max == null) return AgeFit.fits;
    if (age == null) return AgeFit.unknown;
    if (min != null && age < min) return AgeFit.tooYoung;
    if (max != null && age > max) return AgeFit.tooOld;
    return AgeFit.fits;
  }

  /// [server]: kişinin seans uygunluğu (grup kimliği → sunucu kararı); yoksa ya da seans listede yoksa yerel kural.
  static PersonFit of(ProgramFitInfo e, ApplyPerson who, {Map<String, GroupAvailability>? server}) {
    final base = fit(who.age, e.ageMin, e.ageMax);
    if (base == AgeFit.tooYoung || base == AgeFit.tooOld) return PersonFit(base, min: e.ageMin, max: e.ageMax);
    final groups = e.groups;
    if (groups.isEmpty) return PersonFit(base, min: e.ageMin, max: e.ageMax);
    // Yaşı bilinmiyorsa seanslar yaşa göre elenmez (sunucu karar verir).
    final match = who.age == null ? groups : groups.where((g) => fit(who.age, g.minAge, g.maxAge) == AgeFit.fits).toList();
    if (match.isNotEmpty) {
      final open = match.where((g) => allows(g, who, server)).toList();
      if (open.isEmpty) return PersonFit(AgeFit.noGroup, reason: _reason(match, who));
      return who.age == null ? PersonFit(base, groups: open, min: e.ageMin, max: e.ageMax) : PersonFit(AgeFit.fits, groups: open);
    }
    // Hiçbir seansa uymuyor: seansların kapsadığı aralık gösterilir.
    final mins = groups.map((g) => g.minAge).whereType<int>();
    final maxes = groups.map((g) => g.maxAge).whereType<int>();
    final lo = mins.isEmpty ? e.ageMin : mins.reduce(math.min);
    final hi = maxes.isEmpty ? e.ageMax : maxes.reduce(math.max);
    return PersonFit(lo != null && who.age! < lo ? AgeFit.tooYoung : AgeFit.tooOld, min: lo, max: hi);
  }

  /// Seans kişiye açık mı: sunucunun kararı geldiyse o; gelmediyse seansın cinsiyet kuralı. Kişinin cinsiyeti
  /// bilinmiyorsa (çocuk) elenmez; hesapta cinsiyet yoksa tek cinsiyetli seansa uymaz (sunucu da reddeder).
  static bool allows(ApplicationGroup g, ApplyPerson who, Map<String, GroupAvailability>? server) {
    if (server?[g.id] case final s?) return s.available;
    return !g.genderOnly || who.gender == null || who.gender == g.gender;
  }

  static NoGroupReason _reason(List<ApplicationGroup> groups, ApplyPerson who) {
    final gendered = groups.every((g) => g.genderOnly);
    if (gendered && who.gender == Gender.unknown) return NoGroupReason.genderMissing;
    final genders = groups.map((g) => g.gender).toSet();
    if (genders.length != 1 || !gendered) return NoGroupReason.other;
    return genders.single == Gender.female ? NoGroupReason.womenOnly : NoGroupReason.menOnly;
  }

  /// Doğum tarihinden bugünkü yaş.
  static int? ageOn(DateTime? birth, DateTime now) {
    if (birth == null) return null;
    var age = now.year - birth.year;
    if (DateTime(now.year, birth.month, birth.day).isAfter(DateTime(now.year, now.month, now.day))) age--;
    return age < 0 ? null : age;
  }
}
