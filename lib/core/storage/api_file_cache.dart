import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

/// API yanıt önbelleğinin dosya deposu (Android / iOS): her kayıt `<klasör>/<anahtar özeti>` dosyasıdır, ilk satırı
/// anahtarın kendisi (özet çakışmasında yanlış kayıt okunmaz).
///
/// Önceki depo SharedPreferences'tı: açılışta tüm kayıtlar (2 MB'a kadar) `runApp`'ten önce belleğe okunuyor, Android'de
/// her yazma tüm dosyayı baştan yazıp diske zorluyor ve yanıt bu yazmayı bekliyordu. Burada açılışta yalnız klasör
/// arka planda taranır, yazma yalnız o kaydın dosyasını yazar ve kimse onu beklemez; büyük yanıtın JSON'a çevrilmesi ve
/// yazılması ayrı isolate'te olur.
class ApiFileCache {
  ApiFileCache(this.dir, {required this.maxEntries, required this.maxChars}) {
    _ready = _load();
  }

  final Directory dir;

  /// Kayıt sayısı ve toplam boyut sınırı (karakter; taranan eski dosyalarda bayt). Aşılınca en uzun süredir
  /// kullanılmayan kayıt silinir; son yazılan kayıt tek başına sınırı aşsa da kalır.
  final int maxEntries, maxChars;

  /// Bu kadar ya da daha çok öğeli liste yanıtı JSON'a ayrı isolate'te çevrilir (≈100 kayıtlık yanıt 170 KB'tır;
  /// arayüz isolate'inde düşük donanımlı telefonda bir kare kaçırırdı).
  static const isolateItems = 30;

  /// Dosya adı → boyut, en eski kullanılandan en yeniye (Dart haritası ekleme sırasını korur).
  final _index = <String, int>{};
  int _size = 0;
  late final Future<void> _ready;
  bool _loaded = false;

  /// Her yazma artan bir numara alır; aynı kayda üst üste yazılırsa yalnız en son başlayan dosyayı değiştirir.
  final _latest = <String, int>{};
  int _seq = 0;

  /// [clear] her çağrıldığında artar: temizlikten önce başlamış yazma sonuç bırakmaz (çıkıştan sonra önceki
  /// kullanıcının verisi geri gelmez).
  int _generation = 0;
  int get generation => _generation;

  /// Bu açılışta yazılmaya başlanan kayıtlar: [adopt] eski kopyayla bunların üstüne yazmaz.
  final _written = <String>{};

  /// Klasör taraması bitti mi (testler için).
  Future<void> get ready => _ready;

  /// Saklı yanıt; yoksa ya da okunamazsa null. Küçük kayıtlar için (ekran açılırken anında çizim); ağ hatasında
  /// [read] kullanılır.
  String? readSync(String key) {
    final name = nameOf(key);
    final String text;
    try {
      text = File(_path(name)).readAsStringSync();
    } on FileSystemException {
      return null;
    }
    final value = _unwrap(key, text);
    if (value != null) _touch(name, text.length);
    return value;
  }

  Future<String?> read(String key) async {
    final name = nameOf(key);
    final String text;
    try {
      text = await File(_path(name)).readAsString();
    } on FileSystemException {
      return null;
    }
    final value = _unwrap(key, text);
    if (value != null) _touch(name, text.length);
    return value;
  }

  /// Metni saklar. Dönen Future yazma bitince tamamlanır; beklemek gerekmez.
  Future<void> writeText(String key, String value) => _write(key, (tmp) async {
    final text = '$key\n$value';
    await File(tmp).writeAsString(text);
    return text.length;
  });

  /// Çözülmüş JSON'u ([jsonDecode] çıktısı) saklar; büyük listeyi ayrı isolate'te çevirip yazar.
  Future<void> writeData(String key, Object? data) {
    if (_isLarge(data)) return _write(key, (tmp) => _encodeOff(tmp, key, data));
    final text = '$key\n${jsonEncode(data)}';
    return _write(key, (tmp) async {
      await File(tmp).writeAsString(text);
      return text.length;
    });
  }

  /// Eski depodan taşınan kaydı yazar; bu açılışta aynı kayda yazılmışsa ya da dosyası varsa dokunmaz.
  Future<void> adopt(String key, String value) async {
    final name = nameOf(key);
    if (_written.contains(name)) return;
    final exists = await File(_path(name)).exists();
    if (exists || _written.contains(name)) return;
    await writeText(key, value);
  }

  Future<void> remove(String key) async {
    final name = nameOf(key);
    _latest[name] = ++_seq; // süren yazma sonuç bırakmaz
    final size = _index.remove(name);
    if (size != null) _size -= size;
    await _delete(_path(name));
  }

  Future<void> clear() async {
    _generation++;
    _written.clear();
    await _ready;
    _index.clear();
    _size = 0;
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException {
      // silinemeyen dosya bir sonraki taramada / sınır aşımında gider
    }
    try {
      await dir.create(recursive: true);
    } on FileSystemException {
      // yazmalar sessizce başarısız olur; önbellek isteğe bağlı
    }
  }

  /// [produce] geçici dosyayı yazar ve boyutu döner; yalnız en son başlayan yazma yerine taşınır.
  Future<void> _write(String key, Future<int> Function(String tmpPath) produce) async {
    final name = nameOf(key);
    final seq = ++_seq;
    _latest[name] = seq;
    _written.add(name);
    final generation = _generation;
    final tmp = _path('$name.$seq.tmp');
    try {
      final size = await produce(tmp);
      if (_latest[name] != seq || _generation != generation) {
        await _delete(tmp);
        return;
      }
      await File(tmp).rename(_path(name));
      if (_generation != generation) {
        if (_latest[name] == seq) await _delete(_path(name));
        return;
      }
      await _ready;
      _touch(name, size);
      await _evict();
    } on Object {
      await _delete(tmp);
    }
  }

  Future<void> _load() async {
    try {
      final found = await _scanOff(dir.path);
      for (final (name, size) in found) {
        // Tarama sürerken yazılan ya da okunan kayıt zaten daha yeni sırada.
        if (_index.containsKey(name)) continue;
        _index[name] = size;
        _size += size;
      }
      // Yeni kayıtlar sona: taramadan önce eklenenler (bu açılışta kullanılanlar) yeniden sona taşınır.
      final recent = [for (final e in _index.entries) if (!found.any((f) => f.$1 == e.key)) e];
      for (final e in recent) {
        _index
          ..remove(e.key)
          ..[e.key] = e.value;
      }
    } on Object {
      // klasör okunamadı: dizin boş başlar, eski dosyalar sınır hesabına girmez
    }
    _loaded = true;
    await _evict();
  }

  void _touch(String name, int size) {
    _size += size - (_index.remove(name) ?? 0);
    _index[name] = size;
  }

  Future<void> _evict() async {
    if (!_loaded) return;
    while (_index.length > 1 && (_index.length > maxEntries || _size > maxChars)) {
      final oldest = _index.keys.first;
      _size -= _index.remove(oldest)!;
      await _delete(_path(oldest));
    }
  }

  String _path(String name) => '${dir.path}${Platform.pathSeparator}$name';

  static String? _unwrap(String key, String text) {
    if (text.length <= key.length || !text.startsWith(key) || text.codeUnitAt(key.length) != 0x0A) return null;
    return text.substring(key.length + 1);
  }

  static bool _isLarge(Object? data) {
    final list = switch (data) {
      final List<Object?> l => l,
      final Map<Object?, Object?> m => m['kayitlar'] ?? m['items'] ?? m['data'],
      _ => null,
    };
    return list is List && list.length >= isolateItems;
  }

  static Future<void> _delete(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // zaten yok
    }
  }

  /// Dosya adı: anahtarın iki ayrı FNV-1a (32 bit) özeti, 16 onaltılık hane. Anahtar dosyanın ilk satırında da durur.
  static String nameOf(String key) {
    var a = 0x811c9dc5, b = 0x050c5d1f;
    for (final c in utf8.encode(key)) {
      a = ((a ^ c) * 0x01000193) & 0xFFFFFFFF;
      b = ((b ^ c) * 0x01000193) & 0xFFFFFFFF;
    }
    return '${a.toRadixString(16).padLeft(8, '0')}${b.toRadixString(16).padLeft(8, '0')}';
  }

  // Isolate.run kapanışları statik işlevlerde kurulur: örnek yöntemi içinde kurulan kapanış `this`'i (Future'lar,
  // haritalar) yakalayıp gönderilemez hale gelebilir.

  static Future<int> _encodeOff(String tmp, String key, Object? data) => Isolate.run(() {
    final text = '$key\n${jsonEncode(data)}';
    File(tmp).writeAsStringSync(text);
    return text.length;
  });

  static Future<List<(String, int)>> _scanOff(String path) => Isolate.run(() => _scan(path));

  /// Klasördeki kayıtlar, en eski değiştirilenden en yeniye. Bir dakikadan eski yarım yazmalar (.tmp) silinir.
  static List<(String, int)> _scan(String path) {
    final d = Directory(path);
    if (!d.existsSync()) {
      d.createSync(recursive: true);
      return const [];
    }
    final now = DateTime.now();
    final found = <(String, int, DateTime)>[];
    for (final e in d.listSync(followLinks: false)) {
      if (e is! File) continue;
      final stat = e.statSync();
      final name = e.uri.pathSegments.last;
      if (name.endsWith('.tmp')) {
        if (now.difference(stat.modified) > const Duration(minutes: 1)) {
          try {
            e.deleteSync();
          } on FileSystemException {
            // sonraki açılışta
          }
        }
        continue;
      }
      found.add((name, stat.size, stat.modified));
    }
    found.sort((x, y) => x.$3.compareTo(y.$3));
    return [for (final f in found) (f.$1, f.$2)];
  }
}
