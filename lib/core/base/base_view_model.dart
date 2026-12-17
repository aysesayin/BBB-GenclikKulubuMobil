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
  static const memoLimit = ScreenMemo.limit;

  /// Bu ViewModel kurulduktan sonra kayıtlar silindiyse ([clearMemo]) yazmaz: çıkıştan önce başlamış bir isteğin
  /// yanıtı yeni oturumun kaydına karışmaz.
  final int _memoGeneration = ScreenMemo.generation;

  /// Tüm ekran kayıtlarını siler: oturum (kişi) ya da arayüz dili değişince.
  static void clearMemo() => ScreenMemo.clear();

  Object? get _slot {
    final key = memoKey;
    return key == null ? null : (runtimeType, key);
  }

  /// Ekranın ana veriden sonra yüklediği ikinci parça (ör. seçili havuzun hizmetleri) için aynı bellek kaydı: [part]
  /// ekran türüyle birlikte anahtardır, kayıtlar [clearMemo] ile birlikte silinir. [memoKey] null olsa da çalışır.
  @protected
  P? recallPart<P extends Object>(Object part) => switch (ScreenMemo.recall((runtimeType, #part, part), _memoGeneration)) {
    final P value => value,
    _ => null,
  };

  /// [recallPart]'ın kaydı: taze (önbellek dışı) veri yazılır; null kaydı siler (boş ya da kalıcı hata).
  @protected
  void rememberPart(Object part, Object? value) => ScreenMemo.remember((runtimeType, #part, part), value, _memoGeneration);

  T? _recall() {
    final slot = _slot;
    if (slot == null) return null;
    return switch (ScreenMemo.recall(slot, _memoGeneration)) {
      final T data => data,
      _ => null,
    };
  }

  void _remember(ViewState<T> value) {
    final slot = _slot;
    if (slot == null) return;
    switch (value) {
      case ViewSuccess(data: final Object data, fromCache: false):
        ScreenMemo.remember(slot, data, _memoGeneration);
      case ViewEmpty():
        ScreenMemo.remember(slot, null, _memoGeneration);
      case ViewError(:final error) when error is! NetworkException:
        ScreenMemo.remember(slot, null, _memoGeneration);
      default:
    }
  }
}

/// Ekranların son başarılı verisinin bellek kaydı (anında açılış): [LoadableViewModel] ve kendi yüklemesini yapan
/// ekranlar (ör. sayfalı listeler) ortak kullanır. Kayıtlar girişte, çıkışta ve dil değişince silinir ([clear]).
abstract final class ScreenMemo {
  /// En çok bu kadar kayıt tutulur; en uzun süredir kullanılmayan önce silinir.
  static const limit = 40;

  static final Map<Object, Object> _memo = {}; // ekleme sırası = kullanım sırası
  static int _generation = 0;

  /// Kayıtların kuşağı: ekran kurulurken okunur, [recall] / [remember]'a verilir. Arada [clear] çağrıldıysa eski
  /// ekran okumaz ve yazmaz (çıkıştan önce başlamış isteğin yanıtı yeni oturumun kaydına karışmaz).
  static int get generation => _generation;

  static void clear() {
    _memo.clear();
    _generation++;
  }

  static Object? recall(Object slot, int generation) {
    if (generation != _generation) return null;
    final value = _memo.remove(slot);
    if (value != null) _memo[slot] = value; // en yeni kullanılan sona
    return value;
  }

  /// [value] null → kayıt silinir.
  static void remember(Object slot, Object? value, int generation) {
    if (generation != _generation) return;
    _memo.remove(slot);
    if (value == null) return;
    _memo[slot] = value;
    while (_memo.length > limit) {
      _memo.remove(_memo.keys.first);
    }
  }
}
