import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Hafif anahtar-değer önbelleği (tercihler, son içerikler, son aramalar).
/// Hassas veri (token, TCKN) BURAYA yazılmaz → [SecureStorage].
class CacheStore {
  CacheStore(this._prefs);

  final SharedPreferences _prefs;

  static Future<CacheStore> create() async => CacheStore(await SharedPreferences.getInstance());

  /// API yanıt önbelleğinin ([readApi] / [writeApi], `api.` anahtarları) sınırı: kayıt sayısı ve toplam karakter.
  /// Ayrıntı ekranları (`event.<id>`, `place.<id>`, haritadaki fırsatlar …) her yeni kayıtta yeni anahtar açar; sınır
  /// olmasa SharedPreferences dosyası kullanım boyunca büyürdü: açılışta tümü belleğe okunur, Android'de her yazmada
  /// dosya baştan yazılır. Sınır aşılınca en uzun süredir kullanılmayan kayıt silinir (önceki açılışlardan kalanlar
  /// önce gider); son yazılan kayıt tek başına sınırı aşsa da silinmez.
  static const maxApiEntries = 200;
  static const maxApiChars = 2000000;

  static const _apiPrefix = 'api.';

  /// `api.` anahtarları, en eski kullanılandan en yeniye, değer uzunluğuyla. İlk API okuma / yazmasında kurulur.
  Map<String, int>? _apiIndex; // Dart haritası ekleme sırasını korur
  int _apiChars = 0;

  String? readString(String key) => _prefs.getString(key);
  Future<void> writeString(String key, String value) => _prefs.setString(key, value);

  /// Saklı API yanıtı; okunan kayıt "yeni kullanıldı" sayılır (sınır aşılınca en son o silinir).
  String? readApi(String key) {
    final value = _stringOrNull(key);
    if (value != null) _touch(key, value.length);
    return value;
  }

  /// API yanıtını saklar. Aynı yanıt yeniden geldiyse diske yazılmaz: büyük metin platform kanalından boşuna geçmez.
  Future<void> writeApi(String key, String value) async {
    final unchanged = _stringOrNull(key) == value;
    _touch(key, value.length);
    if (!unchanged) await _prefs.setString(key, value);
    final index = _index;
    while (index.length > 1 && (index.length > maxApiEntries || _apiChars > maxApiChars)) {
      final oldest = index.keys.first;
      _apiChars -= index.remove(oldest)!;
      await _prefs.remove(oldest);
    }
  }

  bool? readBool(String key) => _prefs.getBool(key);
  Future<void> writeBool(String key, {required bool value}) => _prefs.setBool(key, value);

  List<String> readList(String key) => _prefs.getStringList(key) ?? const [];
  Future<void> writeList(String key, List<String> value) => _prefs.setStringList(key, value);

  Map<String, dynamic>? readJson(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      return (jsonDecode(raw) as Map).cast<String, dynamic>();
    } on Object {
      return null;
    }
  }

  Future<void> writeJson(String key, Map<String, dynamic> value) => _prefs.setString(key, jsonEncode(value));

  Future<void> remove(String key) async {
    if (key.startsWith(_apiPrefix)) {
      final removed = _apiIndex?.remove(key);
      if (removed != null) _apiChars -= removed;
    }
    await _prefs.remove(key);
  }

  /// Oturum kapatırken API önbelleğini temizler (tercihler kalır).
  Future<void> clearApiCache() async {
    for (final k in _prefs.getKeys().where((k) => k.startsWith(_apiPrefix) || k.startsWith('user.')).toList()) {
      await _prefs.remove(k);
    }
    _apiIndex = null;
    _apiChars = 0;
  }

  Map<String, int> get _index => _apiIndex ??= _buildIndex();

  Map<String, int> _buildIndex() {
    final index = <String, int>{};
    _apiChars = 0;
    for (final key in _prefs.getKeys()) {
      if (!key.startsWith(_apiPrefix)) continue;
      final length = _stringOrNull(key)?.length ?? 0;
      index[key] = length;
      _apiChars += length;
    }
    return index;
  }

  void _touch(String key, int length) {
    final index = _index;
    _apiChars += length - (index.remove(key) ?? 0);
    index[key] = length;
  }

  String? _stringOrNull(String key) => switch (_prefs.get(key)) {
    final String value => value,
    _ => null,
  };
}
