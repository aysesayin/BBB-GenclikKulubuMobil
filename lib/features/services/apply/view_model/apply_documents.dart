import '../../../../core/network/api_result.dart';
import '../../../../data/models/services/application_details.dart';
import '../../../../data/repositories/cart_repository.dart';

/// Başvuru ekranındaki istenen belgeler (proje kararı 0013): programın belge şartları katılımcıya göre gelir (önceki
/// uygun karar kişiye bağlı). Yüklenenler şart kimliğine göre tutulur; belge kişiye bağlı olduğundan katılımcı değişince
/// [reset] edilir. Ekranı yenilemek (notify) ve katılımcı değişimini denetlemek view model'in işidir.
class ApplyDocuments {
  ApplyDocuments(this._cart);

  final CartRepository _cart;

  List<RequiredDocument> _items = const [];
  bool _loading = false;
  int _seq = 0;
  final Map<String, ({String id, String name})> _uploaded = {};
  final Set<String> _uploading = {};
  final Set<String> _failed = {};

  /// Programın istediği belgeler (yoksa boş); önceki uygun kararla karşılananlarda yükleme alanı yok.
  List<RequiredDocument> get items => _items;
  bool get loading => _loading;

  /// Liste yükleniyor ya da bir dosya gönderiliyor: başvuru gönderilemez.
  bool get busy => _loading || _uploading.isNotEmpty;
  ({String id, String name})? uploaded(String requirementId) => _uploaded[requirementId];
  bool uploading(String requirementId) => _uploading.contains(requirementId);
  bool failed(String requirementId) => _failed.contains(requirementId);

  /// Yüklenmemiş zorunlu belgelerin adları (eksikler listesi).
  List<String> get missingNames => [
    for (final d in _items)
      if (d.required && d.needsUpload && !_uploaded.containsKey(d.id)) d.name,
  ];

  /// Yer tutma gövdesi: yalnız listede olan ve önceki kararla karşılanmayan şartların yüklemeleri (site
  /// `istenenBelgeGovdesi`), şart kimliği → belge kimliği.
  Map<String, String> get submitted => {
    for (final d in _items)
      if (d.needsUpload)
        if (_uploaded[d.id] case final u?) d.id: u.id,
  };

  void reset() {
    _items = const [];
    _uploaded.clear();
    _uploading.clear();
    _failed.clear();
  }

  /// Alınamazsa liste boş kalır: zorunlu belge eksikse sunucu yer tutmada `kayit.belge_eksik` ile söyler. Bu arada
  /// yeni bir istek başladıysa sonuç bırakılır ve false döner.
  Future<bool> load(String programId, {String? childId}) async {
    final seq = ++_seq;
    _loading = true;
    final r = await _cart.requiredDocuments(programId, childId: childId);
    if (seq != _seq) return false;
    _items = r.dataOrNull ?? const [];
    _loading = false;
    return true;
  }

  /// Yükleme başlar; aynı şart zaten yükleniyorsa ya da şart listede yoksa false.
  bool begin(String requirementId) {
    if (_uploading.contains(requirementId) || !_items.any((d) => d.id == requirementId)) return false;
    _uploading.add(requirementId);
    _failed.remove(requirementId);
    return true;
  }

  /// Kayıt belgesini yükler (çocuk adına başvuruda çocuğun); kimliği yer tutmada gider.
  Future<ApiResult<String>> upload({required String path, required String name, String? childId}) =>
      _cart.uploadRegistrationDocument(path: path, name: name, childId: childId);

  /// Yükleme sonucunu yazar.
  void finish(String requirementId, String name, ApiResult<String> result) {
    _uploading.remove(requirementId);
    switch (result) {
      case Success(:final data):
        _uploaded[requirementId] = (id: data, name: name);
      case Failure():
        _uploaded.remove(requirementId);
        _failed.add(requirementId);
    }
  }
}
