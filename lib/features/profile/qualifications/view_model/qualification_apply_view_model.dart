import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/utils/uuid.dart';
import '../../../../data/models/profile/account_extras.dart';
import '../../../../data/models/profile/account_ops.dart';
import '../../../../data/repositories/account_extras_repository.dart';
import 'qualifications_view_model.dart';

enum QualificationFormIssue { type, rate, relation, documents, documentTooLarge, consent }

/// Nitelik başvurusu formu: tür, ayrıntı (engel oranı / yakınlık), 1–3 belge, açık rıza. Merkezin kuralları istemcide
/// de denetlenir; asıl doğrulama merkezde.
class QualificationApplyViewModel extends BaseViewModel {
  QualificationApplyViewModel(this._repo, {required List<String> types, this.childId, String Function()? keyFactory})
    : types = [for (final t in QualificationRules.types) if (types.contains(t)) t],
      _newKey = keyFactory ?? uuidV4 {
    if (this.types.length == 1) _type = this.types.first;
  }

  final AccountExtrasRepository _repo;
  final String? childId;
  final String Function() _newKey;

  /// Başvurulabilir türler, tasarımdaki sırayla.
  final List<String> types;

  String? _type;
  String? get type => _type;

  String _rate = '';
  String? _relation;
  String? get relation => _relation;

  List<String> get relations => _type == null ? const [] : QualificationRules.relationsOf(_type!);
  bool get needsRate => _type == 'engelli';

  bool _consent = false;
  bool get consent => _consent;

  final List<QualificationDocument> _documents = [];
  List<QualificationDocument> get documents => List.unmodifiable(_documents);
  bool get canAddDocument => _documents.length < QualificationDocument.maxCount;

  Set<QualificationFormIssue> _issues = const {};
  Set<QualificationFormIssue> get issues => _issues;

  AppException? _error;
  AppException? get error => _error;

  /// Merkez işlemi engelledi (yeniden bağlan / yakında): sheet kapanır, liste ekranı durumu gösterir.
  AccountOpState? _blocked;
  AccountOpState? get blocked => _blocked;

  bool _submitting = false;
  bool get submitting => _submitting;

  /// Yanıt alınamayan gönderim aynı key'le tekrarlanır; girdi değişince yeni gönderim sayılır.
  String? _key;

  void setType(String value) {
    if (value == _type) return;
    _type = value;
    _relation = null;
    _rate = '';
    _changed({QualificationFormIssue.type, QualificationFormIssue.rate, QualificationFormIssue.relation});
  }

  void setRate(String value) {
    _rate = value.trim();
    _changed({QualificationFormIssue.rate});
  }

  void setRelation(String value) {
    _relation = value;
    _changed({QualificationFormIssue.relation});
  }

  void setConsent(bool value) {
    _consent = value;
    _changed({QualificationFormIssue.consent});
  }

  void addDocument(QualificationDocument doc) {
    if (!canAddDocument) return;
    if (doc.sizeBytes > QualificationDocument.maxBytes) {
      _issues = {..._issues, QualificationFormIssue.documentTooLarge};
      notify();
      return;
    }
    _documents.add(doc);
    _changed({QualificationFormIssue.documents, QualificationFormIssue.documentTooLarge});
  }

  void removeDocument(int index) {
    if (index < 0 || index >= _documents.length) return;
    _documents.removeAt(index);
    _changed({QualificationFormIssue.documentTooLarge});
  }

  void _changed(Set<QualificationFormIssue> cleared) {
    _key = null;
    _error = null;
    _issues = _issues.difference(cleared);
    notify();
  }

  int? get _rateValue {
    final v = int.tryParse(_rate);
    return v != null && v >= 1 && v <= 100 ? v : null;
  }

  /// Başarıda `true` (sheet kapanır, liste yenilenir).
  Future<bool> submit() async {
    if (_submitting) return false;
    final type = _type;
    _issues = {
      if (type == null) QualificationFormIssue.type,
      if (needsRate && _rateValue == null) QualificationFormIssue.rate,
      if (relations.isNotEmpty && _relation == null) QualificationFormIssue.relation,
      if (_documents.isEmpty) QualificationFormIssue.documents,
      if (!_consent) QualificationFormIssue.consent,
    };
    _error = null;
    if (_issues.isNotEmpty || type == null) {
      notify();
      return false;
    }
    _submitting = true;
    notify();
    final result = await _repo.applyQualification(
      type: type,
      detail: QualificationRules.detail(type: type, disabilityRate: _rateValue, relationship: _relation),
      documents: List.of(_documents),
      key: _key ??= _newKey(),
      childId: childId,
    );
    if (isDisposed) return false;
    _submitting = false;
    switch (result) {
      case Success():
        _key = null;
        notify();
        return true;
      case Failure(:final error):
        _blocked = qualificationBlockOf(error);
        // Merkez kararı verdiyse aynı gövdeyi tekrar göndermek anlamsız: yeni key. Ağ/5xx/429'da key korunur.
        if (error is ValidationException || error is ConflictException || error is ForbiddenException) _key = null;
        _error = _blocked == null ? error : null;
        notify();
        return false;
    }
  }
}
