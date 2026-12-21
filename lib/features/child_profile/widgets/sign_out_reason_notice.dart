import 'package:flutter/material.dart';

import '../../../core/network/child_profile_codes.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';

/// Giriş ekranının üstünde, kapanan çocuk oturumunun nedeni (veli cihazı kaldırdı, 18 yaş; ya da çocuk profilden
/// çıktı). Neden ekran açılınca okunur ve oturumdan silinir (bir kez söylenir); ekran açık kaldıkça görünür. Neden
/// yoksa hiçbir şey çizmez.
class SignOutReasonNotice extends StatefulWidget {
  const SignOutReasonNotice({super.key, required this.session});

  final SessionController session;

  /// Kod → metin; bilinmeyen kod null.
  static String? messageFor(AppLocalizations l, String? code) => switch (code) {
    ChildProfileCodes.sessionClosed => l.childSignOutSessionClosed,
    ChildProfileCodes.profileExpired => l.childSignOutProfileExpired,
    ChildProfileCodes.leftProfile => l.childSignOutLeft,
    _ => null,
  };

  @override
  State<SignOutReasonNotice> createState() => _SignOutReasonNoticeState();
}

class _SignOutReasonNoticeState extends State<SignOutReasonNotice> {
  late final String? _reason;

  @override
  void initState() {
    super.initState();
    _reason = widget.session.signOutReason;
    widget.session.clearSignOutReason();
  }

  @override
  Widget build(BuildContext context) {
    final message = SignOutReasonNotice.messageFor(context.l10n, _reason);
    if (message == null) return const SizedBox.shrink();
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(top: 20),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: p.pinkS, borderRadius: BorderRadius.circular(AppRadii.sm)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIcon(AppIcons.lock, size: 18, color: p.pinkT, strokeWidth: 2.4),
            const SizedBox(width: 10),
            Expanded(child: Text(message, style: AppTypography.body(14, weight: FontWeight.w700, color: p.pinkT))),
          ],
        ),
      ),
    );
  }
}
