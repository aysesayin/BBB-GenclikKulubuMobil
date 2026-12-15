import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/auth/interest_option.dart';
import '../../../../data/repositories/interests_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../onboarding/interest_catalog.dart';
import '../../../onboarding/widgets/onb_icons.dart';
import '../../widgets/bottom_cta_bar.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/my_interests_view_model.dart';

/// Profil › İlgi alanlarım (`/profil/ilgi-alanlarim`): kayıtta seçilen alanlar hap olarak; dokununca seçilir / bırakılır,
/// "Kaydet" hesaba yazar. Seçenekler kayıt akışındaki baloncuklarla aynı katalog (ikon, karo rengi, ad).
class MyInterestsView extends StatelessWidget {
  const MyInterestsView({super.key});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider(create: (_) => MyInterestsViewModel(sl<InterestsRepository>())..load(), child: const _Body());
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MyInterestsViewModel>();
    final p = context.palette;
    final l = context.l10n;
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.profileMenuInterests),
          Expanded(
            child: ViewStateBuilder<MyInterestsData>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const _Skeleton(),
              builder: (context, data, {required offline}) {
                final options = InterestCatalog.localized(l, data.options);
                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  children: [
                    if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
                    Text(l.profileInterestsIntro, style: AppTypography.body(14, color: p.mut, height: 1.4)),
                    const SizedBox(height: 18),
                    Semantics(
                      container: true,
                      label: l.profileMenuInterests,
                      explicitChildNodes: true,
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final o in options) _InterestChip(option: o, selected: vm.isSelected(o.id), onTap: () => vm.toggle(o.id)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        l.profileInterestsCount(vm.count),
                        style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          if (vm.state.dataOrNull != null)
            BottomCtaBar(
              child: AppButton(
                label: l.commonSave,
                busy: vm.busy,
                onPressed: vm.dirty && !vm.busy ? () => _save(context) : null,
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _save(BuildContext context) async {
    final vm = context.read<MyInterestsViewModel>();
    final l = context.l10n;
    final error = await vm.save();
    if (!context.mounted) return;
    if (error != null) {
      showProfileSnack(context, errorMessageOf(context, error));
      return;
    }
    showProfileSnack(context, l.profileInterestsSaved);
    await Navigator.of(context).maybePop();
  }
}

/// Seçilebilir ilgi alanı hapı: seçiliyken karo renginde dolgu, kalın çerçeve ve tik; değilken yüzey zemin.
class _InterestChip extends StatelessWidget {
  const _InterestChip({required this.option, required this.selected, required this.onTap});

  final InterestOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final easy = context.easyMode;
    final fg = selected ? p.onTile : p.ink;
    final radius = BorderRadius.circular(easy ? 28 : 24);
    return Pressable(
      onTap: onTap,
      selected: selected,
      scale: PressScale.small,
      haptic: PressHaptic.selection,
      borderRadius: radius,
      semanticLabel: option.label,
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: BoxConstraints(minHeight: easy ? 56 : 48),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? p.tiles[(option.tile - 1).clamp(0, 5)] : p.sf,
            borderRadius: radius,
            border: Border.all(color: selected ? p.onTile : p.line, width: 2),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(OnbIcons.interest(option.icon), size: easy ? 22 : 20, color: fg, strokeWidth: 2.2),
              const SizedBox(width: 8),
              Text(option.label, style: AppTypography.body(easy ? 17 : 15, weight: FontWeight.w800, color: fg)),
              if (selected) ...[
                const SizedBox(width: 6),
                AppIcon(AppIcons.check, size: 16, color: fg, strokeWidth: 3),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => Shimmer(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SkeletonBox(width: 260, height: 16),
          const SizedBox(height: 22),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [for (final w in const [110.0, 96.0, 130.0, 120.0, 92.0, 104.0, 118.0, 100.0]) SkeletonBox(width: w, height: 48, radius: 24)],
          ),
        ],
      ),
    ),
  );
}
