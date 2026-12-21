import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/profile/child_access.dart';
import '../../../l10n/l10n.dart';
import '../widgets/child_parent_note.dart';

/// Çocuk oturumunda kapalı ekrana doğrudan gelindi (bildirim, bağlantı, `push`): kısa açıklama + Keşfet'e dönüş (site
/// `/velin-yapabilir`). [permission] null → veliye ait ekran ("Bu işlemi velin yapabilir"; velisi yoksa "Velini davet
/// et" birincil eylem olur); dolu → o bölüm velin tarafından kapatıldı (bölümün adıyla).
class ChildBlockedView extends StatelessWidget {
  const ChildBlockedView({super.key, this.permission, this.access});

  final ChildPermission? permission;

  /// Yalnız testte; yoksa kapsamdan.
  final ChildAccess? access;

  void _leave(BuildContext context) => context.canPop() ? context.pop() : context.go(Routes.home);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final a = access ?? ChildAccessScope.of(context);
    final (title, message) = childRestrictionText(l, a, permission);
    final invite = childNeedsParentInvite(a, permission);
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: '', onBack: () => _leave(context)),
          Expanded(
            child: EmptyState(
              title: title,
              message: message,
              ctaLabel: invite ? l.childInviteParent : l.childBlockedBackHome,
              onCta: invite ? () => unawaited(openParentInvite()) : () => context.go(Routes.home),
              secondaryLabel: invite ? l.childBlockedBackHome : null,
              onSecondary: invite ? () => context.go(Routes.home) : null,
            ),
          ),
        ],
      ),
    );
  }
}
