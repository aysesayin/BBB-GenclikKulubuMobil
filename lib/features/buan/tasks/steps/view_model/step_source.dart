import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:health/health.dart';
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../../core/storage/cache_store.dart';
import '../../../../../data/models/buan_tasks/steps.dart';
import '../../widgets/task_dates.dart';

/// Adım sensörü hatası: izin reddi veya donanım/platform desteği yok.
class StepSensorException implements Exception {
  const StepSensorException({required this.denied});
  final bool denied;
}

/// Cihaz adım sayacı soyutlaması (test edilebilirlik + web yedeği).
abstract interface class StepSensor {
  /// Son açılıştan bu yana toplam adım. Hata → [StepSensorException].
  Stream<int> stepsSinceBoot();
}

/// Günün toplam adımını veren kaynak (Apple Sağlık / Health Connect): değer doğrudan bugünün toplamıdır,
/// [StepTracker] ile çevrilmez.
abstract interface class DailyTotalSensor implements StepSensor {
  /// Dünün son toplamı (gece yarısından sonra bir kez daha bildirilir); okunamazsa null.
  Future<int?> yesterdayTotal();

  /// Bugünün toplamı hemen ("Adımlarımı güncelle"; akış birkaç dakikada bir okur); okunamazsa null.
  Future<int?> todayTotal();

  /// Bugünden önceki [count] günün toplamları, eskiden yeniye (haftalık grafik; sunucu geçmiş vermez). Ya [count]
  /// günün hepsi (kaydı olmayan gün 0) ya da hiçbiri: bir gün bile okunamazsa ya da izin yoksa boş.
  Future<List<StepDay>> previousDays(int count);
}

/// Canlı BU'AN adım görevi: HealthKit (iOS) / Health Connect (Android) günlük toplamı, açılışta ve 5 dakikada bir.
/// Yalnız `STEPS` okuma izni istenir. Health Connect kurulu değilse ya da okunamazsa sensör "kullanılamıyor" olur.
class HealthStepSensor implements DailyTotalSensor {
  HealthStepSensor({Health? health, this.interval = const Duration(minutes: 5)}) : _health = health ?? Health();

  final Health _health;
  final Duration interval;
  static const _types = [HealthDataType.STEPS];

  /// Elle girilen adımlar (Apple Sağlık'ta "Veri Ekle", Health Connect'e başka uygulamanın yazdığı manuel kayıt) puan
  /// görevine sayılmaz; paketin varsayılanı onları da toplar.
  Future<int?> _total(DateTime from, DateTime to) => _health.getTotalStepsInInterval(from, to, includeManualEntry: false);

  @override
  Stream<int> stepsSinceBoot() async* {
    if (kIsWeb) throw const StepSensorException(denied: false);
    try {
      await _health.configure();
      if (!await _health.isHealthConnectAvailable()) throw const StepSensorException(denied: false);
      if (defaultTargetPlatform == TargetPlatform.android) await Permission.activityRecognition.request();
      final granted = await _health.requestAuthorization(_types, permissions: const [HealthDataAccess.READ]);
      if (!granted) throw const StepSensorException(denied: true);
    } on StepSensorException {
      rethrow;
    } on Object {
      throw const StepSensorException(denied: false);
    }
    while (true) {
      final now = DateTime.now();
      yield await _total(DateTime(now.year, now.month, now.day), now) ?? 0;
      await Future<void>.delayed(interval);
    }
  }

  /// İzin istemeden bugünün toplamı (uygulama açılışındaki sessiz bildirim için). İzin daha önce adım ekranında
  /// verilmediyse ya da okunamazsa null: Android'de izin sorulur, iOS okuma iznini bildirmez (izinsiz okuma boş döner).
  Future<int?> todayTotalSilently() async {
    if (kIsWeb) return null;
    try {
      await _health.configure();
      if (!await _health.isHealthConnectAvailable()) return null;
      if (defaultTargetPlatform == TargetPlatform.android &&
          await _health.hasPermissions(_types, permissions: const [HealthDataAccess.READ]) != true) {
        return null;
      }
      final now = DateTime.now();
      return await _total(DateTime(now.year, now.month, now.day), now);
    } on Object {
      return null;
    }
  }

  @override
  Future<int?> yesterdayTotal() async {
    try {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      return await _total(today.subtract(const Duration(days: 1)), today);
    } on Object {
      return null;
    }
  }

  @override
  Future<int?> todayTotal() async {
    try {
      final now = DateTime.now();
      return await _total(DateTime(now.year, now.month, now.day), now);
    } on Object {
      return null;
    }
  }

  @override
  Future<List<StepDay>> previousDays(int count) async {
    final now = DateTime.now();
    final days = <StepDay>[];
    for (var i = count; i >= 1; i--) {
      // Takvim günüyle (yaz saati geçişinde 24 saat çıkarmak günü kaydırırdı).
      final from = DateTime(now.year, now.month, now.day - i);
      try {
        // Kayıt yoksa (null) o gün adım yok: bugünün toplamı gibi 0.
        final total = await _total(from, DateTime(now.year, now.month, now.day - i + 1));
        days.add(StepDay(date: from, steps: total ?? 0));
      } on Object {
        // Bir gün okunamadıysa hafta eksik kalır: grafik gün atlamasın, payda küçülmesin diye hiç çizilmez.
        return const [];
      }
    }
    return days;
  }
}

/// `pedometer` paketi: Android TYPE_STEP_COUNTER, iOS CMPedometer.
// Önce hareket/aktivite izni istenir (Android ACTIVITY_RECOGNITION, iOS Motion).
// TODO(varsayım): HealthKit / Health Connect ile gün boyu eşitleme (tasarımdaki "Apple Sağlık") entegrasyonda eklenecek.
class PedometerStepSensor implements StepSensor {
  const PedometerStepSensor();

  @override
  Stream<int> stepsSinceBoot() {
    if (kIsWeb) return Stream.error(const StepSensorException(denied: false));
    return Stream.fromFuture(_ensurePermission()).asyncExpand((granted) {
      if (!granted) return Stream<int>.error(const StepSensorException(denied: true));
      return _stream();
    });
  }

  static Future<bool> _ensurePermission() async {
    try {
      final perm = defaultTargetPlatform == TargetPlatform.iOS ? Permission.sensors : Permission.activityRecognition;
      final status = await perm.request();
      return status.isGranted || status.isLimited;
    } on Object {
      return true; // eklenti yoksa (test) pedometer kendi hatasını verir
    }
  }

  static Stream<int> _stream() {
    try {
      return Pedometer.stepCountStream
          .map((e) => e.steps)
          .transform(
            StreamTransformer.fromHandlers(
              handleError: (Object e, st, sink) {
                final denied = e is PlatformException && '${e.code} ${e.message}'.toLowerCase().contains('permission');
                sink.addError(StepSensorException(denied: denied));
              },
            ),
          );
    } on Object {
      return Stream.error(const StepSensorException(denied: false));
    }
  }
}

/// "Açılıştan beri" sayacını günlük adıma çevirir ve cihazda saklar.
/// Uygulama gün içinde ilk açıldığında önceki adımlar bilinemez (sunucu değeri korunur).
class StepTracker {
  StepTracker({required String? Function() read, required Future<void> Function(String) write}) : _read = read, _write = write;

  factory StepTracker.cache(CacheStore cache) => StepTracker(read: () => cache.readString(_key), write: (v) => cache.writeString(_key, v));

  static const _key = 'user.steps.tracker';
  final String? Function() _read;
  final Future<void> Function(String) _write;

  /// Ham okumayı kaydeder, bugünün cihaz adımını döndürür.
  int record(int raw, DateTime now) {
    final today = isoDay(now);
    var day = today, last = raw, acc = 0;
    try {
      final j = jsonDecode(_read() ?? '{}') as Map<String, dynamic>;
      if (j['day'] == today) {
        day = today;
        final prev = (j['last'] as num).toInt();
        acc = (j['acc'] as num).toInt() + (raw >= prev ? raw - prev : raw); // raw < prev → cihaz yeniden başladı
      }
    } on Object {
      acc = 0;
    }
    last = raw;
    unawaited(_write(jsonEncode({'day': day, 'last': last, 'acc': acc, _yesterdayKey: ?_readAt(_yesterdayKey)})));
    return acc;
  }

  static const _yesterdayKey = 'user.steps.yesterday';

  /// Dünün son toplamı bugün bildirildi mi (günde bir kez).
  bool yesterdaySent(DateTime now) => _readAt(_yesterdayKey) == isoDay(now);
  Future<void> markYesterdaySent(DateTime now) => _writeAt(_yesterdayKey, isoDay(now));

  String? _readAt(String key) {
    try {
      return (jsonDecode(_read() ?? '{}') as Map<String, dynamic>)[key] as String?;
    } on Object {
      return null;
    }
  }

  Future<void> _writeAt(String key, String value) {
    Map<String, dynamic> j;
    try {
      j = jsonDecode(_read() ?? '{}') as Map<String, dynamic>;
    } on Object {
      j = {};
    }
    return _write(jsonEncode({...j, key: value}));
  }

  /// Bugün daha önce kaydedilen cihaz adımı (sensör açılmadan önce gösterim için).
  int today(DateTime now) {
    try {
      final j = jsonDecode(_read() ?? '{}') as Map<String, dynamic>;
      return j['day'] == isoDay(now) ? (j['acc'] as num).toInt() : 0;
    } on Object {
      return 0;
    }
  }
}
