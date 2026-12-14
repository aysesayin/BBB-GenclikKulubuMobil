import 'dart:async';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/buan/buan_task.dart';
import '../../../../data/models/profile/survey.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../../../data/repositories/survey_repository.dart';
import '../../../../data/services/live/mappers/survey_mappers.dart';

/// I · Anketler: katıldığın programlar için gönderilen, yanıt bekleyen memnuniyet anketleri ve genel anketler.
/// Yanıtlanan anket bu ekranda "Yanıtlandı" olarak kalır; sunucu bir sonraki yüklemede onu artık döndürmez.
///
/// BU'AN rozeti ([rewardOf]): genel anket, yapılabilir bir ANKET görevinin şablonuna (`turVerisi.anketSablonuId`)
/// bağlıysa o görevlerin ödülüyle "+N BUAN" taşır. Şablona bağlı kural koşulsuzdan özeldir (sunucu önce onu seçer);
/// koşulsuz ANKET kuralı hangi anketin ödül alacağını söylemediği için rozet çizilmez, program anketinde de (şablon
/// kimliği yok) rozet yoktur. Görevler okunamazsa rozet yok, liste yine açılır.
class SurveysViewModel extends LoadableViewModel<List<SurveySummary>> {
  SurveysViewModel(this._repo, {BuanRepository? buan}) : _buan = buan;

  final SurveyRepository _repo;
  final BuanRepository? _buan;
  final _answered = <String>{};
  Map<String, int> _rewards = const {};

  bool isAnswered(String id) => _answered.contains(id);

  /// Bu anketi yanıtlayınca kazanılacak BU'AN (yoksa null): yalnız şablona bağlı, yapılabilir ANKET görevlerinden.
  int? rewardOf(SurveySummary s) {
    if (s.answered || isAnswered(s.id)) return null;
    final template = SurveyMappers.generalTemplateId(s.id);
    return template == null ? null : _rewards[template];
  }

  @override
  Object? get memoKey => '';

  @override
  Future<ApiResult<List<SurveySummary>>> fetch() async {
    final rewards = _loadRewards();
    final r = await _repo.pending();
    _rewards = await rewards;
    return r;
  }

  Future<Map<String, int>> _loadRewards() async {
    final buan = _buan;
    if (buan == null) return const {};
    try {
      return rewardsByTemplate(await buan.tasks());
    } on Object {
      return const {};
    }
  }

  /// Şablon kimliği → yapılabilir ANKET görevlerinin toplam ödülü (yapılabilir görevi olmayan şablon yok).
  static Map<String, int> rewardsByTemplate(ApiResult<List<BuanTaskGroup>> r) {
    if (r is! Success<List<BuanTaskGroup>>) return const {};
    final out = <String, int>{};
    final seen = <String>{};
    for (final g in r.data) {
      for (final t in g.tasks) {
        final template = t.surveyTemplateId;
        if (t.type != BuanTaskType.survey || template == null || template.isEmpty || !seen.add(t.id)) continue;
        if (t.status != BuanTaskStatus.available || t.points <= 0) continue;
        out.update(template, (v) => v + t.points, ifAbsent: () => t.points);
      }
    }
    return out;
  }

  @override
  bool isEmpty(List<SurveySummary> data) => data.isEmpty;

  void markAnswered(String id) {
    if (_answered.add(id)) notify();
  }
}
