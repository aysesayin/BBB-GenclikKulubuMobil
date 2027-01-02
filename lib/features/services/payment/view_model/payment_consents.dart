import '../../../../data/models/services/payment.dart';

/// Ödeme öncesi onayların ekran durumu: hukuki metinler ve işaretli olanlar (proje kararı 0016), altlarında iade
/// koşulu kutusu (0017).
class PaymentConsents {
  List<PaymentConsent> _items = const [];
  List<PaymentConsent> get items => _items;

  final _accepted = <String>{};

  bool _loading = false;
  bool get loading => _loading;

  /// Son yükleme sonuçsuz kaldı.
  bool _failed = false;
  bool get failed => _failed;

  bool accepted(String id) => _accepted.contains(id);

  /// `onayMetniIdler`: yürürlükteki metinlerden işaretli olanlar.
  List<String> get acceptedIds => [for (final c in _items) if (accepted(c.id)) c.id];

  RefundTerm? _term;
  String? _acceptedTerm;

  /// Ön bilgiden gelen iade koşulu. Cümlesi değişmediyse işareti korunur, değiştiyse düşer.
  set refundTerm(RefundTerm? value) => _term = value;

  /// Gösterilen iade koşulu; yoksa ya da bu sürüm metnini bilmiyorsa null (kutu çizilmez, onay gönderilmez).
  RefundTerm? get refundTerm => _term?.credit == null ? null : _term;

  /// Sunucu bu sürümün bilmediği bir metni onaylatmak istiyor.
  bool get refundTermUnsupported => _term != null && _term!.credit == null;

  bool get refundTermAccepted => refundTerm != null && _acceptedTerm == _term!.version;

  void acceptRefundTerm({required bool value}) => _acceptedTerm = value ? refundTerm?.version : null;

  /// Sunucu onayı eksik saydı: kutu yeniden işaretlenir.
  void clearRefundTerm() => _acceptedTerm = null;

  /// Ekrandaki onay kutusu sayısı.
  int get boxCount => _items.length + (refundTerm == null ? 0 : 1);

  PaymentApprovals get approvals => PaymentApprovals(consentIds: acceptedIds, refundTerm: refundTermAccepted);

  /// Liste geldi ve bütün kutular işaretli (kutu yokken de true: onay istenmiyor).
  bool get complete => !_loading && _items.every((c) => accepted(c.id)) && (refundTerm == null || refundTermAccepted);

  void begin() {
    _loading = true;
    _accepted.clear();
  }

  /// [items] null → metinler alınamadı.
  void finish(List<PaymentConsent>? items) {
    _loading = false;
    _failed = items == null;
    _items = items ?? const [];
  }

  void accept(String id, {required bool value}) => value ? _accepted.add(id) : _accepted.remove(id);
}
