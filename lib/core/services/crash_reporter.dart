import 'package:flutter/foundation.dart';

/// Çökme ve beklenmeyen hata bildirimi. Canlı pakette `LiveCrashReporter` (kendi sunucumuz), geliştirme ve mock
/// derlemesinde [DebugCrashReporter]; hangisinin kullanılacağı locator'da seçilir.
abstract interface class CrashReporter {
  /// [fatal]: çerçeve dışında kalan, yakalanmamış (uygulamayı düşürebilecek) hata.
  Future<void> record(Object error, StackTrace? stack, {bool fatal = false, String? reason});
}

/// Hataları yalnız geliştirme konsoluna yazar.
class DebugCrashReporter implements CrashReporter {
  @override
  Future<void> record(Object error, StackTrace? stack, {bool fatal = false, String? reason}) async {
    if (kDebugMode) debugPrint('[crash${fatal ? ':fatal' : ''}] ${reason ?? ''} $error\n$stack');
  }
}

/// Flutter çerçevesindeki (build, layout, çizim) ve çerçeve dışındaki (async, platform kanalı) yakalanmamış
/// hataları [reporter]'a iletir. Çerçevenin varsayılan davranışı (konsola yazma) korunur.
void installCrashHandlers(CrashReporter reporter) {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    previous?.call(details);
    reporter.record(details.exception, details.stack, reason: details.context?.toDescription());
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    reporter.record(error, stack, fatal: true);
    return true;
  };
}
