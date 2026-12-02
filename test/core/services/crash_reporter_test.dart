import 'dart:ui';

import 'package:bbb_genclik_kulubu_app/core/services/crash_reporter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

class _Recorded {
  _Recorded(this.error, {required this.fatal});
  final Object error;
  final bool fatal;
}

class _FakeReporter implements CrashReporter {
  final records = <_Recorded>[];

  @override
  Future<void> record(Object error, StackTrace? stack, {bool fatal = false, String? reason}) async =>
      records.add(_Recorded(error, fatal: fatal));
}

void main() {
  late FlutterExceptionHandler? flutterHandler;
  late ErrorCallback? platformHandler;
  late _FakeReporter reporter;
  var forwarded = 0;

  setUp(() {
    flutterHandler = FlutterError.onError;
    platformHandler = PlatformDispatcher.instance.onError;
    forwarded = 0;
    // Önceki işleyici (çerçevenin konsola yazması) korunmalı: sayaçla izlenir.
    FlutterError.onError = (_) => forwarded++;
    reporter = _FakeReporter();
    installCrashHandlers(reporter);
  });

  tearDown(() {
    FlutterError.onError = flutterHandler;
    PlatformDispatcher.instance.onError = platformHandler;
  });

  test('çerçeve hatası raporlanır, önceki işleyici de çalışır', () {
    final error = StateError('çizim hatası');
    FlutterError.onError!(FlutterErrorDetails(exception: error));

    expect(reporter.records.single.error, error);
    expect(reporter.records.single.fatal, isFalse);
    expect(forwarded, 1);
  });

  test('çerçeve dışı hata ölümcül olarak raporlanır ve işlenmiş sayılır', () {
    final error = Exception('async hata');
    final handled = PlatformDispatcher.instance.onError!(error, StackTrace.current);

    expect(handled, isTrue);
    expect(reporter.records.single.error, error);
    expect(reporter.records.single.fatal, isTrue);
  });
}
