import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/models/profile/support.dart';
import '../../../data/repositories/content_repository.dart';

/// SSS sayfasında bir kategori başlığı altındaki sorular. [title] null → başlıksız grup (kategori listesi yok ya da
/// sorunun kategorisi listede değil). [indexes] düz listedeki (`state.data`) sıra numaralarıdır: açık soru tek kalır.
class FaqGroup {
  const FaqGroup({this.title, required this.indexes});

  final String? title;
  final List<int> indexes;
}

/// SSS (`GET icerik/sss?kategori=`): ekran bölümü bir kategori, tam sayfa hepsi. [focusId] (`/sss#soru-{id}`) açık gelir.
/// Tam sayfa kategorileri `icerik/sss/kategoriler`'den okur ve soruları panel sırasıyla başlıklara ayırır; liste
/// gelmezse (uç yok, hata, boş) eskisi gibi düz liste. Ekran bölümü kategori listesini okumaz.
class FaqViewModel extends LoadableViewModel<List<FaqItem>> {
  FaqViewModel(this._repo, {this.category, this.focusId});

  final ContentRepository _repo;
  final FaqCategory? category;
  final String? focusId;

  int _open = -1;
  List<FaqCategoryInfo> _categories = const [];

  /// Açık soru (tek); -1 hepsi kapalı.
  int get openIndex => _open;

  /// Panelden gelen kategoriler (sıralı, adı dolu); bölüm modunda ya da uç yoksa boş.
  List<FaqCategoryInfo> get categories => _categories;

  @override
  Object? get memoKey => category?.name ?? '';

  @override
  Future<ApiResult<List<FaqItem>>> fetch() async {
    final ApiResult<List<FaqItem>> r;
    if (category == null) {
      final (items, cats) = await (_repo.faq(), _repo.faqCategories()).wait;
      r = items;
      _categories = cats;
    } else {
      r = await _repo.faq(category: category);
    }
    if (r case Success(:final data) when focusId != null) _open = data.indexWhere((f) => f.id == focusId);
    return r;
  }

  @override
  bool isEmpty(List<FaqItem> data) => data.isEmpty;

  /// [items] kategori sırasıyla başlıklara ayrılır; sorusu olmayan kategori çizilmez, listede olmayan koddaki sorular
  /// sonda başlıksız kalır (ad uydurulmaz). Kategori yoksa tek başlıksız grup.
  List<FaqGroup> groupsOf(List<FaqItem> items) {
    final all = [for (var i = 0; i < items.length; i++) i];
    if (_categories.isEmpty) return [FaqGroup(indexes: all)];
    final known = {for (final c in _categories) c.code};
    final groups = <FaqGroup>[
      for (final c in _categories)
        if (all.where((i) => items[i].category == c.code).toList() case final ids when ids.isNotEmpty)
          FaqGroup(title: c.name, indexes: ids),
    ];
    final rest = all.where((i) => !known.contains(items[i].category)).toList();
    if (rest.isNotEmpty) groups.add(FaqGroup(indexes: rest));
    return groups;
  }

  void toggle(int index) {
    _open = _open == index ? -1 : index;
    notify();
  }
}
