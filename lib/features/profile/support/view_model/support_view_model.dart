import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/profile/delete_request.dart';
import '../../../../data/models/profile/support.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../../../data/repositories/support_repository.dart';
import '../../view_model/picked_document.dart';

class SupportData {
  const SupportData({required this.tickets, required this.faq, this.categories = const []});

  final List<SupportTicket> tickets;
  final List<FaqItem> faq;

  /// Formdaki konular (sitedeki destek formuyla aynı, panelden yönetilir). Alınamazsa boş: form gönderilemez.
  final List<SupportCategory> categories;
}

enum SupportFormIssue { topicMissing, subjectShort, messageShort, tooLarge }

/// I6 · Destek: konu + başlık + mesaj formu (sitedeki gibi), taleplerim, SSS, KVKK silme talebi.
/// SSS ya da konular alınamazsa ekran yine açılır (bölüm boş, formda uyarı); taleplerim zorunludur.
///
/// [legalOnly] (çocuk oturumu): destek talepleri ve hesap silme veliye ait; yalnız SSS ve yasal metinler okunur,
/// talep listesi ve konular istenmez.
class SupportViewModel extends LoadableViewModel<SupportData> {
  SupportViewModel(this._support, this._profile, {this.legalOnly = false});

  final SupportRepository _support;
  final ProfileRepository _profile;
  final bool legalOnly;

  /// Sunucu ve site sınırları: başlık 3–200, mesaj en az 10 (en çok 5000) karakter.
  static const minSubjectLength = 3;
  static const maxSubjectLength = 200;
  static const minMessageLength = 10;
  static const maxMessageLength = 5000;

  /// Seçili konu; başta seçili değil (site gibi "Seç").
  String? _categoryId;
  String? get categoryId => _categoryId;

  PickedDocument? _attachment;
  PickedDocument? get attachment => _attachment;

  bool _sending = false;
  bool get sending => _sending;

  SupportFormIssue? _issue;
  SupportFormIssue? get issue => _issue;

  AppException? _error;
  AppException? get error => _error;

  /// Son gönderimde talep açıldı ama ek eklenemedi (`error` ek hatasıdır).
  bool _attachmentFailed = false;
  bool get attachmentFailed => _attachmentFailed;

  /// Açık SSS satırı (tasarımda ilki açık); -1 → hepsi kapalı.
  int _openFaq = 0;
  int get openFaq => _openFaq;

  @override
  Object? get memoKey => legalOnly ? 'yasal' : '';

  @override
  Future<ApiResult<SupportData>> fetch() async {
    if (legalOnly) {
      final faq = await _support.faq();
      final cached = switch (faq) {
        Success(:final fromCache) => fromCache,
        Failure() => false,
      };
      return Success(SupportData(tickets: const [], faq: faq.dataOrNull ?? const []), fromCache: cached);
    }
    final (tickets, faq, categories) = await (_support.tickets(), _support.faq(), _support.categories()).wait;
    final topics = categories.dataOrNull ?? const <SupportCategory>[];
    // Seçili konu panelden kapatıldıysa seçim düşer.
    if (_categoryId != null && !topics.any((c) => c.id == _categoryId)) _categoryId = null;
    return switch (tickets) {
      Failure(:final error) => Failure(error),
      Success(:final data, :final fromCache) => Success(
        SupportData(tickets: data, faq: faq.dataOrNull ?? const [], categories: topics),
        fromCache: fromCache,
      ),
    };
  }

  void setCategory(String value) {
    _categoryId = value;
    if (_issue == SupportFormIssue.topicMissing) _issue = null;
    notify();
  }

  void setAttachment(PickedDocument? doc) {
    if (doc != null && doc.tooLarge) {
      _issue = SupportFormIssue.tooLarge;
      notify();
      return;
    }
    _attachment = doc;
    if (_issue == SupportFormIssue.tooLarge) _issue = null;
    notify();
  }

  void toggleFaq(int index) {
    _openFaq = _openFaq == index ? -1 : index;
    notify();
  }

  void clearIssue() {
    if (_issue == null && _error == null) return;
    _issue = null;
    _error = null;
    _attachmentFailed = false;
    notify();
  }

  SupportFormIssue? _validate(String subject, String message) {
    if (_categoryId == null) return SupportFormIssue.topicMissing;
    if (subject.length < minSubjectLength) return SupportFormIssue.subjectShort;
    if (message.length < minMessageLength) return SupportFormIssue.messageShort;
    return null;
  }

  /// Başarılıysa oluşan talep döner ve "Taleplerim" başına eklenir; seçili konu kalır (site gibi).
  Future<SupportTicket?> submit({required String subject, required String message}) async {
    if (_sending) return null;
    final title = subject.trim(), text = message.trim();
    _error = null;
    _attachmentFailed = false;
    _issue = _validate(title, text);
    if (_issue != null) {
      notify();
      return null;
    }
    _sending = true;
    notify();
    final att = _attachment;
    final result = await _support.submit(
      categoryId: _categoryId!,
      subject: title,
      message: text,
      attachmentPath: att?.path,
      attachmentName: att?.name,
    );
    _sending = false;
    if (isDisposed) return null;
    switch (result) {
      case Success(:final data):
        _added(data);
        return data;
      // Talep açıldı ama ek yüklenemedi: tekrar gönderimde ikinci talep açılmasın diye
      // kısmi başarı sayılır; ek hatası formda gösterilir.
      case Failure(:final error, :final cached?):
        _error = error;
        _attachmentFailed = true;
        _added(cached);
        return cached;
      case Failure(:final error):
        _error = error;
        notify();
        return null;
    }
  }

  void _added(SupportTicket data) {
    _attachment = null;
    final current = state.dataOrNull;
    if (current != null) {
      state = ViewSuccess(
        SupportData(
          tickets: [data, ...current.tickets.where((t) => t.id != data.id)],
          faq: current.faq,
          categories: current.categories,
        ),
      );
    } else {
      notify();
    }
  }

  /// KVKK hesap silme talebi; başarıda makbuz döner.
  Future<ApiResult<DeleteRequestReceipt>> requestDeletion() => _profile.requestDeletion();
}
