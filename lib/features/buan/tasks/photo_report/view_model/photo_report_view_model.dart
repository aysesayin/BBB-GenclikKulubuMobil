import 'dart:async';
import 'dart:typed_data';

import '../../../../../core/base/base_view_model.dart';
import '../../../../../core/base/view_state.dart';
import '../../../../../core/network/api_result.dart';
import '../../../../../core/network/app_exception.dart';
import '../../../../../data/models/buan_tasks/photo_report.dart';
import '../../../../../data/repositories/buan_tasks_repository.dart';
import '../../buan_task_events.dart';

typedef GeoPoint = ({double lat, double lng});

enum LocationStatus { none, loading, added, denied }

/// E12 · Çek Kazan / Fikrin ile Kazan. Sekmeler sunucunun türleri (canlıda her `FOTOGRAF` ve `FIKIR` görevi; tema →
/// görev). Gönderi: fotoğraf (fotoğraf türünde) + konu (birden çok konu varsa seçilir) + metin (türün sınırlarıyla) +
/// isteğe bağlı konum. BUAN panel onayından sonra sunucuda verilir.
///
/// Konum yalnız açık rızayla: anahtar varsayılan kapalıdır, açılınca izin istenir ve konum okunur; izin yoksa anahtar
/// kapanır, fotoğraf konumsuz gider. Gönderilen konum 4 ondalığa (~11 m) yuvarlanır; her gönderiden sonra anahtar
/// yeniden kapanır. Canlıda hiç fikir / fotoğraf görevi yoksa ([unavailable]) sayfa açık durmaz.
class PhotoReportViewModel extends LoadableViewModel<List<PhotoReportType>> {
  PhotoReportViewModel(this._repo, {required Future<GeoPoint?> Function() locate, this.initialTypeId, this.initialKind})
    : _locate = locate;

  /// Yüklenince bu kimlikli tür seçili başlar: canlıda görev kodu (`?gorev=`), mock'ta tür (`?tur=idea`); yoksa ilk tür.
  final String? initialTypeId;

  /// Kimlik eşleşmezse: [ideaTypeId] → ilk fikir sekmesi (canlı kimlikler görev kodudur).
  final String? initialKind;

  /// Fikir sekmesinin genel kimliği (`?tur=idea`).
  static const ideaTypeId = 'idea';

  /// Türün sınırı gelmezse (mock) fikrin en az uzunluğu; fotoğraf notu isteğe bağlı.
  static const minIdeaLength = 10;
  static const defaultMaxLength = 1000;

  /// Önizleme adresi çözülecek en çok satır (adresler 15 dk geçerli, saklanmaz).
  static const maxPreviews = 20;

  final PhotoReportRepository _repo;
  final Future<GeoPoint?> Function() _locate;

  int _typeIndex = 0;
  String? _categoryId;
  String _note = '';
  Uint8List? _photo;
  String? _photoName;
  String? _photoMime;
  bool _shareLocation = false;
  GeoPoint? _location;
  LocationStatus _locationStatus = LocationStatus.none;
  List<PhotoReport> _mine = const [];
  final Map<String, String?> _previews = {};
  bool _submitting = false;
  AppException? _error;

  List<PhotoReportType> get types => state.dataOrNull ?? const [];
  PhotoReportType? get type => types.isEmpty ? null : types[_typeIndex.clamp(0, types.length - 1)];
  int get typeIndex => _typeIndex;
  String? get categoryId => _categoryId;
  String get note => _note;
  Uint8List? get photo => _photo;
  GeoPoint? get location => _location;
  bool get shareLocation => _shareLocation;
  LocationStatus get locationStatus => _locationStatus;
  List<PhotoReport> get mine => _mine;
  bool get submitting => _submitting;
  AppException? get error => _error;
  bool get needsPhoto => type?.requiresPhoto ?? true;

  /// Metin sınırları: türün sınırı, yoksa fikirde [minIdeaLength], fotoğraf notunda isteğe bağlı.
  int get minTextLength => type?.minTextLength ?? (needsPhoto ? 0 : minIdeaLength);
  int get maxTextLength => type?.maxTextLength ?? defaultMaxLength;

  /// Canlıda fikir / fotoğraf görevi yok ([UnavailableException]): sayfa açık durmaz ("Yakında" çizilmez).
  bool get unavailable => switch (state) {
    ViewError(:final error, cached: null) => error is UnavailableException || error.code == UnavailableException.liveUnavailableCode,
    _ => false,
  };

  /// Gönderilerim satırının görseli: mock'ta satırın adresi, canlıda belgenin kısa ömürlü önizleme adresi (hazır
  /// değilse null → yer tutucu).
  String? previewOf(PhotoReport r) => r.thumbnailUrl ?? (r.documentId == null ? null : _previews[r.documentId]);

  bool get canSubmit {
    final t = type;
    if (t == null || !t.open || _submitting) return false;
    if (t.categories.isNotEmpty && _categoryId == null) return false;
    final length = _note.trim().length;
    if (length < minTextLength || length > maxTextLength) return false;
    return !needsPhoto || _photo != null;
  }

  @override
  Future<ApiResult<List<PhotoReportType>>> fetch() => _repo.types();

  @override
  bool isEmpty(List<PhotoReportType> data) => data.isEmpty;

  @override
  Future<void> load() async {
    final mine = _repo.mine();
    await super.load();
    var i = initialTypeId == null ? -1 : types.indexWhere((t) => t.id == initialTypeId);
    // `?tur=idea` canlıda da ilk fikir sekmesini açar.
    if (i < 0 && (initialKind == ideaTypeId || initialTypeId == ideaTypeId)) i = types.indexWhere((t) => !t.requiresPhoto);
    if (i >= 0) _typeIndex = i;
    _categoryId ??= _defaultCategory(type);
    if (await mine case Success(:final data)) _mine = data;
    notify();
    await _resolvePreviews();
  }

  /// Tek konulu türde konu sabittir; çok konuluda vatandaş seçer (önceden seçili gelmez).
  static String? _defaultCategory(PhotoReportType? t) => t != null && t.categories.length == 1 ? t.categories.single.id : null;

  Future<void> _resolvePreviews() async {
    final ids = _mine.take(maxPreviews).map((r) => r.documentId).nonNulls.where((id) => !_previews.containsKey(id)).toSet().toList();
    if (ids.isEmpty) return;
    final urls = await Future.wait([for (final id in ids) _repo.photoUrl(id)]);
    if (isDisposed) return;
    for (final (i, r) in urls.indexed) {
      _previews[ids[i]] = r.dataOrNull;
    }
    notify();
  }

  void selectType(int i) {
    if (i == _typeIndex || i < 0 || i >= types.length) return;
    _typeIndex = i;
    _categoryId = _defaultCategory(type);
    if (!needsPhoto) _clearLocation();
    notify();
  }

  void selectCategory(String id) {
    _categoryId = id;
    notify();
  }

  /// Her tuşta bildirmez: form yalnız "Gönder"in durumu değişince yeniden kurulur (sayaç alanın denetleyicisini dinler).
  void setNote(String v) {
    final was = canSubmit;
    _note = v;
    if (was != canSubmit) notify();
  }

  /// Seçilen fotoğraf ([mime]: `image/jpeg` | `image/png` | `image/webp`). Konum kendiliğinden eklenmez.
  void setPhoto(Uint8List bytes, String name, {String? mime}) {
    _photo = bytes;
    _photoName = name;
    _photoMime = mime;
    notify();
  }

  /// Konum anahtarı. Açılınca izin istenir ve konum bir kez okunur; okunamazsa (izin yok, servis kapalı) anahtar
  /// kapanır ve gönderi konumsuz gider. Kapatınca konum silinir.
  Future<void> setShareLocation(bool on) async {
    if (!on) {
      _clearLocation();
      notify();
      return;
    }
    if (_locationStatus == LocationStatus.loading) return;
    _shareLocation = true;
    _locationStatus = LocationStatus.loading;
    notify();
    final p = await _locate();
    if (isDisposed) return;
    if (!_shareLocation) return;
    _location = p;
    _shareLocation = p != null;
    _locationStatus = p == null ? LocationStatus.denied : LocationStatus.added;
    notify();
  }

  void _clearLocation() {
    _shareLocation = false;
    _location = null;
    _locationStatus = LocationStatus.none;
  }

  /// ~11 m (4 ondalık), sıfırdan uzağa yuvarlama (sunucuyla aynı).
  static double round4(double v) => (v * 10000).round() / 10000;

  /// Başarılıysa oluşan gönderiyi döndürür (görünüm "incelemeye alındı" sayfasını açar).
  Future<PhotoReport?> submit() async {
    final t = type;
    if (!canSubmit || t == null) return null;
    _submitting = true;
    _error = null;
    notify();
    final loc = t.requiresPhoto && _shareLocation ? _location : null;
    final r = await _repo.submit(
      PhotoReportDraft(
        typeId: t.id,
        categoryId: t.categories.isEmpty ? null : _categoryId,
        note: _note.trim(),
        photo: t.requiresPhoto ? _photo : null,
        photoName: t.requiresPhoto ? _photoName : null,
        photoMime: t.requiresPhoto ? _photoMime : null,
        latitude: loc == null ? null : round4(loc.lat),
        longitude: loc == null ? null : round4(loc.lng),
      ),
    );
    if (isDisposed) return null;
    PhotoReport? created;
    switch (r) {
      case Success(:final data):
        created = data;
        _mine = [data, ..._mine];
        _photo = null;
        _photoName = null;
        _photoMime = null;
        _note = '';
        // Konum gönderilen fotoğrafındı: sonraki fotoğraf (başka yerde) eski konumla gitmesin, rıza yeniden istenir.
        _clearLocation();
        // Görev sunucuda ilerledi (moderasyon bekliyor): liste sessizce yenilenir, sekmenin kişi durumu da.
        BuanTaskEvents.changed();
        await _reloadTypes();
      case Failure(:final error):
        _error = error;
        // Hak / onay durumu değiştiyse (başka cihazdan gönderildi) sekme yeniden okunur, form kapanır.
        if (error is ValidationException || error is ConflictException) await _reloadTypes();
    }
    if (isDisposed) return null;
    _submitting = false;
    notify();
    return created;
  }

  /// Türleri iskelet göstermeden yeniden okur; seçili sekme kimliğiyle korunur.
  Future<void> _reloadTypes() async {
    final selected = type?.id;
    final r = await _repo.types();
    if (isDisposed) return;
    if (r case Success(:final data, fromCache: false) when data.isNotEmpty) {
      state = ViewSuccess(data);
      final i = data.indexWhere((t) => t.id == selected);
      _typeIndex = i >= 0 ? i : 0;
    }
  }

  void clearError() => _error = null;
}
