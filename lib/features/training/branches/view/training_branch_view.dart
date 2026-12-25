import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/content/slider_paths.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/image_sizing.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/session.dart';
import '../../../../data/models/training/training_branch.dart';
import '../../../../data/repositories/training_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../content/widgets/page_top_slider.dart';
import '../../../content/widgets/safe_html_text.dart';
import '../../../services/widgets/group_format.dart';
import '../../../services/widgets/services_icons.dart';
import '../../../services/widgets/svc_format.dart';
import '../view_model/training_branch_view_model.dart';

/// Branş sayfası (tam ekran; web `/branslar/{slug}`): kapak (yalnız panelden girildiyse), aylık aidat, tanıtım, kaydın
/// eğitmenle yapıldığı bilgisi ve antrenman grupları. Online başvuru yok.
class TrainingBranchView extends StatelessWidget {
  const TrainingBranchView({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (_) => TrainingBranchViewModel(sl<TrainingRepository>(), slug)..load(),
        child: const _Body(),
      );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TrainingBranchViewModel>();
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: vm.state.dataOrNull?.branch.name ?? context.l10n.trnBranchesTitle),
          Expanded(
            child: ViewStateBuilder<TrainingBranchDetail>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const _Skeleton(),
              builder: (context, data, {required offline}) => RefreshIndicator(
                onRefresh: vm.refresh,
                child: _Content(data: data, offline: offline),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.data, required this.offline});

  final TrainingBranchDetail data;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final b = data.branch;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(context).bottom + 32),
      children: [
        PageTopSlider(SliderPaths.branch(b.slug), margin: const EdgeInsets.only(bottom: 16)),
        if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
        if (b.coverUrl case final url?) ...[_Cover(url: url), const SizedBox(height: 16)],
        _Summary(branch: b),
        if (data.about case final about?) ...[
          const SizedBox(height: 14),
          KeyedSubtree(
            key: const Key('trainingBranchAbout'),
            child: SafeHtmlText(about, fontSize: 15, weight: FontWeight.w700, color: p.ink),
          ),
        ],
        const SizedBox(height: 18),
        const _RegisterNote(),
        const SizedBox(height: 24),
        SectionHeader(title: l.trnGroups, padding: EdgeInsets.zero),
        const SizedBox(height: 10),
        if (data.groups.isEmpty)
          Text(l.trnGroupsEmpty, style: AppTypography.body(14, weight: FontWeight.w700, color: p.mut, height: 1.45))
        else
          for (var i = 0; i < data.groups.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _GroupCard(group: data.groups[i]),
          ],
      ],
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.url});

  final String url;

  static const _height = 190.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          child: SizedBox(
            height: _height,
            child: LayoutBuilder(
              builder: (context, c) => CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                width: c.maxWidth,
                memCacheWidth: imageCacheWidth(context, width: c.maxWidth, height: _height),
                fadeInDuration: const Duration(milliseconds: 150),
                placeholder: (_, _) => ColoredBox(color: context.palette.sf2),
                errorWidget: (_, _, _) => const BrandPlaceholder(),
              ),
            ),
          ),
        ),
      );
}

/// İkon, kısa açıklama ve aylık aidat.
class _Summary extends StatelessWidget {
  const _Summary({required this.branch});

  final TrainingBranch branch;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final info = branch.info;
    if (branch.monthlyFee <= 0 && info == null) return const SizedBox.shrink();
    return AppCard(
      child: Row(
        children: [
          ExcludeSemantics(child: IconTile(icon: SvcIcons.of(branch.icon), color: p.tile1, size: 52, radius: 17)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (branch.monthlyFee > 0)
                  Text(
                    '${l.trnMonthlyFee}: ${SvcFmt.price(context, branch.monthlyFee)}',
                    style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink),
                  ),
                if (info != null) ...[
                  if (branch.monthlyFee > 0) const SizedBox(height: 2),
                  Text(info, style: AppTypography.body(13.5, weight: FontWeight.w700, color: p.mut, height: 1.4)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Kayıt eğitmen tarafından yapılır" bilgi kutusu.
class _RegisterNote extends StatelessWidget {
  const _RegisterNote();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.tealS, borderRadius: BorderRadius.circular(AppRadii.md)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: AppIcon(AppIcons.info, size: 20, color: p.teal, strokeWidth: 2.4)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.trnRegisterTitle, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
                const SizedBox(height: 3),
                Text(l.trnRegisterBody, style: AppTypography.body(13.5, weight: FontWeight.w700, color: p.ink, height: 1.45)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Grup kartı: ad ve kontenjan, kalan yer / Dolu ve sezon (site branş sayfası), tesis (sayfası varsa açılır), gün ve
/// saat, katılım şartı (yaş / doğum yılı, cinsiyet, açıklama).
class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group});

  final TrainingGroup group;

  /// "10–14 yaş", "2012 ve sonrası doğumlu", "Yalnız kadınlar"; hiçbiri yoksa "Katılım şartı yok".
  static String rule(AppLocalizations l, TrainingGroup g) {
    final parts = [
      switch (g.ageKind) {
        TrainingAgeKind.age => GroupFormat.ages(l, g.min, g.max),
        TrainingAgeKind.birthYear => switch ((g.min, g.max)) {
            (final a?, final b?) => l.trnBornRange('$a', '$b'),
            (final a?, null) => l.trnBornFrom('$a'),
            (null, final b?) => l.trnBornTo('$b'),
            _ => '',
          },
        TrainingAgeKind.none => '',
      },
      switch (g.gender) {
        Gender.female => l.pdGroupWomenOnly,
        Gender.male => l.pdGroupMenOnly,
        _ => '',
      },
      g.ruleNote ?? '',
    ].where((s) => s.isNotEmpty);
    return parts.isEmpty ? l.trnNoRule : parts.join(' · ');
  }

  /// "3 yer kaldı" ya da "Dolu"; kontenjansız grupta (kalan yer bilinmiyor) null.
  static String? places(AppLocalizations l, TrainingGroup g) {
    final left = g.remaining;
    if (left == null) return null;
    return g.full ? l.trnFull : l.trnPlacesLeft(left);
  }

  /// "2026–2027 sezonu · 1 Eylül 2026 – 30 Haziran 2027" (site `antrenman.detay.sezon`).
  static String season(AppLocalizations l, TrainingSeason s) =>
      l.trnSeason(s.name, Fmt.fullDate(s.start, l.localeName), Fmt.fullDate(s.end, l.localeName));

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final g = group;
    final time = [GroupFormat.daysLong(context, g.days), GroupFormat.time(g.start, g.end)].where((s) => s.isNotEmpty).join(' · ');
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 4,
            children: [
              Semantics(header: true, child: UnbrokenText(g.name, style: AppTypography.display(18, color: p.ink, height: 1.2))),
              if (g.capacity > 0)
                Text(l.trnCapacity(g.capacity), style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut)),
            ],
          ),
          if (places(l, g) case final text?) ...[
            const SizedBox(height: 2),
            Text(
              text,
              key: const Key('trainingGroupPlaces'),
              style: AppTypography.body(13, weight: FontWeight.w900, color: g.full ? p.errorText : p.teal),
            ),
          ],
          if (g.season case final s?) ...[
            const SizedBox(height: 2),
            Text(
              season(l, s),
              key: const Key('trainingGroupSeason'),
              style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut),
            ),
          ],
          const SizedBox(height: 6),
          if (g.facilityName.isNotEmpty) _facility(context),
          if (time.isNotEmpty) _Line(icon: AppIcons.clock, text: time),
          _Line(icon: AppIcons.user, text: rule(l, g)),
        ],
      ),
    );
  }

  Widget _facility(BuildContext context) {
    final g = group;
    if (g.facilitySlug.isEmpty) return _Line(icon: AppIcons.pin, text: g.facilityName);
    return Pressable(
      onTap: () => context.push(Routes.place(g.facilitySlug)),
      borderRadius: BorderRadius.circular(AppRadii.sm),
      semanticLabel: context.l10n.trnOpenPlace(g.facilityName),
      child: ExcludeSemantics(child: _Line(icon: AppIcons.pin, text: g.facilityName, link: true)),
    );
  }
}

/// Kart satırı: ikon + metin; [link] ise 44 px dokunma alanı ve ok.
class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text, this.link = false});

  final String icon, text;
  final bool link;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = link ? p.teal : p.ink;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: link ? 44 : 28),
      child: Padding(
        // İki satıra taşan metin alttaki satıra değmesin.
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            ExcludeSemantics(child: AppIcon(icon, size: 17, color: link ? p.teal : p.mut, strokeWidth: 2.2)),
            const SizedBox(width: 9),
            Expanded(child: Text(text, style: AppTypography.body(14, weight: link ? FontWeight.w900 : FontWeight.w700, color: color, height: 1.35))),
            if (link) AppIcon(AppIcons.chevronRight, size: 17, color: p.teal, strokeWidth: 2.6),
          ],
        ),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => Shimmer(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          children: const [
            SkeletonBox(height: 190, radius: AppRadii.lg),
            SizedBox(height: 16),
            SkeletonBox(height: 84, radius: AppRadii.lg),
            SizedBox(height: 16),
            SkeletonBox(height: 110, radius: AppRadii.md),
            SizedBox(height: 24),
            SkeletonBox(height: 150, radius: AppRadii.lg),
          ],
        ),
      );
}
