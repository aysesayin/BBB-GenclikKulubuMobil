import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/base/view_state.dart';
import '../../../core/di/locator.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/profile/my_rating.dart';
import '../../../data/models/ratings/public_rating.dart';
import '../../../data/repositories/rating_repository.dart';
import '../../../l10n/l10n.dart';
import '../../profile/widgets/confirm_sheet.dart';
import '../../profile/widgets/profile_ui.dart';
import '../view_model/ratings_section_view_model.dart';

/// Detay ekranlarında (program, tesis) başkalarının değerlendirmeleri: ortalama, yorumlar, "Faydalı" ve "Bildir".
/// Canlı uç yoksa ya da depo kayıtlı değilse hiç yer kaplamaz.
class RatingsSection extends StatelessWidget {
  const RatingsSection({super.key, required this.target, required this.targetId});

  final RatingTarget target;
  final String targetId;

  @override
  Widget build(BuildContext context) {
    if (targetId.isEmpty || !sl.isRegistered<RatingRepository>()) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      key: ValueKey('ratings-${target.code}-$targetId'),
      create: (_) => RatingsSectionViewModel(sl<RatingRepository>(), target: target, targetId: targetId)..load(),
      child: const _Body(),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<RatingsSectionViewModel>();
    if (vm.hidden) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    final page = vm.state.dataOrPrevious;
    final Widget body = switch (vm.state) {
      _ when page != null => _List(page: page),
      ViewError(:final error) => Row(
        children: [
          Expanded(
            child: Text(errorMessageOf(context, error), style: AppTypography.body(13, color: p.mut)),
          ),
          AppButton.text(label: l.commonRetry, onPressed: vm.load, expand: false, size: AppButtonSize.small),
        ],
      ),
      _ => const Shimmer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [SkeletonBox(width: 140, height: 22), SizedBox(height: 12), SkeletonBox(height: 64, radius: 16)],
        ),
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(l.hspRatingsTitle, style: AppTypography.display(20, color: p.ink)),
          ),
          const SizedBox(height: 8),
          body,
        ],
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List({required this.page});

  final RatingPage page;

  @override
  Widget build(BuildContext context) {
    final vm = context.read<RatingsSectionViewModel>();
    final p = context.palette;
    final l = context.l10n;
    if (page.total == 0 || page.items.isEmpty) {
      return Text(
        l.hspRatingsEmpty,
        style: AppTypography.body(14, weight: FontWeight.w600, color: p.mut),
      );
    }
    final average = page.average.toStringAsFixed(1).replaceAll('.', const {'tr', 'de', 'ru'}.contains(l.localeName) ? ',' : '.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: l.hspRatingsSummarySemantics(average, page.total),
          excludeSemantics: true,
          child: Row(
            children: [
              Text(average, style: AppTypography.display(28, color: p.ink)),
              const SizedBox(width: 8),
              _Stars(score: page.average.round()),
              const SizedBox(width: 8),
              Flexible(
                child: Text(l.hspRatingsCount(page.total), style: AppTypography.body(13, color: p.mut)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final r in page.items) ...[_RatingCard(rating: r), const SizedBox(height: 10)],
        if (vm.hasMore)
          AppButton.outline(
            label: l.hspRatingsMore,
            busy: context.select<RatingsSectionViewModel, bool>((v) => v.loadingMore),
            onPressed: () async {
              final e = await vm.loadMore();
              if (e != null && context.mounted) showProfileSnack(context, errorMessageOf(context, e));
            },
          ),
      ],
    );
  }
}

class _RatingCard extends StatelessWidget {
  const _RatingCard({required this.rating});

  final PublicRating rating;

  @override
  Widget build(BuildContext context) {
    final vm = context.read<RatingsSectionViewModel>();
    final busy = context.select<RatingsSectionViewModel, bool>((v) => v.isBusy(rating.id));
    final p = context.palette;
    final l = context.l10n;
    final at = rating.createdAt;
    final comment = rating.comment;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: UnbrokenText(
                  rating.author ?? l.hspRatingAnonymous,
                  style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink),
                ),
              ),
              // Yorumun puanı ekran okuyucuda da söylenir (WCAG 1.1.1).
              _Stars(score: rating.score, size: 16, semanticLabel: l.a11yProfileStarsOf5(rating.score)),
            ],
          ),
          if (at != null) ...[const SizedBox(height: 2), Text(Fmt.fullDate(at, l.localeName), style: AppTypography.body(12, color: p.mut))],
          if (comment != null) ...[
            const SizedBox(height: 8),
            Text(
              comment,
              style: AppTypography.body(14, weight: FontWeight.w600, height: 1.5, color: p.ink),
            ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _HelpfulButton(
                label: l.hspRatingHelpful(rating.helpfulCount),
                on: rating.liked,
                onPressed: busy ? null : () => _run(context, () => vm.toggleLike(rating.id)),
              ),
              if (rating.reported)
                Text(
                  l.hspRatingReported,
                  style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
                )
              else
                AppButton.text(
                  label: l.hspRatingReport,
                  size: AppButtonSize.small,
                  expand: false,
                  onPressed: busy ? null : () => _report(context),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _report(BuildContext context) async {
    final vm = context.read<RatingsSectionViewModel>();
    final l = context.l10n;
    if (!_signedIn(context)) return;
    final ok = await showConfirmSheet(
      context,
      title: l.hspRatingReportTitle,
      message: l.hspRatingReportMessage,
      confirmLabel: l.hspRatingReport,
    );
    if (!ok || !context.mounted) return;
    final e = await vm.report(rating.id);
    if (!context.mounted) return;
    showProfileSnack(context, e == null ? l.hspRatingReportSent : errorMessageOf(context, e));
  }

  Future<void> _run(BuildContext context, Future<AppException?> Function() action) async {
    if (!_signedIn(context)) return;
    final e = await action();
    if (e != null && context.mounted) showProfileSnack(context, errorMessageOf(context, e));
  }

  /// Faydalı ve bildir oturum ister; misafirde uyarı çıkar.
  bool _signedIn(BuildContext context) {
    final session = sl.isRegistered<SessionController>() ? sl<SessionController>() : null;
    if (session?.isAuthenticated ?? false) return true;
    showProfileSnack(context, context.l10n.hspRatingLoginRequired);
    return false;
  }
}

/// "Faydalı (N)" aç / kapa düğmesi: işaretliyken önünde onay ikonu; açık / kapalı bilgisi ve görünen metin düğmenin
/// kendi düğümünde (WCAG 4.1.2 / 2.5.3).
class _HelpfulButton extends StatelessWidget {
  const _HelpfulButton({required this.label, required this.on, required this.onPressed});

  final String label;
  final bool on;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onPressed != null;
    final fg = enabled ? p.teal : p.mut;
    return Pressable(
      onTap: onPressed,
      haptic: PressHaptic.light,
      borderRadius: BorderRadius.circular(AppRadii.pill),
      toggled: on,
      semanticLabel: label,
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: enabled ? null : p.sf2, borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (on) Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: AppIcon(AppIcons.check, size: 20, color: fg, strokeWidth: 2.4)),
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTypography.buttonM.copyWith(color: fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.score, this.size = 20, this.semanticLabel});

  final int score;
  final double size;

  /// Verilmezse yıldızlar okunmaz (üstteki özet satırı puanı zaten söylüyor).
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final stars = Row(
      mainAxisSize: MainAxisSize.min,
      children: [for (var i = 1; i <= 5; i++) RatingStar(filled: i <= score, size: size)],
    );
    if (semanticLabel == null) return ExcludeSemantics(child: stars);
    return Semantics(container: true, label: semanticLabel, child: ExcludeSemantics(child: stars));
  }
}
