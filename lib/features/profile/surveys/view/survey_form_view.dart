import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/survey.dart';
import '../../../../data/repositories/survey_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../buan/points/buan_points_store.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/survey_form_view_model.dart';
import '../widgets/survey_widgets.dart';

/// I · Anket formu (tam ekran). Zorunlu sorular dolmadan "Gönder" kapalıdır; başarıda ekran `true` ile kapanır.
/// BU'AN ödüllü ankette ([SurveyBuanReward]) kazanım "+N BUAN · kısa süre içinde hesabına yazılır" ya da onay
/// bekliyorsa "incelemede" diye bildirilir; onay bekleyende "+N" kutlaması yok. Şablon kimliğiyle açılan anket genel
/// anketlerde yoksa ([SurveyFormViewModel.showListInstead]) hata yerine anket listesi açılır.
class SurveyFormView extends StatelessWidget {
  const SurveyFormView({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => SurveyFormViewModel(sl<SurveyRepository>(), id, points: BuanPointsStore.shared)..load(),
    child: const _Body(),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SurveyFormViewModel>();
    final l = context.l10n;
    final form = vm.state.dataOrNull;
    final missing = vm.missingRequired;
    if (vm.showListInstead) return const _OpenSurveyList();
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.profileMenuSurveys),
          Expanded(
            child: ViewStateBuilder<SurveyForm>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(blocks: [110, 150, 150]),
              builder: (context, data, {required offline}) => _Content(form: data, offline: offline),
            ),
          ),
          if (form != null && form.answerable)
            StickyBottomBar(
              child: AppButton(
                label: missing > 0 ? l.surveyMissing(missing) : l.surveySend,
                busy: vm.sending,
                onPressed: vm.canSubmit ? () => _submit(context) : null,
              ),
            ),
        ],
      ),
    );
  }

  /// Başarıda teşekkür / BU'AN kazanım notu uygulamanın ortak bildirim alanında gösterilir (form kapanınca da kalır;
  /// anket listeden, görev detayından ya da bildirimden açılmış olabilir), ekran `true` ile kapanır.
  Future<void> _submit(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final vm = context.read<SurveyFormViewModel>();
    final sent = await vm.submit();
    if (!sent || !context.mounted) return;
    showProfileSnack(context, surveySentText(context.l10n, vm.reward));
    context.pop(true);
  }
}

/// Formun yerine anket listesi: itilerek açıldıysa (görev detayı, Keşfet) sayfa listeyle değişir; bağlantıyla
/// açıldıysa listeye gidilir (liste zaten alttaysa ikinci kez açılmaz). Yalnız bir kez. Değiştirilen sayfayı itenin
/// beklediği sonuç (görev detayı dönüşte görevi yeniler) liste kapanınca tamamlanır: go_router değiştirilen sayfanın
/// `push` sonucunu kendisi tamamlamaz.
class _OpenSurveyList extends StatefulWidget {
  const _OpenSurveyList();

  @override
  State<_OpenSurveyList> createState() => _OpenSurveyListState();
}

class _OpenSurveyListState extends State<_OpenSurveyList> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final router = GoRouter.of(context);
      final top = router.routerDelegate.currentConfiguration.lastOrNull;
      if (router.canPop() && top is ImperativeRouteMatch) {
        router.pushReplacement<Object?>(Routes.surveys).then((value) {
          if (!top.completer.isCompleted) top.complete(value);
        });
      } else {
        router.go(Routes.surveys);
      }
    });
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: SizedBox.shrink());
}

class _Content extends StatelessWidget {
  const _Content({required this.form, required this.offline});

  final SurveyForm form;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SurveyFormViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final deadline = form.deadline;
    final description = form.description;
    final error = vm.error;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        if (offline) const Padding(padding: EdgeInsets.only(bottom: 12), child: OfflineBanner(margin: EdgeInsets.zero)),
        Text(form.programName ?? (form.general ? l.hspSurveyGeneral : l.surveyProgramFallback), style: AppTypography.body(13, weight: FontWeight.w900, color: p.pinkT)),
        const SizedBox(height: 4),
        Semantics(header: true, child: Text(form.title, style: AppTypography.display(24, height: 1.12, color: p.ink))),
        if (deadline != null) ...[
          const SizedBox(height: 4),
          Text(surveyDeadlineText(l, deadline), style: AppTypography.body(13, color: p.mut)),
        ],
        if (description != null) ...[
          const SizedBox(height: 12),
          Text(description, style: AppTypography.body(14, weight: FontWeight.w600, height: 1.5, color: p.mut)),
        ],
        const SizedBox(height: 18),
        if (!form.answerable) ...[
          SurveyNote(l.surveyClosed),
          const SizedBox(height: 18),
        ],
        for (var i = 0; i < form.questions.length; i++) ...[
          if (i > 0) const SizedBox(height: 22),
          SurveyQuestionField(
            question: form.questions[i],
            answer: vm.answerOf(form.questions[i].id),
            enabled: form.answerable && !vm.sending,
            onRating: (v) => vm.setRating(form.questions[i], v),
            onText: (v) => vm.setText(form.questions[i], v),
          ),
        ],
        if (form.answerable && form.questions.any((q) => q.mandatory)) ...[
          const SizedBox(height: 18),
          Text(l.surveyRequiredHint, style: AppTypography.body(12, color: p.mut)),
        ],
        if (error != null) ...[
          const SizedBox(height: 12),
          InlineAlert(errorMessageOf(context, error)),
        ],
      ],
    );
  }
}
