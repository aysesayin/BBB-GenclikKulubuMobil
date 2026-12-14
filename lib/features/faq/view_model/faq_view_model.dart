import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/models/profile/support.dart';
import '../../../data/repositories/content_repository.dart';

/// SSS (`GET icerik/sss?kategori=`): ekran bölümü bir kategori, tam sayfa hepsi. [focusId] (`/sss#soru-{id}`) açık gelir.
class FaqViewModel extends LoadableViewModel<List<FaqItem>> {
  FaqViewModel(this._repo, {this.category, this.focusId});

  final ContentRepository _repo;
  final FaqCategory? category;
  final String? focusId;

  int _open = -1;

  /// Açık soru (tek); -1 hepsi kapalı.
  int get openIndex => _open;

  @override
  Object? get memoKey => category?.name ?? '';

  @override
  Future<ApiResult<List<FaqItem>>> fetch() async {
    final r = await _repo.faq(category: category);
    if (r case Success(:final data) when focusId != null) _open = data.indexWhere((f) => f.id == focusId);
    return r;
  }

  @override
  bool isEmpty(List<FaqItem> data) => data.isEmpty;

  void toggle(int index) {
    _open = _open == index ? -1 : index;
    notify();
  }
}
