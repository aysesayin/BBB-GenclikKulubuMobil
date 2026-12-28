import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/survey.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/survey_form_view_model.dart';

/// "Son gün 9 Aralık".
String surveyDeadlineText(AppLocalizations l, DateTime d) => l.surveyDeadline(Fmt.dayMonth(d, l.localeName));

/// Anket satırı: genel anketin adı ya da program adı + son gün (+ BU'AN ödüllüyse "+N BUAN" rozeti); sağda "Yanıtla"
/// ya da "Yanıtlandı".
class SurveyTile extends StatelessWidget {
  const SurveyTile({super.key, required this.survey, required this.answered, required this.onOpen, this.reward});

  final SurveySummary survey;
  final bool answered;
  final VoidCallback onOpen;

  /// Yanıtlayınca kazanılacak BU'AN (yalnız şablonu bir BU'AN görevine bağlı genel ankette).
  final int? reward;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final deadline = survey.deadline;
    return AppCard(
      onTap: answered ? null : onOpen,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          IconTile(icon: AppIcons.poll, color: p.tile2, size: 48, radius: 16, iconSize: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Dar ekranda / büyük yazıda sözcükler harf ortasından bölünmez; gerekirse yazı biraz küçülür.
                UnbrokenText(survey.title ?? survey.programName ?? l.surveyProgramFallback, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
                if (deadline != null) ...[
                  const SizedBox(height: 2),
                  UnbrokenText(surveyDeadlineText(l, deadline), style: AppTypography.body(13, color: p.mut)),
                ],
                if (reward case final r? when r > 0 && !answered) ...[
                  const SizedBox(height: 6),
                  SurveyRewardBadge(amount: r),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (answered)
            StatusPill(label: l.surveyAnswered, icon: AppIcons.check, background: p.successSoft, foreground: p.successText)
          else
            AppButton(label: l.surveyAnswer, onPressed: onOpen, size: AppButtonSize.small, expand: false),
        ],
      ),
    );
  }
}

/// "+N BUAN" rozeti: anketi yanıtlayınca BU'AN kazanılır (ekran okuyucu: "Yanıtlarsan N BUAN").
class SurveyRewardBadge extends StatelessWidget {
  const SurveyRewardBadge({super.key, required this.amount});

  final int amount;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        label: l.surveyRewardSemantics(Fmt.number(amount)),
        excludeSemantics: true,
        child: BuanPointsBadge.text(l.surveyRewardBadge(Fmt.number(amount)), minWidth: 0, height: 24, fontSize: 12),
      ),
    );
  }
}

/// Gönderim sonrası metin: BU'AN kazanımı varsa durumu ("+N BUAN · kısa süre içinde hesabına yazılır" / "incelemede"),
/// yoksa teşekkür.
String surveySentText(AppLocalizations l, SurveyBuanReward? reward) => switch (reward) {
  null => l.surveySent,
  SurveyBuanReward(pending: true, :final amount) => l.surveyRewardPending(Fmt.number(amount)),
  SurveyBuanReward(:final amount) => l.surveyRewardQueued(Fmt.number(amount)),
};

/// Yanıtlanamayan (süresi dolmuş / yanıtlanmış) anket notu.
class SurveyNote extends StatelessWidget {
  const SurveyNote(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: p.yelS, borderRadius: BorderRadius.circular(16)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(AppIcons.info, size: 18, color: p.ink, strokeWidth: 2.4),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink, height: 1.4))),
        ],
      ),
    );
  }
}

/// Tek anket sorusu: başlık (+ zorunlu yıldızı) ve türüne göre giriş — 1–5 puan, evet/hayır, seçenek, metin.
class SurveyQuestionField extends StatelessWidget {
  const SurveyQuestionField({
    super.key,
    required this.question,
    required this.answer,
    required this.onRating,
    required this.onText,
    this.enabled = true,
  });

  final SurveyQuestion question;
  final SurveyAnswer? answer;
  final ValueChanged<int> onRating;
  final ValueChanged<String> onText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final q = question;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: q.text),
              if (q.mandatory) TextSpan(text: ' *', style: TextStyle(color: p.pinkT)),
            ],
          ),
          semanticsLabel: q.mandatory ? '${q.text}, ${l.surveyRequired}' : q.text,
          style: AppTypography.body(15, weight: FontWeight.w900, height: 1.35, color: p.ink),
        ),
        const SizedBox(height: 10),
        switch (q.type) {
          SurveyQuestionType.rating => _RatingRow(value: answer?.rating, enabled: enabled, onChanged: onRating),
          SurveyQuestionType.yesNo => _YesNoRow(value: answer?.text, enabled: enabled, onChanged: onText),
          SurveyQuestionType.choice => _OptionList(options: q.options, value: answer?.text, enabled: enabled, onChanged: onText),
          SurveyQuestionType.text || SurveyQuestionType.unknown => _TextAnswer(
            key: ValueKey(q.id),
            initial: answer?.text ?? '',
            label: q.text,
            enabled: enabled,
            onChanged: onText,
          ),
        },
      ],
    );
  }
}

class _RatingRow extends StatelessWidget {
  const _RatingRow({required this.value, required this.enabled, required this.onChanged});

  final int? value;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        for (var n = 1; n <= 5; n++) ...[
          if (n > 1) const SizedBox(width: 8),
          Expanded(
            child: _ChoiceBox(
              selected: value == n,
              enabled: enabled,
              semanticLabel: context.l10n.surveyRating(n),
              mark: true,
              onTap: () => onChanged(n),
              child: Text('$n', style: AppTypography.number(18, color: value == n ? p.ink : p.mut)),
            ),
          ),
        ],
      ],
    );
  }
}

class _YesNoRow extends StatelessWidget {
  const _YesNoRow({required this.value, required this.enabled, required this.onChanged});

  final String? value;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Row(
      children: [
        for (final (i, (v, label)) in [(SurveyAnswer.yes, l.surveyYes), (SurveyAnswer.no, l.surveyNo)].indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _ChoiceBox(
              selected: value == v,
              enabled: enabled,
              mark: true,
              onTap: () => onChanged(v),
              child: Text(label, style: AppTypography.body(15, weight: FontWeight.w900, color: context.palette.ink)),
            ),
          ),
        ],
      ],
    );
  }
}

class _OptionList extends StatelessWidget {
  const _OptionList({required this.options, required this.value, required this.enabled, required this.onChanged});

  final List<String> options;
  final String? value;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _ChoiceBox(
            selected: value == options[i],
            enabled: enabled,
            height: 48,
            alignment: AlignmentDirectional.centerStart,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            onTap: () => onChanged(options[i]),
            child: Row(
              children: [
                _RadioDot(selected: value == options[i]),
                const SizedBox(width: 10),
                Expanded(child: Text(options[i], style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink))),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Seçilebilir kutu (tek seçimli grupta seçenek): seçiliyken koyu turkuaz kalın çerçeve + yumuşak zemin, [mark] ise
/// sağ üstte onay işareti. Seçim yalnız açık renkle verilmez (WCAG 1.4.1 / 1.4.11); "seçili" bilgisi düğümde (4.1.2).
class _ChoiceBox extends StatelessWidget {
  const _ChoiceBox({
    required this.selected,
    required this.enabled,
    required this.onTap,
    required this.child,
    this.semanticLabel,
    this.mark = false,
    this.height = 52,
    this.alignment = Alignment.center,
    this.padding = EdgeInsets.zero,
  });

  final bool selected, enabled, mark;
  final VoidCallback onTap;
  final Widget child;
  final String? semanticLabel;
  final double height;
  final AlignmentGeometry alignment;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = BorderRadius.circular(16);
    return Pressable(
      onTap: enabled ? onTap : null,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      semanticLabel: semanticLabel,
      borderRadius: radius,
      child: ExcludeSemantics(
        excluding: semanticLabel != null,
        child: Material(
          color: selected ? p.tealS : p.bg,
          borderRadius: radius,
          child: Stack(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                constraints: BoxConstraints(minHeight: height),
                padding: padding,
                alignment: alignment,
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(color: selected ? p.teal : p.line, width: selected ? 3 : 2),
                ),
                child: child,
              ),
              if (selected && mark)
                PositionedDirectional(top: 6, end: 6, child: AppIcon(AppIcons.check, size: 14, color: p.teal, strokeWidth: 3.2)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RadioDot extends StatelessWidget {
  const _RadioDot({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: selected ? p.teal : p.borderStrong, width: 2),
      ),
      child: selected ? Container(width: 10, height: 10, decoration: BoxDecoration(color: p.teal, shape: BoxShape.circle)) : null,
    );
  }
}

/// Açık uçlu yanıt; denetleyici kendi içinde tutulur (yeniden çizimde imleç kaçmaz).
class _TextAnswer extends StatefulWidget {
  const _TextAnswer({super.key, required this.initial, required this.label, required this.enabled, required this.onChanged});

  final String initial, label;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  State<_TextAnswer> createState() => _TextAnswerState();
}

class _TextAnswerState extends State<_TextAnswer> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    textField: true,
    child: TextField(
      controller: _controller,
      enabled: widget.enabled,
      onChanged: widget.onChanged,
      minLines: 3,
      maxLines: 6,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      inputFormatters: [LengthLimitingTextInputFormatter(SurveyFormViewModel.maxTextLength)],
      style: AppTypography.body(16, color: context.palette.ink),
      decoration: InputDecoration(hintText: context.l10n.surveyTextHint),
    ),
  );
}
