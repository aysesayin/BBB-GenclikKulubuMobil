import 'dart:async';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/profile/child_approval.dart';
import '../../../../data/repositories/profile_repository.dart';

/// Veli onayı — veli tarafı: bu veliye gelen bekleyen istekler ("Onay bekleyen istekler", hesap karar 0005). Başka
/// biri velinin çocuğuna veli olarak eklenmek isteyince istek buraya düşer; veli onaylar ya da reddeder (aynı istekler
/// Bursa Hesabı'nda da görünür). Liste okunamazsa (izin yok, merkez kapalı) kart sessizce gizlenir: isteğe bağlı blok.
class ChildApprovalInboxViewModel extends BaseViewModel {
  ChildApprovalInboxViewModel(this._repo);

  final ProfileRepository _repo;

  List<IncomingChildApproval> _items = const [];
  List<IncomingChildApproval> get items => _items;

  bool _requested = false;
  bool _loading = false;

  /// Karar verilmekte olan istek (aynı anda tek karar).
  String? _decidingId;
  String? get decidingId => _decidingId;

  /// Listeyi okur; hata → boş liste (kart gizli).
  Future<void> load() async {
    if (_loading) return;
    _requested = true;
    _loading = true;
    final r = await _repo.incomingChildApprovals();
    _loading = false;
    if (isDisposed) return;
    _items = r.dataOrNull ?? const [];
    notify();
  }

  /// İlk kez gerekince okur (ekleme açık olduğu anlaşılınca).
  void ensureLoaded() {
    if (!_requested) unawaited(load());
  }

  /// Onay ([approve] true) ya da red; başarıda `null` ve istek listeden düşer. İstek yoksa / kapandıysa (404, 409)
  /// da listeden düşer, hata döner. Başka karar sürerken [CancelledException].
  Future<AppException?> decide(IncomingChildApproval item, {required bool approve}) async {
    if (_decidingId != null) return const CancelledException();
    _decidingId = item.id;
    notify();
    final r = await _repo.decideChildApproval(item.id, approve: approve);
    _decidingId = null;
    if (isDisposed) return null;
    final error = switch (r) {
      Success() => null,
      Failure(:final error) => error,
    };
    if (error == null || error is NotFoundException || error is ConflictException) {
      _items = [..._items.where((i) => i.id != item.id)];
    }
    notify();
    return error;
  }
}
