import 'package:flutter/foundation.dart';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/auth/interest_option.dart';
import '../../../../data/repositories/interests_repository.dart';

/// "İlgi alanlarım" verisi: seçenek kataloğu ve hesaptaki seçim.
class MyInterestsData {
  const MyInterestsData({required this.options, required this.saved});

  final List<InterestOption> options;
  final Set<String> saved;
}

/// Profil › İlgi alanlarım: üye kayıtta seçtiği alanları görür ve değiştirir. Kayıt tam liste olarak yazılır (canlı
/// `PUT profil/ilgi-alanlari`; boş liste seçimi temizler). Fırsatların "Önerilen" sırası seçilen alanları öne alır.
class MyInterestsViewModel extends LoadableViewModel<MyInterestsData> {
  MyInterestsViewModel(this._repo);

  final InterestsRepository _repo;

  Set<String> _saved = const {};
  final Set<String> _selected = {};

  bool _busy = false;
  bool get busy => _busy;

  Set<String> get selected => Set.unmodifiable(_selected);
  int get count => _selected.length;
  bool isSelected(String id) => _selected.contains(id);

  /// Kaydedilmemiş değişiklik var.
  bool get dirty => !setEquals(_selected, _saved);

  @override
  Future<ApiResult<MyInterestsData>> fetch() async {
    final (options, mine) = await (_repo.options(), _repo.mine()).wait;
    return switch ((options, mine)) {
      (Failure(:final error), _) || (_, Failure(:final error)) => Failure(error),
      (Success(data: final list, fromCache: final c1), Success(data: final ids, fromCache: final c2)) => _loaded(list, ids, c1 || c2),
    };
  }

  ApiResult<MyInterestsData> _loaded(List<InterestOption> options, Set<String> ids, bool fromCache) {
    // Katalogda olmayan kimlik seçimde tutulmaz (ekranda görünmeyen bir alan kayıtta kalmasın).
    final known = {for (final o in options) o.id};
    _saved = {...ids.where(known.contains)};
    _selected
      ..clear()
      ..addAll(_saved);
    return Success(MyInterestsData(options: options, saved: _saved), fromCache: fromCache);
  }

  void toggle(String id) {
    if (_busy) return;
    if (!_selected.remove(id)) _selected.add(id);
    notify();
  }

  /// Seçimi hesaba yazar. null → başarı.
  Future<AppException?> save() async {
    if (_busy || !dirty) return null;
    _busy = true;
    notify();
    final result = await _repo.save({..._selected});
    if (isDisposed) return null;
    _busy = false;
    if (result case Failure(:final error)) {
      notify();
      return error;
    }
    _saved = {..._selected};
    notify();
    return null;
  }
}
