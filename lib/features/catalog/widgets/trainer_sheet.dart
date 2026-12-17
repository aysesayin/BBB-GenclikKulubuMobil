import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/base/view_state.dart';
import '../../../core/di/locator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/catalog/catalog.dart';
import '../../../data/repositories/catalog_repository.dart';
import '../../../l10n/l10n.dart';
import '../view_model/trainer_view_model.dart';

/// Eğitmen kartı (alttan sayfa): unvan, uzmanlık, ortalama puan, biyografi (`egitmenler/{id}`).
abstract final class TrainerSheet {
  static Future<void> show(BuildContext context, String trainerId) => AppSheet.show<void>(
        context,
        builder: (_) => ChangeNotifierProvider(
          create: (_) => TrainerViewModel(sl<CatalogRepository>(), trainerId)..load(),
          child: const _Body(),
        ),
      );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<TrainerViewModel>();
    final t = vm.state.dataOrNull;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(l.ktlTrainerTitle, style: AppTypography.display(22, color: p.ink))),
          const SizedBox(height: 16),
          if (t != null)
            _Profile(trainer: t)
          else if (vm.state is! ViewError)
            const Shimmer(child: SkeletonBox(height: 96, radius: 20))
          else
            // Yükleme sonucu (alınamadı) ekran okuyucuya kendiliğinden okunur (WCAG 4.1.3).
            Semantics(
              liveRegion: true,
              child: Text(l.ktlTrainerUnavailable, style: AppTypography.body(14, weight: FontWeight.w600, color: p.mut)),
            ),
        ],
      ),
    );
  }
}

class _Profile extends StatelessWidget {
  const _Profile({required this.trainer});

  final TrainerProfile trainer;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final t = trainer;
    final avatar = t.avatarUrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ClipOval(
              child: Container(
                width: 64,
                height: 64,
                color: p.tealS,
                alignment: Alignment.center,
                child: avatar == null
                    ? AppIcon(AppIcons.user, size: 30, color: p.teal)
                    // Disk önbelleği + 64 dp'lik alan için küçültülmüş çözümleme (tam boyut indirilip çözülmesin).
                    : Semantics(
                        label: l.ktlTrainerAvatar,
                        image: true,
                        child: CachedNetworkImage(
                          imageUrl: avatar,
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                          memCacheWidth: (2 * 64 * MediaQuery.devicePixelRatioOf(context)).round(),
                          errorWidget: (_, _, _) => AppIcon(AppIcons.user, size: 30, color: p.teal),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if ((t.title ?? '').isNotEmpty) Text(t.title!, style: AppTypography.body(17, weight: FontWeight.w900, color: p.ink)),
                  const SizedBox(height: 4),
                  Text(
                    t.rating > 0 ? l.ktlTrainerRating(t.rating.toStringAsFixed(1)) : l.ktlTrainerNoRating,
                    style: AppTypography.body(13, weight: FontWeight.w800, color: p.grnT),
                  ),
                ],
              ),
            ),
          ],
        ),
        if ((t.expertise ?? '').isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(l.ktlTrainerExpertise, style: AppTypography.body(13, weight: FontWeight.w900, color: p.ink)),
          const SizedBox(height: 2),
          Text(t.expertise!, style: AppTypography.body(14, weight: FontWeight.w600, color: p.mut)),
        ],
        if ((t.bio ?? '').isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(t.bio!, style: AppTypography.body(14, weight: FontWeight.w600, height: 1.55, color: p.mut)),
        ],
      ],
    );
  }
}
