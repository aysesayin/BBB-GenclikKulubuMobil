import 'package:flutter/foundation.dart';

import '../network/api_result.dart';
import '../network/app_exception.dart';
import 'view_state.dart';

/// Tüm ViewModel'lerin tabanı. UI durumu + güvenli notify.
abstract class BaseViewModel extends ChangeNotifier {
  bool _disposed = false;
  bool get isDisposed => _disposed;

  /// dispose sonrası gelen async yanıtlarda hata vermeden notify eder.
  @protected
  void notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Tek bir ana veri kaynağı yükleyen ekranlar için kısayol.
///
/// **Anında açılış:** [memoKey] veren ekranın son başarılı verisi uygulama açıkken bellekte tutulur. Ekran yeniden
/// açıldığında iskelet yerine bu veri hemen [ViewSuccess] olarak çizilir, istek arkada sürer ve taze yanıt gelince
/// yerini alır. Bağlantı yoksa eski veri çevrimdışı şeridiyle kalır; başka hata (ör. kayıt silindi) kaydı da siler.
abstract class LoadableViewModel<T> extends BaseViewModel {
  ViewState<T> _state = const ViewIdle();
  ViewState<T> get state => _state;

  @protected
  set state(ViewState<T> value) {
    _state = value;
    _remember(value);
    notify();
  }

  /// Ekranın bellek kaydı anahtarı (ekran türüyle birlikte kullanılır): parametresiz ekran `''`, ayrıntı ekranı kayıt
  /// kimliği, süzgeçli liste süzgeç değeri. null (varsayılan) → kayıt tutulmaz. Form, ödeme, QR, sayaçlı görev gibi
  /// anlık durumu olan ekranlar null bırakır.
  @protected
  Object? get memoKey => null;

  /// Alt sınıf veriyi getirir.
  @protected
  Future<ApiResult<T>> fetch();

  /// Boş kabul edilecek veri (ör. liste boş). Varsayılan: hiçbir zaman.
  @protected
  bool isEmpty(T data) => false;

  /// Bellek kaydı yokken hemen çizilecek son başarılı yanıt (diskteki API önbelleği; ağa çıkmaz): uygulama yeniden
  /// açılınca da ekran iskelet yerine bununla açılır, taze yanıt gelince yerini alır. null (varsayılan) → iskelet.
  @protected
  T? savedData() => null;

  Future<void> load() async {
    final shown = _state.dataOrPrevious;
    final memo = shown == null ? (_recall() ?? savedData()) : null;
    // Yükleme sürerken yeniden çağrılırsa eski içerik (ViewLoading.previous) korunur; yoksa iskelet yanıp söner.
    // Ekran bu açılışta daha önce yüklendiyse (ya da diskte son yanıtı varsa) son verisi hemen çizilir (iskelet yok).
    state = memo != null ? ViewSuccess(memo) : ViewLoading(previous: shown);
    final result = await fetch();
    if (isDisposed) return;
    state = switch (result) {
      Success(:final data, :final fromCache) => isEmpty(data) ? const ViewEmpty() : ViewSuccess(data, fromCache: fromCache),
      Failure(:final error, :final cached) => ViewError(error, cached: cached ?? (error is NetworkException ? memo : null)),
    };
  }

  Future<void> refresh() => load();

  // --- Bellek kaydı (anında açılış) ---

  /// En çok bu kadar ekranın verisi tutulur; en uzun süredir açılmayan önce silinir.
  static const memoLimit = 40;

  static final Map<Object, Object> _memo = {}; // ekleme sırası = kullanım sırası
  static int _generation = 0;

  /// Bu ViewModel kurulduktan sonra kayıtlar silindiyse ([clearMemo]) yazmaz: çıkıştan önce başlamış bir isteğin
  /// yanıtı yeni oturumun kaydına karışmaz.
  final int _memoGeneration = _generation;

  /// Tüm ekran kayıtlarını siler: oturum (kişi) ya da arayüz dili değişince.
  static void clearMemo() {
    _memo.clear();
    _generation++;
  }

  Object? get _slot {
    if (_memoGeneration != _generation) return null;
    final key = memoKey;
    return key == null ? null : (runtimeType, key);
  }

  T? _recall() {
    final slot = _slot;
    if (slot == null) return null;
    final value = _memo.remove(slot);
    if (value == null) return null;
    _memo[slot] = value; // en yeni kullanılan sona
    return switch (value) {
      final T data => data,
      _ => null,
    };
  }

  void _remember(ViewState<T> value) {
    final slot = _slot;
    if (slot == null) return;
    switch (value) {
      case ViewSuccess(data: final Object data, fromCache: false):
        _memo
          ..remove(slot)
          ..[slot] = data;
        while (_memo.length > memoLimit) {
          _memo.remove(_memo.keys.first);
        }
      case ViewEmpty():
        _memo.remove(slot);
      case ViewError(:final error) when error is! NetworkException:
        _memo.remove(slot);
      default:
    }
  }
}
