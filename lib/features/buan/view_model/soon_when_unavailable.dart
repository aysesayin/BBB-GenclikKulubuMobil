import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/app_exception.dart';

/// Canlıda ucu olmayan ya da kapalı ([UnavailableException]) sayfa (Lig, Rozetler, kapalı Pazar, Bir Adım At, puan
/// hareketleri) açık durmaz: görünüm `LeaveWhenUnavailable` ile geri döner; hata ya da "Yakında" gösterilmez
/// (11 Ara 2026). Yeniden yüklenirken (çekip yenileme) önceki hâl korunur.
mixin SoonWhenUnavailable<T> on LoadableViewModel<T> {
  bool _soon = false;

  /// Son yüklemede uç yoktu ya da kapalıydı → sayfa kapanır.
  bool get soon => _soon;

  @override
  set state(ViewState<T> value) {
    if (value is! ViewLoading<T>) {
      _soon = switch (value) {
        ViewError(:final error) => error is UnavailableException || error.code == UnavailableException.liveUnavailableCode,
        _ => false,
      };
    }
    super.state = value;
  }
}
