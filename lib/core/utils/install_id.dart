import 'dart:math';

import '../storage/cache_store.dart';

/// Kurulumda bir kez üretilen opak rastgele kimlik (BU'AN adım bildiriminde `cihazKimligi`). Reklam kimliği ya da
/// donanım seri numarası değil; sunucu ham saklamaz (HMAC özeti).
String installId(CacheStore cache) {
  const key = 'device.install_id';
  final saved = cache.readString(key);
  if (saved != null && saved.isNotEmpty) return saved;
  final r = Random.secure();
  final id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  cache.writeString(key, id);
  return id;
}
