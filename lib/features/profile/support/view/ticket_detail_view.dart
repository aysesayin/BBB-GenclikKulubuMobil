import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/support.dart';
import '../../../../data/repositories/support_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/ticket_detail_view_model.dart';
import '../widgets/support_form.dart';
import '../widgets/support_lists.dart';

/// Destek talebi detayı: konu, durum, ilk açıklama ve yazışma; altta yanıt alanı (talep kapanmadıysa).
class TicketDetailView extends StatelessWidget {
  const TicketDetailView({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => TicketDetailViewModel(sl<SupportRepository>(), id)..load(),
    child: const _Body(),
  );
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  final _reply = TextEditingController();

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _send(TicketDetailViewModel vm) async {
    final l = context.l10n;
    FocusScope.of(context).unfocus();
    final error = await vm.send(_reply.text);
    if (!mounted) return;
    if (error == null) {
      _reply.clear();
      // Yanıt yazışmaya sessizce eklenir; ekran okuyucuya söyle (WCAG 4.1.3).
      context.announce(l.a11yProfileTicketReplySent);
      return;
    }
    showProfileSnack(
      context,
      error.code == TicketDetailViewModel.closedCode ? l.profileTicketClosedNote : errorMessageOf(context, error),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TicketDetailViewModel>();
    final l = context.l10n;
    final p = context.palette;
    final data = vm.state.dataOrNull;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: data == null ? l.profileMenuSupport : l.profileTicketDetailTitle(data.ticket.number)),
          Expanded(
            child: ViewStateBuilder<SupportTicketDetail>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(blocks: [72, 96, 96]),
              builder: (context, d, {required offline}) => RefreshIndicator(
                onRefresh: vm.load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  children: [
                    if (offline) const OfflineBanner(),
                    Semantics(header: true, child: Text(d.ticket.subject, style: AppTypography.display(22, color: p.ink))),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        TicketStatusPill(status: d.ticket.status),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            l.profileTicketMeta(
                              supportTopicLabel(l, d.ticket),
                              ProfileFmt.dayMonth(d.ticket.createdAt, Localizations.localeOf(context).languageCode),
                            ),
                            style: AppTypography.body(13, color: p.mut),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (d.description.isNotEmpty)
                      _Bubble(author: SupportAuthor.citizen, text: d.description, time: d.ticket.createdAt),
                    for (final m in d.messages) _Bubble(author: m.author, text: m.text, time: m.createdAt),
                    if (d.messages.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(l.profileTicketNoReplies, style: AppTypography.body(13, color: p.mut)),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (data != null) data.canReply ? _composer(vm) : _closedNote(),
        ],
      ),
    );
  }

  Widget _composer(TicketDetailViewModel vm) {
    final l = context.l10n;
    final p = context.palette;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(color: p.sf, border: Border(top: BorderSide(color: p.line))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            // Alanın adı görünen yer tutucu metniyle aynı; yazmaya başlayınca da okunur (WCAG 4.1.2 / 2.5.3).
            child: Semantics(
              label: l.profileTicketReplyHint,
              child: TextField(
                controller: _reply,
                minLines: 1,
                maxLines: 4,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: l.profileTicketReplyHint, counterText: '', border: InputBorder.none),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // En az 112 px; büyük yazıda düğme genişler, "Gönder" harf ortasından bölünmez (WCAG 1.4.4).
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 112),
            child: AppButton(
              label: l.profileTicketSend,
              size: AppButtonSize.medium,
              expand: false,
              busy: vm.sending,
              onPressed: () => _send(vm),
            ),
          ),
        ],
      ),
    );
  }

  Widget _closedNote() {
    final p = context.palette;
    return Container(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 14 + MediaQuery.paddingOf(context).bottom),
      color: p.sf2,
      child: Text(context.l10n.profileTicketClosedNote, textAlign: TextAlign.center, style: AppTypography.body(13, color: p.mut)),
    );
  }
}

/// Yazışma balonu: kişinin mesajı sağda, destek ekibi ve sistem solda (yazar ve saat ile).
class _Bubble extends StatelessWidget {
  const _Bubble({required this.author, required this.text, required this.time});

  final SupportAuthor author;
  final String text;
  final DateTime time;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final mine = author == SupportAuthor.citizen;
    final who = switch (author) {
      SupportAuthor.citizen => l.profileTicketYou,
      SupportAuthor.staff => l.profileTicketStaff,
      SupportAuthor.system => l.profileTicketSystem,
    };
    final when = Fmt.pattern('d MMM HH:mm', Localizations.localeOf(context).languageCode).format(time.toLocal()).replaceAll('.', '');
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(
          color: mine ? p.tealS : p.sf,
          borderRadius: BorderRadiusDirectional.only(
            topStart: const Radius.circular(18),
            topEnd: const Radius.circular(18),
            bottomStart: Radius.circular(mine ? 18 : 4),
            bottomEnd: Radius.circular(mine ? 4 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$who · $when', style: AppTypography.body(11, weight: FontWeight.w800, color: p.mut)),
            const SizedBox(height: 4),
            Text(text, style: AppTypography.body(14, color: p.ink, height: 1.4)),
          ],
        ),
      ),
    );
  }
}
