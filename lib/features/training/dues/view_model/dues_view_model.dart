import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/training/athlete_dues.dart';
import '../../../../data/repositories/training_repository.dart';

class DuesOverview {
  const DuesOverview({required this.athletes, this.payments});

  final List<AthleteDues> athletes;

  /// Ödeme geçmişi; okunamadıysa null (bölüm çizilmez, aidatlar yine görünür).
  final List<DuesPayment>? payments;
}

/// Profil › Aidatlarım (web `hesabim/aidatlar`): sporcu kayıtları, ay ay aidat ve ödeme geçmişi.
class DuesViewModel extends LoadableViewModel<DuesOverview> {
  DuesViewModel(this._repo);

  final TrainingRepository _repo;

  @override
  Future<ApiResult<DuesOverview>> fetch() async {
    final paymentsFuture = _repo.duesPayments();
    final athletes = await _repo.dues();
    final payments = await paymentsFuture;
    return athletes.map((a) => DuesOverview(athletes: a, payments: payments.dataOrNull));
  }

  @override
  bool isEmpty(DuesOverview data) => data.athletes.isEmpty && (data.payments?.isEmpty ?? true);
}
