import '../../../../data/models/services/benefits.dart';
import '../../../../data/models/services/session.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../data/repositories/facility_repository.dart';

/// Program sayfasında seçili kişiye uygulanacak indirim (`indirim/onizleme`, mobil-program-kayit §10; site
/// `useProgramIndirimi`). Hesap sunucudadır; yanıt gelene kadar ve alınamazsa indirimsiz ücret gösterilir. Program
/// sayfası ve seans ekranı ortak kullanır.
class ProgramDiscount {
  ProgramDiscount(this._cart, this._facility, {required this.onChanged});

  final CartRepository _cart;
  final FacilityRepository _facility;
  final void Function() onChanged;

  DiscountPreview? _preview;
  (String, num, String)? _for;
  int _seq = 0;

  /// Gösterilecek indirim; yoksa null.
  DiscountPreview? get preview => _preview;

  /// Kişi, program ya da tutar değiştiyse yeniden sorar; önceki kişinin indirimi hemen kalkar. [who] null ya da
  /// [amount] 0 ise sorulmaz. Niteliğiyle ücretsiz katılan kişiye (`ucretMuafiyeti`) indirimli ücret gösterilmez.
  Future<void> request(String programId, {required num amount, required Participant? who}) async {
    final key = who == null || amount <= 0 ? null : (programId, amount, who.id);
    if (key == _for) return;
    _for = key;
    final seq = ++_seq;
    if (_preview != null) {
      _preview = null;
      onChanged();
    }
    if (key == null || who == null) return;
    final child = who.relation == Relation.child;
    final (discount, conditions) = await (
      _cart.discountPreview(programId: programId, amount: amount, childId: child ? who.id : null),
      _facility.programConditions(programId, participantId: who.id, child: child),
    ).wait;
    if (seq != _seq) return;
    final data = discount.dataOrNull;
    if (data == null || !data.applies || conditions.dataOrNull?.feeExemption != null) return;
    _preview = data;
    onChanged();
  }
}
