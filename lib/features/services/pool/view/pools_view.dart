import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/content/slider_paths.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/content/site_content.dart';
import '../../../../data/models/services/facility.dart';
import '../../../../data/repositories/facility_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../content/widgets/page_top_slider.dart';
import '../../../faq/widgets/faq_section.dart';
import '../../../projects/widgets/project_bubble.dart';
import '../../widgets/services_icons.dart';
import '../view_model/pools_view_model.dart';
import '../widgets/pool_filter.dart';
import '../widgets/pool_picker.dart';
import '../widgets/pool_service_row.dart';

/// H1 · Havuzlar (Keşfet sekmesi içinde): fotoğraflı havuz kartları, dönem kutusu ve yanında sitedeki gibi "Filtrele"
/// (tür, yaş, cinsiyet, kontenjan, gün, saat, sıra), önce kaydı açık hizmetler;
/// antrenörün seçtiği programlar katlanır satırda, havuz kuralları en altta.
class PoolsView extends StatelessWidget {
  const PoolsView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (_) => PoolsViewModel(sl<FacilityRepository>())..load(),
        child: const _Body(),
      );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PoolsViewModel>();
    final p = context.palette;
    final l = context.l10n;
    return Scaffold(
      backgroundColor: p.bg,
      // Projedeki yüzme programları listede yok (`projeDisi`): alt menünün üstündeki balon proje sayfasına götürür.
      floatingActionButton: ProjectBubble(branch: 'yuzme', bottomInset: MediaQuery.paddingOf(context).bottom),
      floatingActionButtonLocation: ProjectBubble.location,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.svcPoolsTitle, titleSize: 28),
          Expanded(
            child: ViewStateBuilder<PoolCatalog>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const _PoolsSkeleton(),
              // Sistemde hiç havuz yoksa (canlı test ortamı) boş sayfa yerine açıklama.
              empty: (_) => EmptyState(title: l.svcPoolsNoneTitle, message: l.svcPoolsNoneMessage),
              builder: (context, catalog, {required offline}) => RefreshIndicator(
                onRefresh: vm.load,
                child: ListView(
                  padding: EdgeInsets.only(bottom: AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom),
                  children: [
                    const PageTopSlider(SliderPaths.pools),
                    if (offline) const OfflineBanner(),
                    PoolPicker(pools: catalog.items, selectedId: vm.selectedId, onSelect: vm.select),
                    ViewStateBuilder<List<ServiceItem>>(
                      state: vm.items,
                      onRetry: vm.loadItems,
                      skeleton: (_) => const _RowsSkeleton(),
                      empty: (_) => SizedBox(height: 360, child: EmptyState(title: l.svcPoolsEmptyTitle, message: l.svcPoolsEmptyMessage)),
                      builder: (context, _, {required offline}) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          PoolFilterBar(vm: vm),
                          _Services(vm: vm, key: ValueKey(vm.selectedId)),
                        ],
                      ),
                    ),
                    _RulesCard(rules: catalog.ageRules, swim: catalog.dailySwimConfirmation),
                    const FaqSection(category: FaqCategory.pool),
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

/// Seçili dönem ve yaştaki hizmetler: "Kayıt açık" başlığı, satırlar, sonraki dönemin açılış şeridi ve antrenörün
/// seçtiği programların katlanır listesi.
class _Services extends StatefulWidget {
  const _Services({super.key, required this.vm});

  final PoolsViewModel vm;

  @override
  State<_Services> createState() => _ServicesState();
}

class _ServicesState extends State<_Services> {
  /// null → kendiliğinden: kayıt alınan hizmet kalmadıysa (ör. Tür = Su Topu) antrenörün seçtikleri açık gelir.
  bool? _invitedOpen;

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final p = context.palette;
    final l = context.l10n;
    final offered = vm.offered, invited = vm.invited, next = vm.nextOpening;
    final invitedOpen = _invitedOpen ?? offered.isEmpty;
    final open = offered.where((i) => i.registrationOpen).toList();
    final ends = {for (final i in open) i.registration?.salesEnd}.map((d) => d == null ? null : DateUtils.dateOnly(d)).toSet();
    final locale = Localizations.localeOf(context).toString();
    final lastDay = ends.length == 1 && ends.first != null ? l.havuzLastDay(_shortDate(ends.first!, locale)) : null;
    final summary = open.isEmpty ? null : [l.havuzServiceCount('${open.length}'), ?lastDay].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (offered.isNotEmpty) ...[
            Semantics(
              header: true,
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 8,
                children: [
                  Text(open.isEmpty ? l.havuzServicesTitle : l.havuzOpenTitle, style: AppTypography.display(21, color: p.ink)),
                  if (summary != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(summary, style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            for (final item in offered) ...[PoolServiceRow(item: item), const SizedBox(height: 10)],
          ] else if (invited.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.havuzFilterEmpty, style: AppTypography.body(14, weight: FontWeight.w700, color: p.mut, height: 1.45)),
                  const SizedBox(height: 10),
                  AppButton.outline(label: l.havuzFilterClearAll, onPressed: vm.clearAll, expand: false),
                ],
              ),
            ),
          if (next != null && next.opensAt != null) ...[
            _NextTerm(term: next, onTap: () => vm.selectTerm(next.key)),
            const SizedBox(height: 10),
          ],
          if (invited.isNotEmpty) ...[
            _InvitedHeader(count: invited.length, open: invitedOpen, onTap: () => setState(() => _invitedOpen = !invitedOpen)),
            if (invitedOpen)
              for (final item in invited) ...[const SizedBox(height: 10), PoolServiceRow(item: item)],
          ],
        ],
      ),
    );
  }

  static String _shortDate(DateTime d, String locale) => Fmt.pattern('d MMM', locale).format(d).replaceAll('.', '');
}

/// "6. Dönem kaydı 23 Aralık tarihinde açılıyor" — dokununca o dönem seçilir.
class _NextTerm extends StatelessWidget {
  const _NextTerm({required this.term, required this.onTap});

  final PoolTerm term;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final date = Fmt.pattern('d MMMM', Localizations.localeOf(context).toString()).format(term.opensAt!);
    final text = context.l10n.havuzNextTermOpens(term.label, date);
    final br = BorderRadius.circular(AppRadii.md);
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.selection,
      borderRadius: br,
      semanticLabel: text,
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: p.yelS, borderRadius: br),
          child: Row(
            children: [
              AppIcon(SvcIcons.clock, size: 20, color: p.accentText, strokeWidth: 2.4),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: AppTypography.body(13, weight: FontWeight.w800, color: p.accentText, height: 1.4))),
              AppIcon(AppIcons.chevronRight, size: 16, color: p.accentText, strokeWidth: 2.6),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Antrenör seçer · 7 program" katlanır başlığı.
class _InvitedHeader extends StatelessWidget {
  const _InvitedHeader({required this.count, required this.open, required this.onTap});

  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    final br = BorderRadius.circular(AppRadii.tile);
    final title = l.havuzInvitedTitle('$count');
    // Açık / kapalı durumu Pressable'ın kendi düğümünde (dıştan Semantics işe yaramaz, WCAG 4.1.2).
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.selection,
      borderRadius: br,
      expanded: open,
      semanticLabel: '$title. ${l.havuzInvitedBody}',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: p.sf, borderRadius: br),
          child: Row(
            children: [
              IconTile(icon: SvcIcons.clipboard, color: p.sf2, size: easy ? 64 : 48, radius: easy ? 20 : 16, iconSize: easy ? 30 : 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTypography.body(easy ? 17 : 15, weight: FontWeight.w900, color: p.ink)),
                    const SizedBox(height: 1),
                    UnbrokenText(l.havuzInvitedBody, style: AppTypography.body(easy ? 14 : 12, weight: FontWeight.w700, color: p.mut, height: 1.35)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedRotation(
                turns: open ? .5 : 0,
                duration: AppDurations.chip,
                child: AppIcon(AppIcons.chevronDown, size: 18, color: p.ink, strokeWidth: 2.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Havuz kuralları (yaş + günlük yüzme onayı): bilgi kartı, dokunulmaz.
class _RulesCard extends StatelessWidget {
  const _RulesCard({required this.rules, required this.swim});

  final AgeRules rules;
  final bool swim;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    final text = [
      l.svcPoolRulesNote('${rules.minAge}', '${rules.guardianUntil}', '${rules.guardianUntil + 1}', '${rules.permissionUntil}'),
      if (swim) l.svcPoolSwimNote,
    ].join(' ');
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.tile)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon: SvcIcons.alert, color: p.tealS, size: easy ? 64 : 48, radius: easy ? 20 : 16, iconSize: easy ? 30 : 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: UnbrokenText(l.havuzRulesTitle, style: AppTypography.body(easy ? 17 : 15, weight: FontWeight.w900, color: p.ink)),
                ),
                const SizedBox(height: 2),
                UnbrokenText(text, style: AppTypography.body(easy ? 15 : 13, color: p.ink, height: 1.45)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PoolsSkeleton extends StatelessWidget {
  const _PoolsSkeleton();

  @override
  Widget build(BuildContext context) => Shimmer(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          children: [
            const Row(children: [
              Expanded(child: SkeletonBox(height: 180, radius: 22)),
              SizedBox(width: 12),
              Expanded(child: SkeletonBox(height: 180, radius: 22)),
            ]),
            const SizedBox(height: 14),
            const SkeletonBox(height: 56, radius: 16),
            const SizedBox(height: 22),
            const _RowsSkeleton(),
          ],
        ),
      );
}

class _RowsSkeleton extends StatelessWidget {
  const _RowsSkeleton();

  @override
  Widget build(BuildContext context) => Shimmer(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Column(
            children: [for (var i = 0; i < 4; i++) const Padding(padding: EdgeInsets.only(bottom: 10), child: SkeletonBox(height: 86, radius: 20))],
          ),
        ),
      );
}
