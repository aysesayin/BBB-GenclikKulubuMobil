import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/base/base_view.dart';
import '../../../core/base/view_state.dart';
import '../../../core/di/locator.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/projects/project.dart';
import '../../../data/repositories/project_repository.dart';
import '../../../l10n/l10n.dart';
import '../../services/pool/widgets/pool_service_row.dart';
import '../../services/widgets/svc_format.dart';
import '../view_model/project_view_model.dart';
import '../widgets/project_look.dart';
import '../widgets/project_program_card.dart';

/// Proje sayfası (Keşfet sekmesi içinde; sitedeki `/projeler/{slug}`): kapak (varsa), tarih, özet çipleri, tanıtım,
/// proje kapsamındaki tesisler (süzgeç) ve programlar. Karta basınca program havuz programı gibi açılır.
class ProjectView extends StatelessWidget {
  const ProjectView({super.key, required this.slug, this.facilityId});

  final String slug;

  /// Açılışta seçili tesis (ana sayfadaki kulvar); null → hepsi.
  final String? facilityId;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => ProjectViewModel(sl<ProjectRepository>(), slug, facilityId: facilityId)..load(),
    child: const _Body(),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<ProjectViewModel>();
    final state = vm.state;
    final notFound = state is ViewError<ProjectPage> && state.cached == null && state.error is NotFoundException;
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: state.dataOrNull?.project.name ?? l.projeLabel),
          Expanded(
            child: notFound
                ? EmptyState(title: l.projeNotFoundTitle, message: l.projeNotFoundBody)
                : ViewStateBuilder<ProjectPage>(
                    state: state,
                    onRetry: vm.load,
                    skeleton: (_) => const _Skeleton(),
                    builder: (context, page, {required offline}) => RefreshIndicator(
                      onRefresh: vm.load,
                      child: _Content(page: page, offline: offline),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.page, required this.offline});

  final ProjectPage page;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<ProjectViewModel>();
    final project = page.project;
    final all = page.programs;
    final shown = vm.programsOf(page);
    final age = ProjectViewModel.commonAge(all);
    final facilities = project.facilities.where((f) => f.programCount > 0 || all.any((x) => x.facilityId == f.id)).toList();
    final paragraphs = project.intro.split(RegExp(r'\n\s*\n')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    final programCount = all.isNotEmpty ? all.length : project.programCount;
    return ListView(
      padding: EdgeInsets.only(bottom: AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom + 16),
      children: [
        if (offline) const OfflineBanner(),
        if (project.coverUrl case final cover?) _Cover(url: cover),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Row(
            children: [
              ProjectIconTile(icon: project.icon, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.projeLabel, style: AppTypography.body(12, weight: FontWeight.w900, color: p.pinkT)),
                    if (_dates(context, project) case final dates?) ...[
                      const SizedBox(height: 2),
                      Text(dates, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _Chip(label: l.projeCounts(facilities.length, programCount)),
              if (ProjectViewModel.allFree(all)) _Chip(label: SvcFmt.price(context, 0), color: p.successSoft, textColor: p.successText),
              if (age != null) _Chip(label: PoolFmt.age(l, age.min, age.max), color: p.sf2),
            ],
          ),
        ),
        if (project.summary.isNotEmpty || paragraphs.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final text in [if (project.summary.isNotEmpty) project.summary, ...paragraphs]) ...[
                  Text(text, style: AppTypography.body(15, weight: FontWeight.w700, color: p.ink, height: 1.5)),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        if (ProjectViewModel.allInvited(all))
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: DecoratedBox(
              decoration: BoxDecoration(color: p.yelS, borderRadius: BorderRadius.circular(AppRadii.md)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Text(l.projeInvitedNote, style: AppTypography.body(14, weight: FontWeight.w700, color: p.ink, height: 1.4)),
              ),
            ),
          ),
        if (facilities.length > 1) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
            child: Semantics(
              header: true,
              child: Text(l.projeFacilitiesTitle, style: AppTypography.display(19, color: p.ink)),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Row(
              children: [
                FilterPill(label: l.projeAll, selected: vm.facilityId == null, onTap: () => vm.selectFacility(null)),
                for (final f in facilities) ...[
                  const SizedBox(width: 8),
                  _RevealIf(
                    // Ana sayfadaki kulvardan açılınca seçili tesis sağda kalabilir: görünür olsun.
                    reveal: vm.facilityId == f.id,
                    child: FilterPill(
                      label: '${f.name} · ${f.programCount > 0 ? f.programCount : all.where((x) => x.facilityId == f.id).length}',
                      selected: vm.facilityId == f.id,
                      onTap: () => vm.selectFacility(f.id),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
          child: Semantics(
            header: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: Text(l.projeProgramsTitle, style: AppTypography.display(19, color: p.ink))),
                if (shown.isNotEmpty) Text(l.projeProgramCount(shown.length), style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(l.projeNoPrograms, style: AppTypography.body(14, weight: FontWeight.w700, color: p.mut, height: 1.45)),
          )
        else
          for (final program in shown)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: ProjectProgramCard(program: program, showFacility: identical(shown, all)),
            ),
      ],
    );
  }

  /// "1 Aralık 2026 tarihinden itibaren", "… tarihine kadar" ya da "1 Aralık 2026 – 31 Mayıs 2027"; tarih yoksa null.
  static String? _dates(BuildContext context, ProjectDetail project) {
    final l = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    String date(DateTime d) => Fmt.fullDate(d, locale);
    return switch ((project.startDate, project.endDate)) {
      (final s?, final e?) => l.projeRange(date(s), date(e)),
      (final s?, null) => l.projeSince(date(s)),
      (null, final e?) => l.projeUntil(date(e)),
      _ => null,
    };
  }
}

/// [reveal] açıldığında (ilk çizimde ya da sonradan) çocuğu yatay şeritte görünür yapar; zaten görünüyorsa kaydırmaz.
class _RevealIf extends StatefulWidget {
  const _RevealIf({required this.reveal, required this.child});

  final bool reveal;
  final Widget child;

  @override
  State<_RevealIf> createState() => _RevealIfState();
}

class _RevealIfState extends State<_RevealIf> {
  @override
  void initState() {
    super.initState();
    if (widget.reveal) _schedule();
  }

  @override
  void didUpdateWidget(_RevealIf old) {
    super.didUpdateWidget(old);
    if (widget.reveal && !old.reveal) _schedule();
  }

  void _schedule() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    Scrollable.ensureVisible(
      context,
      duration: context.reduceMotion ? Duration.zero : AppDurations.sheet,
      curve: Curves.easeOutCubic,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
  });

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Cover extends StatelessWidget {
  const _Cover({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fallback = ColoredBox(color: p.pinkS);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            memCacheWidth: imageCacheWidth(context, width: MediaQuery.sizeOf(context).width),
            placeholder: (_, _) => fallback,
            errorWidget: (_, _, _) => fallback,
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, this.color, this.textColor});

  final String label;
  final Color? color, textColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color ?? p.sf,
        borderRadius: BorderRadius.circular(14),
        border: color == null ? Border.all(color: p.line, width: 1.5) : null,
      ),
      child: Text(label, style: AppTypography.body(12, weight: FontWeight.w900, color: textColor ?? p.ink, height: 1.5)),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => const Shimmer(
    child: Padding(
      padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: 56, height: 56, radius: 18),
          SizedBox(height: 16),
          SkeletonBox(width: 200, height: 26, radius: 13),
          SizedBox(height: 28),
          SkeletonBox(height: 40, radius: 20),
          SizedBox(height: 24),
          SkeletonBox(height: 96, radius: 20),
          SizedBox(height: 10),
          SkeletonBox(height: 96, radius: 20),
          SizedBox(height: 10),
          SkeletonBox(height: 96, radius: 20),
        ],
      ),
    ),
  );
}
