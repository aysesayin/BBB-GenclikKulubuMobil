import 'dart:async';
import 'dart:math' as math;

import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/events/event_detail.dart';
import '../../../data/models/services/program_application.dart';
import '../../../data/repositories/profile_repository.dart';

/// Başvurabilecek kişi: hesabın sahibi ya da çocuğu. Kimlikler başvuru ekranının katılımcı kimlikleriyle aynıdır
/// (ikisi de `profil` ve `profil/cocuklar` uçlarından). [age] null → bilinmiyor; uygunluğa sunucu karar verir.
class ApplyPerson {
  const ApplyPerson({required this.id, required this.name, this.age, this.child = false});

  final String id, name;
  final int? age;
  final bool child;
}

enum AgeFit { fits, tooYoung, tooOld, unknown }

/// Kişinin programa uyumu. [groups]: seanslı programda kişinin yaşına uyan seanslar (önce kişi, sonra seans);
/// [min]/[max]: uymuyorsa gösterilecek sınır.
class PersonFit {
  const PersonFit(this.fit, {this.groups = const [], this.min, this.max});

  final AgeFit fit;
  final List<ApplicationGroup> groups;
  final int? min, max;

  /// Başvurabilir (yaşı bilinmiyorsa da: karar sunucunun).
  bool get ok => fit == AgeFit.fits || fit == AgeFit.unknown;

  /// Kişiye uyan tek seans (kendiliğinden seçilir); birden çoksa kişi seçer, hiç yoksa null.
  ApplicationGroup? get group => groups.length == 1 ? groups.single : null;
}

/// Yaş kuralı: önce programın aralığı, seanslı programda kişinin yaşına uyan seanslar. Seans kişiden sonra seçilir:
/// tek seans uyuyorsa o, birkaçı uyuyorsa yalnız onlar arasından.
abstract final class ProgramAgeRule {
  static AgeFit fit(int? age, int? min, int? max) {
    if (min == null && max == null) return AgeFit.fits;
    if (age == null) return AgeFit.unknown;
    if (min != null && age < min) return AgeFit.tooYoung;
    if (max != null && age > max) return AgeFit.tooOld;
    return AgeFit.fits;
  }

  static PersonFit of(EventDetail e, ApplyPerson who) {
    final base = fit(who.age, e.ageMin, e.ageMax);
    if (base == AgeFit.tooYoung || base == AgeFit.tooOld) return PersonFit(base, min: e.ageMin, max: e.ageMax);
    final groups = e.groups;
    // Yaşı bilinmiyorsa seanslar elenmez (sunucu karar verir).
    if (groups.isEmpty || who.age == null) return PersonFit(base, groups: groups, min: e.ageMin, max: e.ageMax);
    final match = groups.where((g) => fit(who.age, g.minAge, g.maxAge) == AgeFit.fits).toList();
    if (match.isNotEmpty) return PersonFit(AgeFit.fits, groups: match);
    // Hiçbir seansa uymuyor: seansların kapsadığı aralık gösterilir.
    final mins = groups.map((g) => g.minAge).whereType<int>();
    final maxes = groups.map((g) => g.maxAge).whereType<int>();
    final lo = mins.isEmpty ? e.ageMin : mins.reduce(math.min);
    final hi = maxes.isEmpty ? e.ageMax : maxes.reduce(math.max);
    return PersonFit(lo != null && who.age! < lo ? AgeFit.tooYoung : AgeFit.tooOld, min: lo, max: hi);
  }

  /// Doğum tarihinden bugünkü yaş.
  static int? ageOn(DateTime? birth, DateTime now) {
    if (birth == null) return null;
    var age = now.year - birth.year;
    if (DateTime(now.year, birth.month, birth.day).isAfter(DateTime(now.year, now.month, now.day))) age--;
    return age < 0 ? null : age;
  }
}

/// Program sayfasında "kimler katılabilir": hesabın sahibi ve çocukları. Yalnız oturum açıkken yüklenir; alınamazsa
/// sayfa eski akışla sürer (başvuru ekranı kişiyi yine sorar).
class ApplyPeopleViewModel extends LoadableViewModel<List<ApplyPerson>> {
  ApplyPeopleViewModel(this._profile, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final ProfileRepository _profile;
  final DateTime Function() _now;

  List<ApplyPerson> get people => state.dataOrNull ?? const [];

  bool _requested = false;

  /// Oturum açıkken ilk çizimde bir kez yükler (çizim sırasında bildirim olmasın diye bir sonraki adımda).
  void ensureLoaded() {
    if (_requested) return;
    _requested = true;
    scheduleMicrotask(() {
      if (!isDisposed) load();
    });
  }

  ApplyPerson? get self => people.where((p) => !p.child).firstOrNull;
  List<ApplyPerson> get children => people.where((p) => p.child).toList();

  @override
  Object? get memoKey => '';

  @override
  Future<ApiResult<List<ApplyPerson>>> fetch() async {
    final (me, kids) = await (_profile.me(), _profile.children()).wait;
    final list = kids.dataOrNull ?? const [];
    return me.map(
      (u) => [
        ApplyPerson(id: u.id, name: u.firstName, age: ProgramAgeRule.ageOn(u.birthDate, _now())),
        // Yaşı gelmeyen çocukta (0) karar sunucuya kalır.
        for (final c in list) ApplyPerson(id: c.id, name: c.displayName, age: c.age > 0 ? c.age : null, child: true),
      ],
    );
  }
}
