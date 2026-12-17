import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/my_rating.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/ratings_view_model.dart';
import '../widgets/rate_sheet.dart';

/// Profil › Değerlendirmelerim (`/profil/degerlendirmelerim`): yazdığı değerlendirmeler; dokununca düzenler.
class RatingsView extends StatelessWidget {
  const RatingsView({super.key});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider(create: (_) => RatingsViewModel(sl<ProfileRepository>())..load(), child: const _Body());
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<RatingsViewModel>();
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: l.profileRatingsTitle),
          Expanded(
            child: ViewStateBuilder<List<MyRating>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(),
              empty: (_) => EmptyState(title: l.profileRatingsEmptyTitle, message: l.profileRatingsEmptyMessage),
              builder: (context, items, {required offline}) => RefreshIndicator(
                onRefresh: vm.refresh,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(context).bottom + 24),
                  children: [
                    if (offline) const OfflineBanner(),
                    for (final r in items) _RatingTile(rating: r),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RatingTile extends StatelessWidget {
  const _RatingTile({required this.rating});

  final MyRating rating;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    final target = rating.target;
    final kind = switch (target) {
      RatingTarget.lesson => l.profileRatingTargetLesson,
      RatingTarget.coach => l.profileRatingTargetCoach,
      RatingTarget.facility => l.profileRatingTargetFacility,
      RatingTarget.program => l.profileRatingTargetProgram,
      null => '',
    };
    final status = switch (rating.visibility) {
      RatingVisibility.published => null,
      RatingVisibility.hidden => l.profileRatingHidden,
      RatingVisibility.reported => l.profileRatingReported,
    };
    final card = Material(
      color: p.sf,
      borderRadius: BorderRadius.circular(AppRadii.tile),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [kind, ?rating.targetName].where((s) => s.isNotEmpty).join(' · '),
              style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
            ),
            const SizedBox(height: 4),
            // Yıldızlar puan adıyla okunur, tarih ayrıca okunur; yıldız kenarı ≥3:1 (WCAG 1.4.11).
            Row(
              children: [
                Semantics(
                  label: l.a11yProfileStarsOf5(rating.score),
                  excludeSemantics: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [for (var i = 1; i <= 5; i++) RatingStar(filled: i <= rating.score, size: 18)],
                  ),
                ),
                if (rating.createdAt case final d?) ...[
                  const SizedBox(width: 8),
                  Flexible(child: Text(Fmt.fullDate(d.toLocal(), locale), style: AppTypography.body(12, color: p.mut))),
                ],
              ],
            ),
            if (rating.comment.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(rating.comment, style: AppTypography.body(13, color: p.ink)),
            ],
            if (status != null || rating.anonymous || rating.helpfulCount > 0) ...[
              const SizedBox(height: 6),
              Text(
                [
                  ?status,
                  if (rating.anonymous) l.profileRateAnonymous,
                  if (rating.helpfulCount > 0) l.profileRatingHelpful(rating.helpfulCount),
                ].join(' · '),
                style: AppTypography.body(12, color: p.mut),
              ),
            ],
          ],
        ),
      ),
    );
    if (target == null) return card.withBottomGap();
    return Pressable(
      borderRadius: BorderRadius.circular(AppRadii.tile),
      onTap: () async {
        final vm = context.read<RatingsViewModel>();
        final ok = await showRateSheet(
          context,
          target: target,
          targetId: rating.targetId,
          lessonId: rating.lessonId,
          title: rating.targetName,
        );
        if (ok) await vm.refresh();
      },
      child: card,
    ).withBottomGap();
  }
}

extension on Widget {
  Widget withBottomGap() => Padding(padding: const EdgeInsets.only(bottom: 10), child: this);
}
