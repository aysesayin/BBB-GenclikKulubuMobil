import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/locator.dart';
import '../../../core/router/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../unread_notifications.dart';

/// Keşfet zili: rozet [UnreadNotifications]'tan (dinlendiği sürece 60 sn'de bir yenilenir); sayı henüz okunmadıysa
/// [fallbackCount] (akıştaki değer).
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key, required this.fallbackCount, this.background});

  final int fallbackCount;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final unread = sl.isRegistered<UnreadNotifications>() ? sl<UnreadNotifications>() : null;
    if (unread == null) return _bell(context, fallbackCount);
    return ListenableBuilder(listenable: unread, builder: (context, _) => _bell(context, unread.count ?? fallbackCount));
  }

  Widget _bell(BuildContext context, int count) => AppIconButton(
    icon: AppIcons.bell,
    semanticLabel: context.l10n.homeNotificationsSemantics(count),
    background: background,
    shadow: true,
    badge: count > 0,
    onPressed: () => context.push(Routes.notifications),
  );
}
