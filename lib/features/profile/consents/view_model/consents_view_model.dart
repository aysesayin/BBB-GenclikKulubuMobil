import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/profile/consent.dart';
import '../../../../data/repositories/consent_repository.dart';

/// "Onaylarım": bekleyen metinler (her biri "okudum" işaretlenince toplu onay) ve verilmiş onaylar.
class ConsentsViewModel extends LoadableViewModel<List<ConsentStatus>> {
  ConsentsViewModel(this._repo, {this.programId, this.institutionId});

  final ConsentRepository _repo;

  /// Başvurudan açıldıysa programın kurumunun metin seti (karar 0015); null → genel set.
  final String? programId;

  /// Antrenman kaydı onayından açıldıysa aidatın gelir sahibi kurumunun seti (GK-038); [programId] varken kullanılmaz.
  final String? institutionId;

  final _checked = <String>{};
  bool _sending = false;
  bool get sending => _sending;

  List<ConsentStatus> get pending => [...?state.dataOrNull?.where((c) => c.pending)];
  List<ConsentStatus> get given => [...?state.dataOrNull?.where((c) => !c.pending && c.given)];

  bool isChecked(String textId) => _checked.contains(textId);

  /// Bekleyenlerin hepsi işaretli (site ile aynı: tek tek değil, hepsi birlikte onaylanır).
  bool get canApprove => !_sending && pending.isNotEmpty && pending.every((c) => _checked.contains(c.textId));

  @override
  Future<ApiResult<List<ConsentStatus>>> fetch() => _repo.consents(programId: programId, institutionId: institutionId);

  void toggle(String textId, bool on) {
    if (on ? _checked.add(textId) : _checked.remove(textId)) notify();
  }

  /// Başarıda liste yeniden okunur; sunucu hâlâ eksik tip bildirirse ya da istek düşerse hata döner.
  Future<AppException?> approve() async {
    if (!canApprove) return null;
    final ids = [for (final c in pending) c.textId!];
    _sending = true;
    notify();
    final r = await _repo.approve(ids, programId: programId, institutionId: institutionId);
    if (isDisposed) return null;
    _sending = false;
    switch (r) {
      case Failure(:final error):
        notify();
        return error;
      case Success():
        _checked.clear();
        await load();
        return null;
    }
  }
}
