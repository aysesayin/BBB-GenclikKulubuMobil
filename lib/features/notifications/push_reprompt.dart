import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/di/locator.dart';
import '../../core/router/navigator_keys.dart';
import '../../core/services/push/push_service.dart';
import '../../core/storage/cache_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../l10n/l10n.dart';

/// Bildirim iznini vermeyen kişiye (izin destesinde "Şimdi değil" dedi ya da sistem isteminde reddetti) ilk
/// başvurudan sonra bir kez daha sorulur: o an iznin neden işe yaradığı açıktır (ödeme, kayıt onayı, ders değişikliği).
/// Bu kurulumda yalnız bir kez gösterilir; yine "Şimdi değil" denirse bir daha sorulmaz. "İzin ver"de sistem istemi
/// açılmıyorsa (kalıcı ret, Android 12 ve öncesinde kapalı bildirim) Ayarlar açılır: düğme boşa basılmış olmaz.
abstract final class PushReprompt {
  @visibleForTesting
  static const shownKey = 'pref.pushRepromptShown';

  /// Başvuru gönderildikten sonra çağrılır. [delay] yeni ekrana geçiş bitsin diye.
  static Future<void> afterApplication({
    PushService? push,
    CacheStore? cache,
    BuildContext? Function()? context,
    Future<void> Function()? openSettings,
    Duration delay = const Duration(milliseconds: 700),
  }) async {
    final p = push ?? pushService();
    if (!p.available) return;
    final store = cache ?? sl<CacheStore>();
    if (store.readBool(shownKey) ?? false) return;
    final state = await p.permission();
    if (state != PushPermission.askable && state != PushPermission.blocked) return;
    await Future<void>.delayed(delay);
    final ctx = (context ?? () => rootNavigatorKey.currentContext)();
    if (ctx == null || !ctx.mounted) return;
    // Bellekteki tercih hemen değişir (ikinci çağrı sormaz); diske yazım arkada sürer.
    unawaited(store.writeBool(shownKey, value: true));
    final blocked = state == PushPermission.blocked;
    final allow = await AppSheet.show<bool>(ctx, builder: (_) => PushRepromptBody(blocked: blocked));
    if (allow != true) return;
    // Sistem istemi bir daha açılmıyorsa tek yol uygulamanın Ayarlar sayfası (Bildirimler oradan açılır).
    final settings = openSettings ?? () async => unawaited(Geolocator.openAppSettings());
    if (blocked || !await _requestWithPrompt(p)) await settings();
  }

  /// İzni ister. İzin verildiyse ya da sistem istemi göründüyse (kişi kendisi karar verdi) true. İstem hiç görünmeden
  /// red döndüyse false: Android 12 ve öncesinde kapalı bildirim (çalışma anı izni yok) ya da izlenmemiş kalıcı ret.
  /// İstem açılınca uygulama öndeliğini kaybeder (`inactive`); ona bakılır.
  static Future<bool> _requestWithPrompt(PushService p) async {
    var prompted = false;
    final watch = AppLifecycleListener(onInactive: () => prompted = true);
    try {
      return await p.requestPermission() || prompted;
    } finally {
      watch.dispose();
    }
  }
}

/// Alt sayfanın içeriği: true → izin ver / Ayarlar'ı aç, false → şimdi değil.
class PushRepromptBody extends StatelessWidget {
  const PushRepromptBody({super.key, required this.blocked});

  /// iOS'ta reddedilmiş: düğme Ayarlar'ı açar.
  final bool blocked;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(alignment: AlignmentDirectional.centerStart, child: IconTile(icon: AppIcons.bell, color: p.teal, size: 52, radius: 16, iconSize: 26)),
        const SizedBox(height: 14),
        Semantics(header: true, child: Text(l.notifAskTitle, style: AppTypography.display(24, color: p.ink))),
        const SizedBox(height: 10),
        Text(blocked ? l.notifAskBlockedBody : l.notifAskBody, style: AppTypography.body(14, color: p.mut)),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              flex: 10,
              child: AppButton(
                label: l.notifAskLater,
                variant: AppButtonVariant.outlineInk,
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 14,
              child: AppButton(
                label: blocked ? l.notifAskOpenSettings : l.notifAskAllow,
                onPressed: () => Navigator.of(context).pop(true),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
