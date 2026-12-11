import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/app_exception.dart';

/// Canlıda ucu olmayan ([UnavailableException]) BU'AN sayfası (Lig, Rozetler, kapalı Pazar) kendi tasarımını "Yakında"
/// hâlinde çizer; hata ya da ortak "Çok yakında" sayfası gösterilmez. Yeniden yüklenirken (çekip yenileme) önceki
/// hâl korunur: sayfa "Yakında" ile iskelet arasında gidip gelmez.
mixin SoonWhenUnavailable<T> on LoadableViewModel<T> {
  bool _soon = false;

  /// Son yüklemede uç yoktu.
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
