import 'dart:async';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/profile/support.dart';
import '../../../../data/repositories/support_repository.dart';

/// Destek talebi detayı: açıklama, yazışma ve yanıt (canlı `ticket/{id}`, `ticket/{id}/mesaj`).
class TicketDetailViewModel extends LoadableViewModel<SupportTicketDetail> {
  TicketDetailViewModel(this._repo, this.id, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final SupportRepository _repo;
  final String id;
  final DateTime Function() _clock;

  /// Sunucunun kapanmış talep kodu: yanıt yazılamaz, durum yeniden okunur.
  static const closedCode = 'ticket.kapali';

  bool _sending = false;
  bool get sending => _sending;

  @override
  Object? get memoKey => id;

  @override
  Future<ApiResult<SupportTicketDetail>> fetch() => _repo.ticket(id);

  /// Yanıt gönderir. Başarıda mesaj hemen yazışmaya eklenir, güncel durum arkadan okunur; hata döner.
  Future<AppException?> send(String text) async {
    final body = text.trim();
    final data = state.dataOrNull;
    if (body.isEmpty || _sending || data == null || !data.canReply) return null;
    _sending = true;
    notify();
    final r = await _repo.reply(id, body);
    _sending = false;
    if (isDisposed) return null;
    if (r case Failure(:final error)) {
      notify();
      if (error.code == closedCode) unawaited(load());
      return error;
    }
    final now = _clock();
    state = ViewSuccess(
      data.withMessage(SupportMessage(id: 'local-${now.microsecondsSinceEpoch}', author: SupportAuthor.citizen, text: body, createdAt: now)),
    );
    unawaited(_refreshQuietly(data.messages.length + 1));
    return null;
  }

  /// Sunucudaki yazışma en az yereldeki kadar mesaj taşıyorsa yerine konur (durum da güncellenir).
  Future<void> _refreshQuietly(int atLeast) async {
    final r = await _repo.ticket(id);
    if (isDisposed) return;
    if (r case Success(:final data) when data.messages.length >= atLeast) state = ViewSuccess(data);
  }
}
