import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../services/widgets/services_icons.dart';

/// Projenin görünümü: paneldeki ikon anahtarı (sitedeki ikon kataloğu) → uygulama ikonu; pembe karo (sitedeki gibi).
abstract final class ProjectLook {
  /// Katalogda karşılığı olmayan ya da boş anahtar → parıltı (sitede yıldız).
  static String icon(String key) => switch (key) {
    'swim' || 'poolIndoor' || 'poolLadder' => SvcIcons.swim,
    'wave' => SvcIcons.wave,
    'tennis' || 'racket' => AppIcons.tennis,
    'ball' || 'volleyball' || 'stadium' => AppIcons.ball,
    'basketball' => SvcIcons.basketball,
    'tableTennis' => SvcIcons.tableTennis,
    'taekwondo' => SvcIcons.fighter,
    'karate' => SvcIcons.karate,
    'judo' => SvcIcons.judo,
    'wrestling' => SvcIcons.wrestling,
    'gymnastics' => SvcIcons.gymnastics,
    'archery' => SvcIcons.archery,
    'chess' => SvcIcons.chess,
    'accessible' => SvcIcons.accessible,
    'users' || 'female' => SvcIcons.users,
    'ticket' => SvcIcons.ticket,
    'clipboard' => SvcIcons.clipboard,
    'steps' => AppIcons.steps,
    'mountain' => AppIcons.mountain,
    'tent' => AppIcons.tent,
    'compass' => AppIcons.compass,
    'building' || 'tower' || 'temple' => AppIcons.building,
    'market' => AppIcons.bag,
    'camera' => AppIcons.camera,
    'book' => AppIcons.book,
    'cap' => AppIcons.cap,
    'gamepad' => AppIcons.game,
    'meal' => AppIcons.food,
    'heart' => AppIcons.heart,
    'user' => AppIcons.user,
    'calendar' || 'calendarClock' => AppIcons.calendar,
    'clock' => AppIcons.clock,
    'gift' => AppIcons.gift,
    'tag' => AppIcons.tag,
    'qr' => AppIcons.qr,
    'chat' || 'support' => AppIcons.chat,
    'bell' => AppIcons.bell,
    'mail' => AppIcons.mail,
    'phone' || 'smartphone' => AppIcons.phone,
    'pin' || 'route' => AppIcons.pin,
    'bus' => AppIcons.bus,
    'globe' => AppIcons.globe,
    'play' => AppIcons.playCircle,
    'mic' => AppIcons.music,
    _ => AppIcons.sparkle,
  };
}

/// Projenin pembe ikon karosu.
class ProjectIconTile extends StatelessWidget {
  const ProjectIconTile({super.key, required this.icon, this.size = 52});

  final String icon;
  final double size;

  @override
  Widget build(BuildContext context) => IconTile(
    icon: ProjectLook.icon(icon),
    color: context.palette.pink,
    size: size,
    radius: size * 0.31,
    iconSize: size * 0.52,
  );
}
