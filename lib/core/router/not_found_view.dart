import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/l10n.dart';
import '../theme/app_theme.dart';
import '../widgets/state_views.dart';
import 'routes.dart';

/// Eşleşmeyen yol: kısa açıklama + Keşfet'e dönüş. Yol ve hata metni gösterilmez (dışarıdan gelmiş olabilir).
class NotFoundView extends StatelessWidget {
  const NotFoundView({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: SafeArea(
        child: EmptyState(
          title: l.routeNotFoundTitle,
          message: l.routeNotFoundMessage,
          ctaLabel: l.childBlockedBackHome,
          onCta: () => context.go(Routes.home),
        ),
      ),
    );
  }
}
