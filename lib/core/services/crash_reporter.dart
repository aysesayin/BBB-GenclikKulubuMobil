import 'package:flutter/foundation.dart';

/// Çökme ve beklenmeyen hata bildirimi. Servis seçilince (Firebase Crashlytics ya da Sentry) bu arayüzün bir
/// uygulaması yazılır ve locator'da [DebugCrashReporter] yerine bağlanır; [installCrashHandlers] değişmez.
abstract interface class CrashReporter {
  /// [fatal]: çerçeve dışında kalan, yakalanmamış (uygulamayı düşürebilecek) hata.
  Future<void> record(Object error, StackTrace? stack, {bool fatal = false, String? reason});
}

/// TODO(varsayım): çökme raporu servisi henüz seçilmedi (Crashlytics / Sentry; veri yurt dışına çıkacaksa KVKK
/// aydınlatmasına eklenmeli). O zamana dek hatalar yalnız geliştirme konsoluna yazılır.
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
