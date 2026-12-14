import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/repositories/content_repository.dart';

/// Haber, duyuru ya da kurumsal sayfa (`icerik/sayfa/{slug}`; yayında değilse 404 → hata görünümü).
class ContentPageViewModel extends LoadableViewModel<ContentPage> {
  ContentPageViewModel(this._repo, this.slug);

  final ContentRepository _repo;
  final String slug;

  @override
  Object? get memoKey => slug;

  @override
  Future<ApiResult<ContentPage>> fetch() => _repo.page(slug);
}
