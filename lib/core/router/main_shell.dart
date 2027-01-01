import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/profile/child_access.dart';
import '../../features/services/pending_payment/pending_payment_host.dart';
import '../../features/tour/tour_target.dart';
import '../../features/tour/widgets/tour_host.dart';
import '../../l10n/l10n.dart';
import '../network/api_endpoints.dart';
import '../network/live_features.dart';
import '../session/child_access_controller.dart';
import '../theme/app_theme.dart';
import '../utils/haptics.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_icons.dart';

/// Alt navigasyonlu kabuk: Keşfet · Fırsatlar · (Kartım) · BUAN · Profil.
/// Ortadaki Kartım butonu yükseltilmiş mor daire.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  void _go(int i) {
    Haptics.selection();
    shell.goBranch(i, initialLocation: i == shell.currentIndex);
  }

  // Canlı modda mock veri gösterilmez: karşılığı olmayan sekme çizilmez (demo şeridi yok).
  // Ödeme bekleyen başvuru ya da yer teklifi varsa her sekmenin üstünde süreli işler şeridi (bkz. [PendingPaymentHost]).
  @override
  Widget build(BuildContext context) => TourHost(
    homeActive: shell.currentIndex == 0,
    child: Scaffold(
      extendBody: true,
      body: PendingPaymentHost(child: shell),
      bottomNavigationBar: AppTabBar(index: shell.currentIndex, onTap: _go),
    ),
  );
}

class AppTabBar extends StatelessWidget {
  const AppTabBar({super.key, required this.index, required this.onTap});

  /// Canlıda karşılığı olmayan, çizilmeyen sekmelerin dal sırası (Fırsatlar 1, BUAN 3; bkz.
  /// `Routes.liveUnavailableTabs`). Canlı uca bağlı sekme gizlenmez; mock modda hepsi görünür.
  static Set<int> get hiddenTabs => hiddenTabsFor(ChildAccess.adult);

  /// [hiddenTabs] + çocuk oturumunda izni kapalı sekme (Fırsatlar: FIRSAT, BUAN: BUAN).
  static Set<int> hiddenTabsFor(ChildAccess access) => {
    if (ApiConfig.isLive && !LiveFeatures.on(LiveDomain.opportunities)) 1,
    if (ApiConfig.isLive && !LiveFeatures.on(LiveDomain.buan)) 3,
    if (!access.allows(ChildPermission.opportunity)) 1,
    if (!access.allows(ChildPermission.buan)) 3,
  };

  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final bottom = math.max(MediaQuery.paddingOf(context).bottom, 12.0);
    final hidden = hiddenTabsFor(ChildAccessScope.of(context));
    final items = [
      (AppIcons.compass, l.tabExplore, l.tabExplore),
      (AppIcons.tag, l.tabOpportunities, l.tabOpportunities),
      (AppIcons.qr, l.tabCard, l.tabCardSemantics),
      (AppIcons.buanTab, l.tabBuan, l.tabBuan),
      (AppIcons.user, l.tabProfile, l.tabProfile),
    ];
    // Tanıtım turunun gösterdiği sekmeler (dal sırasıyla).
    const spots = {0: TourSpot.home, 1: TourSpot.opportunities, 3: TourSpot.buan, 4: TourSpot.profile};
    // Karşılığı olmayan sekme çizilmez; dal sırası (i) değişmez, Kartım ortada kalır.
    final visible = [
      for (var i = 0; i < items.length; i++)
        if (!hidden.contains(i)) i,
    ];
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: l.mainNavLabel,
      child: Container(
        // Büyük yazıda (telefon %200'e kadar, WCAG 1.4.4) etiket satırı için çubuk uzar.
        height: math.max(66.0, 47 + MediaQuery.textScalerOf(context).scale(12) * 1.4) + bottom,
        padding: EdgeInsets.fromLTRB(8, 8, 8, bottom),
        decoration: BoxDecoration(
          color: p.sf,
          border: Border(top: BorderSide(color: p.line)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final i in visible)
              Expanded(
                child: i == 2
                    ? _CenterItem(icon: items[i].$1, label: items[i].$2, semantics: items[i].$3, active: index == i, onTap: () => onTap(i))
                    : _tourTarget(
                        spots[i],
                        _Item(icon: items[i].$1, label: items[i].$2, semantics: items[i].$3, active: index == i, onTap: () => onTap(i)),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

Widget _tourTarget(TourSpot? spot, Widget child) => spot == null ? child : TourTarget(spot: spot, child: child);

class _Item extends StatelessWidget {
  const _Item({required this.icon, required this.label, required this.semantics, required this.active, required this.onTap});

  final String icon, label, semantics;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = active ? p.teal : p.mut;
    // Etiket ve seçili bilgisi tek düğümde; dokunma eylemi de bu düğümde (excludeSemantics alt düğümün eylemini atar).
    return Semantics(
      button: true,
      selected: active,
      label: semantics,
      onTap: onTap,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        // En az 52; büyük yazıda etiket satırı için çubukla birlikte uzar.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              AnimatedContainer(
                duration: AppDurations.fast,
                width: 52,
                height: 30,
                // Seçili sekme yalnız renkle değil, çubukta ≥ 3:1 çerçeveyle de belli (WCAG 1.4.1 / 1.4.11).
                decoration: BoxDecoration(
                  color: active ? p.tealS : Colors.transparent,
                  borderRadius: BorderRadius.circular(15),
                  border: active ? Border.all(color: p.teal, width: 1.5) : null,
                ),
                alignment: Alignment.center,
                child: AppIcon(icon, size: 22, color: c),
              ),
              const SizedBox(height: 3),
              // Dar sekmede kesilmez: sığmayan etiket genişliğe göre küçülür (büyük yazıda da tamamı okunur). 12 pt: 11 pt
              // incecik çizilip zeminle kontrastı 4,5:1 altına düşüyordu (a11y_guidelines_test, WCAG 1.4.3).
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, softWrap: false, style: AppTypography.body(12, weight: FontWeight.w800, color: c)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CenterItem extends StatelessWidget {
  const _CenterItem({required this.icon, required this.label, required this.semantics, required this.active, required this.onTap});

  final String icon, label, semantics;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: active,
      label: semantics,
      onTap: onTap,
      excludeSemantics: true,
      // InkResponse: klavyeyle odaklanır ve Enter / Boşluk ile açılır (WCAG 2.1.1).
      child: InkResponse(
        onTap: onTap,
        radius: 40,
        child: OverflowBox(
          maxHeight: 96,
          alignment: Alignment.bottomCenter,
          // Tur hedefi taşan dairenin kendisi (hücre değil).
          child: TourTarget(
            spot: TourSpot.card,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    color: p.buanFill,
                    shape: BoxShape.circle,
                    // Seçiliyken halka turkuaz (yalnız etiket rengi değil).
                    border: Border.all(color: active ? p.teal : p.sf, width: 4),
                    boxShadow: [BoxShadow(color: p.buanShadow.withValues(alpha: .4), blurRadius: 18, offset: const Offset(0, 8))],
                  ),
                  alignment: Alignment.center,
                  child: AppIcon(icon, size: 26, color: p.onBuan),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: AppTypography.body(12, weight: FontWeight.w800, color: active ? p.pur : p.mut),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
