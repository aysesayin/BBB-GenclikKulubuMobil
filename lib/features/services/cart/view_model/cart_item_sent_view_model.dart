import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/services/application_details.dart';
import '../../../../data/models/services/program_extras.dart';
import '../../../../data/repositories/cart_repository.dart';

/// Sepet kaleminde gönderilen başvuru yanıtları ve onaylanan metinler.
typedef CartItemSent = ({SubmittedApplication? answers, List<AcceptedConsent> consents});

/// Satın al ekranında kalemin "Gönderdiklerin" alt sayfası (`rezervasyon/kalem/{id}/basvuru` + `…/onaylar`).
/// İki uçtan biri düşerse diğeri gösterilir; ikisi de düşerse hata.
class CartItemSentViewModel extends LoadableViewModel<CartItemSent> {
  CartItemSentViewModel(this._repo, this.itemId);

  final CartRepository _repo;
  final String itemId;

  @override
  Future<ApiResult<CartItemSent>> fetch() async {
    final results = await Future.wait([_repo.itemApplication(itemId), _repo.itemConsents(itemId)]);
    final answers = results[0], consents = results[1];
    if (answers case Failure(:final error) when consents is Failure) return Failure(error);
    return Success((
      answers: answers.dataOrNull as SubmittedApplication?,
      consents: consents.dataOrNull as List<AcceptedConsent>? ?? const [],
    ));
  }

  @override
  bool isEmpty(CartItemSent data) => (data.answers?.isEmpty ?? true) && data.consents.isEmpty;
}
