import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/profile/child_access.dart';
import '../../../l10n/l10n.dart';

/// Çocuk oturumunda kapalı ekrana doğrudan gelindi (bildirim, bağlantı, `push`): kısa açıklama + Keşfet'e dönüş.
/// [permission] null → veliye ait ekran ("Bu işlemi velin yapabilir."); dolu → o bölüm velin tarafından kapatıldı.
class ChildBlockedView extends StatelessWidget {
  const ChildBlockedView({super.key, this.permission});

  final ChildPermission? permission;

  void _leave(BuildContext context) => context.canPop() ? context.pop() : context.go(Routes.home);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final parent = permission == null;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: '', onBack: () => _leave(context)),
          Expanded(
            child: EmptyState(
              title: parent ? l.childBlockedParentTitle : l.childBlockedPermissionTitle,
              message: parent ? l.errorChildParentRequired : l.errorChildPermissionOff,
              ctaLabel: l.childBlockedBackHome,
              onCta: () => context.go(Routes.home),
            ),
          ),
        ],
      ),
    );
  }
}
