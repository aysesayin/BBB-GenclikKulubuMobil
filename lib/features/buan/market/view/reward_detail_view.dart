import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/session/child_access_controller.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/html_text.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../content/widgets/safe_html_text.dart';
import '../../widgets/buan_icons.dart';
import '../../widgets/buan_skeleton.dart';
import '../../widgets/buan_ui.dart';
import '../view_model/gift_goal_store.dart';
import '../view_model/reward_detail_view_model.dart';
import '../widgets/gift_address_sheet.dart';
import '../widgets/gift_look.dart';
import '../widgets/gift_wallet_selector.dart';
import '../widgets/redeem_sheet.dart';
import '../widgets/redeem_success.dart';
import '../widgets/reward_art.dart';

/// E3 · Ödül detayı + takas onayı (tam ekran).
class RewardDetailView extends StatelessWidget {
  const RewardDetailView({super.key, required this.rewardId});

  final String rewardId;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    // Çocuk oturumunda "Kimin puanıyla?" uçu istenmez.
    create: (_) => RewardDetailViewModel(
      sl<BuanRepository>(),
      rewardId,
      childAccess: () => ChildAccessScope.read(context),
      goals: sl<GiftGoalStore>(),
    )..load(),
    child: const RewardDetailBody(),
  );
}

/// Testlerde sağlayıcıyla doğrudan kurulabilmesi için açık.
class RewardDetailBody extends StatelessWidget {
  const RewardDetailBody({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<RewardDetailViewModel>();
    final p = context.palette;
    final result = vm.result;
    final reward = vm.reward;
    // Başarı katmanı açıkken alttaki sayfa (Takas et dahil) ekran okuyucuya ve klavyeye kapalı (WCAG 1.3.2, 2.4.3).
    final shown = result != null && reward != null;
    Widget below(Widget child) => ExcludeSemantics(excluding: shown, child: ExcludeFocus(excluding: shown, child: child));
    return Scaffold(
      backgroundColor: p.sf,
      body: Stack(
        children: [
          Positioned.fill(
            child: below(
              ViewStateBuilder<BuanReward>(
                state: vm.state,
                onRetry: vm.load,
                skeleton: (_) => const BuanSkeleton(heroHeight: 270, rows: 3, rowHeight: 90),
                builder: (context, data, {required offline}) => _Content(reward: data, offline: offline),
              ),
            ),
          ),
          if (vm.state.dataOrNull == null)
            PositionedDirectional(top: MediaQuery.paddingOf(context).top + 8, start: 12, child: below(const _BackButton())),
          if (shown)
            Positioned.fill(
              child: RedeemSuccess(
                reward: reward,
                result: result,
                balanceFrom: vm.balanceBefore,
                balanceTo: vm.balanceAfterRedeem,
                // Çocuğun cüzdanıyla alımda `kalanBakiye` çocuğundur.
                remainingText: switch (vm.paidBy) {
                  final c? => (amount) => context.l10n.gwlRemainingChild(c.name, amount),
                  null => null,
                },
                // Canlıda hediye talebi Hediyelerim'de izlenir (kod, kargo).
                onCodes: () => context.go(ApiConfig.isLive ? Routes.myGifts : Routes.myOpportunities),
                codesLabel: ApiConfig.isLive ? context.l10n.buanMyGifts : null,
                onBack: () => context.pop(),
              ),
            ),
        ],
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppIconButton(
      icon: AppIcons.back,
      semanticLabel: context.l10n.commonBack,
      background: p.paper.withValues(alpha: .92),
      color: p.onTile,
      onPressed: () => Navigator.of(context).maybePop(),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.reward, required this.offline});

  final BuanReward reward;
  final bool offline;

  Future<void> _buy(BuildContext context) async {
    final vm = context.read<RewardDetailViewModel>();
    await AuthGate.guard(context, () async {
      if (vm.needsAddress) {
        final a = await GiftAddressSheet.show(context, initial: vm.address);
        if (a == null || !context.mounted) return;
        vm.setAddress(a);
      }
      await RedeemSheet.show(context, vm);
    });
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<RewardDetailViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final String label;
    if (vm.soldOut) {
      label = l.buanMarketSoldOut;
    } else if (vm.limitReached) {
      label = l.buanGiftLimitReached;
    } else if (!vm.canAfford && vm.spendable != null) {
      label = l.buanRewardMissing(Fmt.number(vm.missing));
    } else {
      label = l.buanRewardCta;
    }
    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: vm.refresh,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                Stack(
                  children: [
                    RewardArt(reward: reward),
                    PositionedDirectional(top: MediaQuery.paddingOf(context).top + 8, start: 12, child: const _BackButton()),
                  ],
                ),
                Transform.translate(
                  offset: const Offset(0, -28),
                  child: Container(
                    decoration: BoxDecoration(
                      color: p.sf,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
                    child: _Details(reward: reward, offline: offline),
                  ),
                ),
              ],
            ),
          ),
        ),
        StickyBottomBar(
          // Bakiye yetmiyorsa (A tasarımı) "Hedefim yap": hediye pazarın üstündeki hedef kartına gelir.
          child: vm.canMakeGoal
              ? const _GoalActions()
              : AppButton.buan(label: label, onPressed: vm.canStart ? () => _buy(context) : null),
        ),
      ],
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.reward, required this.offline});

  final BuanReward reward;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<RewardDetailViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final left = reward.remaining;
    final chips = <(String, Color, Color)>[
      if (reward.categoryLabel.isNotEmpty) (reward.categoryLabel, p.sf2, p.ink),
      if (left != null) (reward.firstN != null ? l.buanRewardSeatsLeft(left) : l.buanRewardStockLeft(left), p.pinkS, p.pinkT),
      if (reward.perPersonLimit != null) (l.buanRewardPerPerson(reward.perPersonPeriod.name, reward.perPersonLimit!), p.sf2, p.ink),
      if (reward.limitNote case final n? when n.isNotEmpty) (n, p.sf2, p.ink),
    ];
    final afterColor = vm.balanceAfter >= 0 ? p.grnT : p.pinkT;
    final child = vm.selectedChild;
    final spendable = vm.spendable;
    // Kendi puanı yetmiyorsa "sonra" satırı (eksi bakiye) yerine hedefe ilerleme: çubuk, kalan puan, tahmini gün.
    final progress = child == null && !vm.canAfford && !vm.soldOut && !vm.limitReached;
    final days = vm.daysToGoal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (offline)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: OfflineBanner(margin: EdgeInsets.zero),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (text, bg, fg) in chips)
              Container(
                // Büyük yazıda çip içeriğe göre uzar (WCAG 1.4.4).
                constraints: const BoxConstraints(minHeight: 28),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    text,
                    style: AppTypography.body(12, weight: FontWeight.w900, color: fg),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Semantics(
          header: true,
          child: Text(reward.title, style: AppTypography.display(28, height: 1.08, color: p.ink)),
        ),
        // Açıklama panelde biçimli yazılır (HTML gelir): etiketler görünmez, paragraf ve maddeler metin olarak çizilir.
        if (HtmlText.hasContent(reward.description)) ...[
          const SizedBox(height: 16),
          SafeHtmlText(reward.description, fontSize: 15, color: p.mut),
        ],
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(AppRadii.lg)),
          child: Column(
            children: [
              _Line(
                label: l.buanRewardPrice,
                value: l.buanAmount(Fmt.number(reward.price)),
                labelStyle: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
                valueStyle: AppTypography.number(22, color: p.purT),
              ),
              // Seçili cüzdanın bakiyesi (çocuğunki okunamadıysa satırlar yok: yalnız API verisi).
              if (spendable != null) ...[
                const SizedBox(height: 10),
                Divider(height: 1, thickness: 1, color: p.line),
                const SizedBox(height: 10),
                _Line(
                  label: child?.name ?? l.buanRewardBalance,
                  value: Fmt.number(spendable),
                  labelStyle: AppTypography.body(14, weight: FontWeight.w800, color: p.mut),
                  valueStyle: AppTypography.number(14, weight: FontWeight.w800, color: p.mut),
                ),
                const SizedBox(height: 10),
                if (progress) ...[
                  Semantics(
                    value: l.a11yBuanTaskProgress(vm.percent),
                    child: GiftProgressBar(value: vm.percent / 100, track: p.line, fill: p.buanFill, height: 10),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      [l.buanGoalLeft(Fmt.number(vm.missing)), if (days != null) l.buanGoalDays(days)].join(' · '),
                      style: AppTypography.body(13, weight: FontWeight.w800, color: p.purT),
                    ),
                  ),
                ] else
                _Line(
                  label: l.buanRewardAfter,
                  value: Fmt.signed(vm.balanceAfter).replaceFirst('+', ''),
                  labelStyle: AppTypography.body(14, weight: FontWeight.w900, color: p.ink),
                  valueStyle: AppTypography.number(14, color: afterColor),
                ),
              ],
            ],
          ),
        ),
        if (reward.rules.isNotEmpty) ...[
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(l.buanRewardRules, style: AppTypography.display(20, color: p.ink)),
          ),
          const SizedBox(height: 8),
          for (final r in reward.rules) BuanBullet(text: r),
        ],
        // Site sırası: ayrıntılardan sonra, "Al"dan önce. Seçilebilir çocuk cüzdanı yoksa hiç çizilmez.
        if (vm.childWallets.isNotEmpty) ...[
          const SizedBox(height: 20),
          GiftWalletSelector(
            ownSpendable: vm.hasBalance ? vm.balance : null,
            children: vm.childWallets,
            selectedChildId: child?.childId,
            onSelect: vm.selectWallet,
            notEnough: child != null && child.spendable != null && !vm.canAfford,
            enabled: !vm.redeeming,
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}

/// Bakiye yetmiyorken alt çubuk: "Hedefim yap" (seçiliyse "Hedefin bu") ve alma notu.
class _GoalActions extends StatelessWidget {
  const _GoalActions();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<RewardDetailViewModel>();
    final l = context.l10n;
    final title = vm.reward?.title ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          label: vm.isGoal ? l.buanGoalIsSet : l.buanGoalSet,
          icon: vm.isGoal ? AppIcons.check : BuanIcons.flag,
          onPressed: vm.isGoal
              ? null
              : () async {
                  await vm.makeGoal();
                  if (context.mounted) context.announce(l.buanGoalSetDone(title));
                },
        ),
        const SizedBox(height: 8),
        Text(
          l.buanGoalUnlockNote,
          textAlign: TextAlign.center,
          style: AppTypography.body(13, weight: FontWeight.w800, color: context.palette.mut),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value, required this.labelStyle, required this.valueStyle});

  final String label, value;
  final TextStyle labelStyle, valueStyle;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    // Tutar kendi genişliğinde, en çok satırın %60'ı (dar ekran + büyük yazıda tek satırda küçülür);
    // etiket kalan alanda sözcük bölmeden dizilir.
    child: LayoutBuilder(
      builder: (context, c) => Row(
        children: [
          Expanded(child: UnbrokenText(label, style: labelStyle)),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: c.maxWidth * .6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Text(value, maxLines: 1, softWrap: false, style: valueStyle),
            ),
          ),
        ],
      ),
    ),
  );
}
