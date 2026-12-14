import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../data/models/buan_tasks/watch_video.dart';
import '../../../../../l10n/l10n.dart';
import '../../widgets/task_dates.dart';
import '../../widgets/task_icons.dart';

/// "SIRADAKİ VİDEOLAR". Canlıda öteki yapılabilir video görevleri: oynat ikonu ve ödülüyle, dokununca [onOpen] o
/// videoyu açar. Açılma zamanı olan video ([UpcomingVideo.availableAt], mock) kilitli ve dokunulmaz.
class UpNextList extends StatelessWidget {
  const UpNextList({super.key, required this.items, this.onOpen});

  final List<UpcomingVideo> items;
  final ValueChanged<UpcomingVideo>? onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final tiles = [p.tile1, p.tile2, p.tile3];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              trUpper(l.taskWatchUpNext),
              style: AppTypography.body(13, weight: FontWeight.w900, color: p.mut).copyWith(letterSpacing: .5),
            ),
          ),
          for (var i = 0; i < items.length; i++) ...[
            const SizedBox(height: 10),
            _Row(item: items[i], tile: tiles[i % tiles.length], onOpen: onOpen),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.item, required this.tile, required this.onOpen});

  final UpcomingVideo item;
  final Color tile;
  final ValueChanged<UpcomingVideo>? onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final at = item.availableAt;
    final open = at == null && onOpen != null;
    final row = Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 44,
            decoration: BoxDecoration(color: tile, borderRadius: BorderRadius.circular(12)),
            alignment: Alignment.center,
            child: open
                ? AppIcon(TaskIcons.play, size: 20, color: p.onTile, fill: p.onTile, strokeWidth: 1)
                : AppIcon(AppIcons.lock, size: 20, color: p.onTile, strokeWidth: 2.4),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(item.title, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink)),
          ),
          if (at != null) ...[
            const SizedBox(width: 8),
            Text(
              l.taskWatchAvailableIn(daysUntil(at)),
              style: AppTypography.body(12, weight: FontWeight.w900, color: p.mut),
            ),
          ] else if (item.reward > 0) ...[
            const SizedBox(width: 8),
            BuanPointsBadge(points: item.reward, height: 28),
          ],
        ],
      ),
    );
    if (!open) return row;
    return Semantics(
      button: true,
      label: l.taskWatchUpNextOpen(item.title, l.buanAmount(Fmt.number(item.reward))),
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(borderRadius: BorderRadius.circular(18), onTap: () => onOpen!(item), child: row),
      ),
    );
  }
}
