import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/consent.dart';
import '../../../../data/repositories/consent_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../content/widgets/safe_html_text.dart';
import '../../../services/apply/widgets/apply_parts.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/consents_view_model.dart';

/// Ayarlar › Onaylarım (site `/hesabim/onaylar`): Gençlik Kulübü onay metinleri. Bekleyen metin okunup işaretlenince
/// hepsi birlikte onaylanır; verilmiş onaylar tarihleriyle listelenir. [popWhenDone]: başvurudan açıldıysa bekleyen
/// kalmayınca ekran `true` ile kapanır. [programId]: başvurudan açıldıysa o programın kurumunun metin seti (karar 0015).
/// [institutionId]: antrenman kaydı onayından açıldıysa (site `?kurum=`) aidatın gelir sahibi kurumunun seti.
class ConsentsView extends StatelessWidget {
  const ConsentsView({super.key, this.popWhenDone = false, this.programId, this.institutionId});

  final bool popWhenDone;
  final String? programId, institutionId;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => ConsentsViewModel(sl<ConsentRepository>(), programId: programId, institutionId: institutionId)..load(),
    child: _Body(popWhenDone: popWhenDone),
  );
}

class _Body extends StatelessWidget {
  const _Body({required this.popWhenDone});

  final bool popWhenDone;

  Future<void> _approve(BuildContext context) async {
    final vm = context.read<ConsentsViewModel>();
    final l = context.l10n;
    final error = await vm.approve();
    if (!context.mounted) return;
    showProfileSnack(context, error == null ? l.hspConsentsApproved : errorMessageOf(context, error));
    if (error == null && popWhenDone && vm.pending.isEmpty && context.canPop()) context.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ConsentsViewModel>();
    final l = context.l10n;
    final pending = vm.pending;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.hspConsentsTitle),
          Expanded(
            child: ViewStateBuilder<List<ConsentStatus>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(blocks: [60, 260, 76]),
              builder: (context, _, {required offline}) => _Content(offline: offline),
            ),
          ),
          if (pending.isNotEmpty)
            StickyBottomBar(
              child: AppButton(label: l.hspConsentsApprove, busy: vm.sending, onPressed: vm.canApprove ? () => _approve(context) : null),
            ),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.offline});

  final bool offline;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ConsentsViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final pending = vm.pending, given = vm.given;
    return RefreshIndicator(
      onRefresh: vm.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          if (offline)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: OfflineBanner(margin: EdgeInsets.zero),
            ),
          Text(
            l.hspConsentsIntro,
            style: AppTypography.body(14, weight: FontWeight.w600, height: 1.5, color: p.mut),
          ),
          const SizedBox(height: 14),
          if (pending.isEmpty)
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  IconTile(icon: AppIcons.check, color: p.grnS, size: 40, radius: 14, iconSize: 18),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      l.hspConsentsAllCurrent,
                      style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink),
                    ),
                  ),
                ],
              ),
            )
          else
            for (final c in pending) ...[_PendingCard(consent: c), const SizedBox(height: 12)],
          if (given.isNotEmpty) ...[
            const SizedBox(height: 12),
            CapsLabel(l.hspConsentsGiven, padding: const EdgeInsets.only(bottom: 8)),
            DividedCard(
              margin: EdgeInsets.zero,
              children: [for (final c in given) _GivenRow(consent: c)],
            ),
          ],
        ],
      ),
    );
  }
}

String consentTitle(AppLocalizations l, ConsentStatus c) =>
    c.title ??
    switch (c.type) {
      ConsentType.kvkk => l.hspConsentTypeKvkk,
      ConsentType.disclosure => l.hspConsentTypeDisclosure,
      ConsentType.privacy => l.hspConsentTypePrivacy,
      ConsentType.registrationTerms => l.hspConsentTypeTerms,
      ConsentType.healthDeclaration => l.hspConsentTypeHealth,
      ConsentType.unknown => l.hspConsentTypeOther,
    };

class _PendingCard extends StatelessWidget {
  const _PendingCard({required this.consent});

  final ConsentStatus consent;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ConsentsViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final title = consentTitle(l, consent);
    final content = consent.content;
    final id = consent.textId!;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink),
            ),
          ),
          if (consent.given) ...[
            const SizedBox(height: 4),
            Text(
              l.hspConsentsNewVersion,
              style: AppTypography.body(12, weight: FontWeight.w800, color: p.pinkT),
            ),
          ],
          if (content != null) ...[
            const SizedBox(height: 10),
            Container(
              constraints: const BoxConstraints(maxHeight: 220),
              decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(12)),
              child: Scrollbar(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  // Onay metni temizlenmiş HTML (backend 0.44.0): düz Text etiketleri gösterirdi.
                  child: SafeHtmlText(content, fontSize: 13, weight: FontWeight.w400, color: p.ink),
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          ApplyCheckRow(label: l.hspConsentsRead(title), value: vm.isChecked(id), onChanged: vm.sending ? (_) {} : (v) => vm.toggle(id, v)),
        ],
      ),
    );
  }
}

class _GivenRow extends StatelessWidget {
  const _GivenRow({required this.consent});

  final ConsentStatus consent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final at = consent.approvedAt;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: TitleSubtitle(
              title: consentTitle(l, consent),
              subtitle: at == null ? null : l.hspConsentsGivenAt(ProfileFmt.dayMonthYear(at, l.localeName)),
              titleSize: 14,
            ),
          ),
          const SizedBox(width: 12),
          StatusPill(label: l.hspConsentsCurrent, icon: AppIcons.check, background: p.grnS, foreground: p.grnT, fontSize: 11),
        ],
      ),
    );
  }
}
