import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_file_cache.dart';

/// Hafif anahtar-değer önbelleği (tercihler, son içerikler, son aramalar).
/// Hassas veri (token, TCKN) BURAYA yazılmaz → [SecureStorage].
///
/// API yanıtları (`api.` anahtarları) [apiDir] verilince dosyalarda durur ([ApiFileCache]); verilmezse (testler, web)
/// SharedPreferences'ta.
class CacheStore {
  CacheStore(this._prefs, {Directory? apiDir})
    : _files = apiDir == null ? null : ApiFileCache(apiDir, maxEntries: maxApiEntries, maxChars: maxApiChars);

  final SharedPreferences _prefs;
  final ApiFileCache? _files;

  static Future<CacheStore> create() async {
    final (prefs, dir) = await (SharedPreferences.getInstance(), apiDirectory()).wait;
    final store = CacheStore(prefs, apiDir: dir);
    // Taşıma açılış bittikten sonra: her SharedPreferences silmesi Android'de tercih dosyasını baştan yazar, açılışla
    // yarışmasın. O zamana dek eski kayıtlar SharedPreferences'tan okunur.
    if (dir != null) unawaited(Future<void>.delayed(const Duration(seconds: 5), store.moveApiFromPrefs));
    return store;
  }

  /// API yanıtlarının klasörü; null → SharedPreferences. Testler null döndürür (`test/flutter_test_config.dart`):
  /// testte path_provider yok, widget testinde platform kanalının yanıtı da hiç gelmez (açılış bekler kalırdı).
  @visibleForTesting
  static Future<Directory?> Function() apiDirectory = _appCacheApiDirectory;

  /// Uygulamanın önbellek klasöründe `api/` (sistem yer darlığında silebilir; yedeğe girmez).
  static Future<Directory?> _appCacheApiDirectory() async {
    if (kIsWeb) return null;
    try {
      final base = await getApplicationCacheDirectory();
      return await Directory('${base.path}${Platform.pathSeparator}api').create(recursive: true);
    } on Object {
      return null;
    }
  }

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

  /// Saklı API yanıtı; okunan kayıt "yeni kullanıldı" sayılır (sınır aşılınca en son o silinir). Dosya deposunda diskten
  /// eşzamanlı okur: ekran açılırken anında çizilecek küçük kayıtlar için; ağ hatasında [readApiAsync].
  String? readApi(String key) {
    final files = _files;
    // Taşınmamış eski kayıt (güncellemeden sonraki ilk açılış) SharedPreferences'tan okunur.
    if (files != null) return files.readSync(key) ?? _stringOrNull(key);
    final value = _stringOrNull(key);
    if (value != null) _touch(key, value.length);
    return value;
  }

  Future<String?> readApiAsync(String key) async {
    final files = _files;
    if (files == null) return readApi(key);
    return await files.read(key) ?? _stringOrNull(key);
  }

  /// Ağdan gelen (çözülmüş) yanıtı saklar. Beklenmesi gerekmez ve hata fırlatmaz: yanıt önbelleğe yazılmayı beklemeden
  /// kullanılır. SharedPreferences deposunda bellekteki kopya dönmeden önce güncellenir.
  Future<void> putApi(String key, Object? data) async {
    try {
      final files = _files;
      if (files == null) return await writeApi(key, jsonEncode(data));
      await files.writeData(key, data);
    } on Object {
      // Önbellek isteğe bağlı: yazılamazsa çevrimdışında bu yanıt yok.
    }
  }

  /// API yanıtını saklar. Aynı yanıt yeniden geldiyse diske yazılmaz: büyük metin platform kanalından boşuna geçmez.
  Future<void> writeApi(String key, String value) async {
    final files = _files;
    if (files != null) return files.writeText(key, value);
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
      final files = _files;
      if (files != null) {
        await files.remove(key);
        if (!_prefs.containsKey(key)) return;
      }
    }
    await _prefs.remove(key);
  }

  int _apiEpoch = 0;

  /// [clearApiCache] her çağrıldığında, silme başlarken artar: çıkıştan önce giden isteğin çıkıştan sonra gelen yanıtı
  /// saklanmaz (bkz. DioClient).
  int get apiEpoch => _apiEpoch;

  /// Oturum kapatırken API önbelleğini temizler (tercihler kalır). Silmeler aynı anda: SharedPreferences her silmeyi
  /// ayrı yazar, sırayla beklemek çıkışı uzatırdı.
  Future<void> clearApiCache() async {
    _apiEpoch++;
    final keys = _prefs.getKeys().where((k) => k.startsWith(_apiPrefix) || k.startsWith('user.')).toList();
    await Future.wait([?_files?.clear(), for (final k in keys) _prefs.remove(k)]);
    _apiIndex = null;
    _apiChars = 0;
  }

  /// Güncellemeden sonraki ilk açılışta SharedPreferences'taki eski API kayıtlarını dosyalara taşır ve siler (bir kez).
  /// Büyükten küçüğe: Android'de her silme tercih dosyasını baştan yazar, dosya en hızlı böyle küçülür.
  @visibleForTesting
  Future<void> moveApiFromPrefs() async {
    final files = _files!;
    final generation = files.generation;
    final old = [for (final k in _prefs.getKeys()) if (k.startsWith(_apiPrefix)) (k, _stringOrNull(k))]
      ..sort((a, b) => (b.$2?.length ?? 0).compareTo(a.$2?.length ?? 0));
    for (final (key, value) in old) {
      try {
        // Çıkış yapıldıysa önceki kullanıcının kaydı taşınmaz (temizlik onları zaten sildi).
        if (value != null && files.generation == generation) await files.adopt(key, value);
        if (_prefs.containsKey(key)) await _prefs.remove(key);
      } on Object {
        // sonraki açılışta yeniden denenir
      }
    }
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
