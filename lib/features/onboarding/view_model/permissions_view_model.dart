import '../../../core/base/base_view_model.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/session_controller.dart';
import '../permission_gateway.dart';

/// A8 · İzin kartı destesi. Her kart "İzin Ver" (sağa fırlar → OS istemi) ya da
/// "Şimdi değil" (sola fırlar). Bitince "Hazırsın!" → [next] (mock: İlk günün listesi).
class PermissionsViewModel extends BaseViewModel {
  PermissionsViewModel(this._gateway, this._session, {this.cards = OnbPermission.values, this.next = Routes.firstDay});

  final PermissionGateway _gateway;
  final SessionController _session;

  /// Desteki kartlar (üstten alta). Canlı: yalnız konum ([liveCards]).
  final List<OnbPermission> cards;

  /// Bitince gidilecek rota.
  final String next;

  /// Canlıda bildirim (push kurulu değil) ve hareket (BUAN adım sayar) izinlerinin karşılığı yok.
  static const liveCards = [OnbPermission.location];

  /// Canlı giriş / kayıt sonrası: izin kartları bu cihazda gösterilmediyse önce onlar, sonra [next].
  static String routeAfterSignIn({required bool shown, required String next}) =>
      shown ? next : Uri(path: Routes.permissions, queryParameters: {'next': next}).toString();

  /// Kart kararı: true → izin verildi, false → şimdi değil / reddedildi.
  final Map<OnbPermission, bool> _results = {};

  /// Fırlatma yönü (görünüm animasyonu): true → sağ.
  final Map<OnbPermission, bool> _flungRight = {};

  bool _busy = false;
  bool get busy => _busy;

  /// Sıradaki (üstteki) kartın indeksi; hepsi bittiyse [cards.length].
  int get current {
    final i = cards.indexWhere((c) => !_flungRight.containsKey(c));
    return i < 0 ? cards.length : i;
  }

  bool get done => current >= cards.length;
  int get granted => _results.values.where((v) => v).length;

  bool? flungRight(OnbPermission p) => _flungRight[p];
  bool? result(OnbPermission p) => _results[p];

  Future<void> allow() async {
    if (done || _busy) return;
    final p = cards[current];
    _flungRight[p] = true;
    _busy = true;
    notify();
    // Kart önce fırlar, OS diyaloğu ardından gelir.
    final ok = await _gateway.request(p);
    _results[p] = ok;
    _busy = false;
    notify();
  }

  void skip() {
    if (done || _busy) return;
    final p = cards[current];
    _flungRight[p] = false;
    _results[p] = false;
    notify();
  }

  /// "Şehre çık": onboarding tamamlandı → [next].
  Future<String> finish() async {
    // TODO(varsayım): İzin tercihleri /users/me/preferences'a profil özelliği yazacak; burada yalnız OS izni istenir.
    await _session.markOnboardingSeen();
    await _session.markPermissionsShown();
    return next;
  }
}
