import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/profile/child_profile.dart';
import '../../../../data/models/profile/user_document.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../view_model/picked_document.dart';

/// "Belgelerim": yüklenen belgeler ve başvuru kriterleri için yeni belge. Sunucu belgeyi başvuruya değil kişiye bağlar;
/// türü (`belgeTipi`) ve sahibi (kişinin kendisi ya da çocuk) eşleşen, taramadan geçmiş belge sayılır.
class DocumentsViewModel extends LoadableViewModel<List<UserDocument>> {
  DocumentsViewModel(this._repo, {String? ownerId, String? type}) : _ownerId = ownerId, _type = type;

  final ProfileRepository _repo;

  List<ChildProfile> _children = const [];
  String? _ownerId;
  String? _type;
  PickedDocument? _picked;
  bool _uploading = false;
  AppException? _error;
  bool _tooLarge = false;

  /// Belge sahibi seçenekleri: kişinin kendisi (null) ve çocukları.
  List<ChildProfile> get children => _children;

  /// Seçili sahip: null → kişinin kendisi, yoksa çocuk kimliği.
  String? get ownerId => _ownerId;
  String? get type => _type;
  PickedDocument? get picked => _picked;
  bool get uploading => _uploading;
  AppException? get error => _error;
  bool get tooLarge => _tooLarge;
  bool get canUpload => _picked != null && !_uploading && !_tooLarge;

  @override
  Future<ApiResult<List<UserDocument>>> fetch() async {
    final (docs, kids) = await (_repo.documents(), _repo.children()).wait;
    _children = kids.dataOrNull ?? const [];
    // Bağlantıyla gelen sahip artık listede yoksa kişinin kendisine dönülür.
    if (_ownerId != null && !_children.any((c) => c.id == _ownerId)) _ownerId = null;
    return docs;
  }

  void selectOwner(String? id) {
    if (id == _ownerId || (id != null && !_children.any((c) => c.id == id))) return;
    _ownerId = id;
    notify();
  }

  void selectType(String? type) {
    if (type == _type || !DocumentTypes.all.contains(type)) return;
    _type = type;
    notify();
  }

  void pick(PickedDocument? doc) {
    _picked = doc;
    _tooLarge = doc?.tooLarge ?? false;
    _error = null;
    notify();
  }

  /// Seçili dosyayı yükler; başarıda liste yenilenir ve form temizlenir. Hata döner (ör. `dosya.gecersiz`).
  Future<AppException?> upload() async {
    final doc = _picked;
    if (doc == null || !canUpload) return null;
    _uploading = true;
    _error = null;
    notify();
    final r = await _repo.uploadDocument(path: doc.path, fileName: doc.name, childId: _ownerId, type: _type);
    _uploading = false;
    if (isDisposed) return null;
    switch (r) {
      case Success():
        _picked = null;
        notify();
        await load();
        return null;
      case Failure(:final error):
        _error = error;
        notify();
        return error;
    }
  }
}
