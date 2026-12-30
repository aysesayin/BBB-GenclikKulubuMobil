import '../../../../data/models/services/payment.dart';

/// Ödeme öncesi onaylanan metinlerin ekran durumu: yüklenen liste ve işaretli olanlar (proje kararı 0016).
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

  /// Liste geldi ve hepsi işaretli (boş listede de true: onay istenmiyor).
  bool get complete => !_loading && _items.every((c) => accepted(c.id));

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
