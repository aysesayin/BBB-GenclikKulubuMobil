import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/session/child_access_controller.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../../../data/repositories/support_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/delete_account_section.dart';
import '../../widgets/legal_links.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/support_view_model.dart';
import '../widgets/support_form.dart';
import '../widgets/support_lists.dart';

/// I6 · Destek ve yasal metinler (tam ekran). [legal] → açılınca "Yasal metinler" bölümüne kayar (profil menüsündeki
/// "Yasal metinler ve hesap silme" satırı, `?bolum=yasal`).
class SupportView extends StatelessWidget {
  const SupportView({super.key, this.legal = false});

  final bool legal;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    // Çocuk oturumu: yalnız SSS ve yasal metinler (destek talebi ve hesap silme veliye ait).
    create: (ctx) =>
        SupportViewModel(sl<SupportRepository>(), sl<ProfileRepository>(), legalOnly: ChildAccessScope.read(ctx).isChild)..load(),
    child: _Body(legal: legal),
  );
}

class _Body extends StatelessWidget {
  const _Body({required this.legal});

  final bool legal;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SupportViewModel>();
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: context.l10n.profileSupportTitle),
          Expanded(
            child: ViewStateBuilder<SupportData>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(blocks: [330, 130, 170]),
              builder: (context, data, {required offline}) => _Content(data: data, offline: offline, legal: legal),
            ),
          ),
        ],
      ),
    );
  }
}

class _Content extends StatefulWidget {
  const _Content({required this.data, required this.offline, required this.legal});

  final SupportData data;
  final bool offline, legal;

  @override
  State<_Content> createState() => _ContentState();
}

class _ContentState extends State<_Content> {
  final _scroll = ScrollController();
  final _legalKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.legal) WidgetsBinding.instance.addPostFrameCallback((_) => _revealLegal());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Yasal bölüm listenin sonunda: henüz kurulmadıysa sona atlanır, kurulunca başı görünür hâle getirilir.
  Future<void> _revealLegal() async {
    for (var i = 0; i < 6; i++) {
      if (!mounted) return;
      final target = _legalKey.currentContext;
      if (target != null && target.mounted) {
        // Telefonun ayarı, Kolay Mod ve "Hareketleri azalt" (WCAG 2.3.3).
        final still = target.reduceMotion;
        await Scrollable.ensureVisible(
          target,
          duration: still ? Duration.zero : const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
        return;
      }
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final vm = context.watch<SupportViewModel>();
    final p = context.palette;
    final l = context.l10n;
    return ListView(
      controller: _scroll,
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 32),
      children: [
        if (widget.offline) const OfflineBanner(),
        if (!vm.legalOnly) ...[
          SupportForm(categories: data.categories),
          Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CapsLabel(l.profileSupportMine),
              const SizedBox(height: 8),
              if (data.tickets.isEmpty) Text(l.profileSupportNoTickets, style: AppTypography.body(14, color: p.mut)),
              for (var i = 0; i < data.tickets.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                TicketTile(ticket: data.tickets[i], onTap: () => context.push(Routes.supportTicket(data.tickets[i].id))),
              ],
            ],
          ),
          ),
        ],
        if (data.faq.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CapsLabel(l.profileFaqTitle),
                const SizedBox(height: 6),
                FaqList(items: data.faq, openIndex: vm.openFaq, onToggle: vm.toggleFaq),
              ],
            ),
          ),
        Padding(
          key: _legalKey,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CapsLabel(l.profileLegalTitle),
              const SizedBox(height: 10),
              const LegalLinksCard(),
              // Canlı: silme talebi destek kaydı olarak açılır. Uygulama hesap.bursa.bel.tr'ye yalnız
              // giriş/üyelik için gider; merkezi hesap silme bağlantısı burada yok. Çocukta yok (veliye ait).
              if (!vm.legalOnly) ...[const SizedBox(height: 16), DeleteAccountSection(onRequest: vm.requestDeletion)],
            ],
          ),
        ),
      ],
    );
  }
}
