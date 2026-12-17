import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/support.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/dashed_drop_zone.dart';
import '../../widgets/document_picker.dart';
import '../../widgets/profile_icons.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/support_view_model.dart';

/// Talebin konu adı; konu bilinmiyorsa (panelden kapatılmış) "Destek".
String supportTopicLabel(AppLocalizations l, SupportTicket t) => t.category.isEmpty ? l.profileSupportTitle : t.category;

/// Yeni destek talebi: Konu (panelden yönetilen liste, sitedeki formla aynı) + Başlık + Mesaj, isteğe bağlı ek.
class SupportForm extends StatefulWidget {
  const SupportForm({super.key, required this.categories});

  final List<SupportCategory> categories;

  @override
  State<SupportForm> createState() => _SupportFormState();
}

class _SupportFormState extends State<SupportForm> {
  final _subject = TextEditingController();
  final _message = TextEditingController();

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _attach() async {
    final vm = context.read<SupportViewModel>();
    final doc = await pickDocument(context);
    if (doc != null) vm.setAttachment(doc);
  }

  Future<void> _send() async {
    final vm = context.read<SupportViewModel>();
    final l = context.l10n;
    FocusScope.of(context).unfocus();
    final ticket = await vm.submit(subject: _subject.text, message: _message.text);
    if (ticket == null || !mounted) return;
    _subject.clear();
    _message.clear();
    Haptics.medium();
    showProfileSnack(context, l.profileSupportSent(ticket.number));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SupportViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final labelStyle = AppTypography.body(14, weight: FontWeight.w800, color: p.ink);
    final att = vm.attachment;
    final topics = widget.categories;
    final issue = switch (vm.issue) {
      SupportFormIssue.topicMissing => l.profileSupportTopicMissing,
      SupportFormIssue.subjectShort => l.profileSupportSubjectShort,
      SupportFormIssue.messageShort => l.profileSupportMessageShort,
      SupportFormIssue.tooLarge => l.profileDiscountTooLarge,
      null => vm.error == null ? null : errorMessageOf(context, vm.error!),
    };
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Üç alan da zorunlu: görünür yıldız + not, ekran okuyucuda "…, zorunlu"; en az uzunluk baştan yazılı
          // (WCAG 3.3.2). Görünen etiket alanın erişilebilir adıdır (WCAG 1.3.1 / 4.1.2).
          const RequiredLegend(),
          const SizedBox(height: 10),
          FieldLabel(l.profileSupportTopic, required: true, style: labelStyle),
          const SizedBox(height: 6),
          if (topics.isEmpty)
            InlineAlert(l.profileSupportNoTopics)
          else
            Semantics(
              label: fieldSemanticName(l, l.profileSupportTopic, required: true),
              child: _TopicField(topics: topics, value: vm.categoryId, onChanged: vm.sending ? null : vm.setCategory),
            ),
          const SizedBox(height: 12),
          FieldLabel(l.profileSupportSubject, required: true, style: labelStyle),
          const SizedBox(height: 6),
          Semantics(
            label: fieldSemanticName(l, l.profileSupportSubject, required: true),
            child: TextField(
              controller: _subject,
              maxLength: SupportViewModel.maxSubjectLength,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              onChanged: (_) => vm.clearIssue(),
              style: AppTypography.body(15, weight: FontWeight.w600, color: p.ink),
              decoration: InputDecoration(
                hintText: l.profileSupportSubjectHint,
                helperText: l.a11yProfileMinChars(SupportViewModel.minSubjectLength),
                helperStyle: AppTypography.body(12, weight: FontWeight.w600, color: p.mut),
                helperMaxLines: 2,
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          FieldLabel(l.profileSupportMessage, required: true, style: labelStyle),
          const SizedBox(height: 6),
          Semantics(
            label: fieldSemanticName(l, l.profileSupportMessage, required: true),
            child: TextField(
              controller: _message,
              minLines: 3,
              maxLines: 6,
              maxLength: SupportViewModel.maxMessageLength,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => vm.clearIssue(),
              style: AppTypography.body(15, weight: FontWeight.w600, color: p.ink),
              decoration: InputDecoration(
                hintText: l.profileSupportMessageHint,
                helperText: l.a11yProfileMinChars(SupportViewModel.minMessageLength),
                helperStyle: AppTypography.body(12, weight: FontWeight.w600, color: p.mut),
                helperMaxLines: 2,
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ),
          if (att != null) ...[
            const SizedBox(height: 12),
            PickedFileRow(name: att.name, removeLabel: l.profileSupportRemoveAttachment, onRemove: () => vm.setAttachment(null)),
          ],
          if (issue != null) ...[const SizedBox(height: 12), InlineAlert(issue)],
          const SizedBox(height: 12),
          Row(
            children: [
              _AttachButton(label: l.profileSupportAttach, onTap: vm.sending ? null : _attach),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  label: l.profileSupportSend,
                  size: AppButtonSize.medium,
                  busy: vm.sending,
                  // Konu listesi alınamadıysa talep açılamaz (konu zorunlu).
                  onPressed: topics.isEmpty ? null : _send,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Konu seçimi: panelden gelen liste; başta "Seç" (sitedeki gibi).
class _TopicField extends StatelessWidget {
  const _TopicField({required this.topics, required this.value, required this.onChanged});

  final List<SupportCategory> topics;
  final String? value;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final change = onChanged;
    return DropdownButtonFormField<String>(
      // Liste yenilenip seçili konu düşerse alan da boşalsın (alan kendi değerini tutar).
      key: ValueKey(value),
      initialValue: value,
      hint: Text(context.l10n.profileSupportTopicPick, style: AppTypography.body(15, color: p.mut)),
      isExpanded: true,
      borderRadius: BorderRadius.circular(AppRadii.md),
      dropdownColor: p.sf,
      icon: AppIcon(AppIcons.chevronDown, size: 18, color: p.mut, strokeWidth: 2.6),
      // Satır yüksekliği açık verilir: alan yüksekliği buna göre hesaplanır, büyük yazıda seçili konu kırpılmaz.
      style: AppTypography.body(15, color: p.ink, height: 1.4),
      decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14)),
      // Alanda seçili konu tek satır (sığmazsa "…"); açılan listede tamamı görünür.
      selectedItemBuilder: (context) => [
        for (final c in topics) Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
      items: [for (final c in topics) DropdownMenuItem(value: c.id, child: Text(c.name))],
      onChanged: change == null
          ? null
          : (id) {
              if (id != null) change(id);
            },
    );
  }
}

class _AttachButton extends StatelessWidget {
  const _AttachButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: p.line, width: 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(ProfileIcons.paperclip, size: 18, color: p.ink, strokeWidth: 2.4),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink),
            ),
          ],
        ),
      ),
    );
  }
}
