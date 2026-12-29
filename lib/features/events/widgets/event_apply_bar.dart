import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/services/registration_status.dart';
import '../../../l10n/l10n.dart';
import '../../child_profile/widgets/child_parent_note.dart';
import '../../services/widgets/staff_only_parts.dart';
import '../view_model/event_detail_view_model.dart';
import 'events_icons.dart';

/// G2 yapışkan alt çubuk: 56 px "Takvime ekle" + duruma göre başvuru CTA'sı.
class EventApplyBar extends StatelessWidget {
  const EventApplyBar({
    super.key,
    required this.cta,
    required this.busy,
    required this.onApply,
    required this.onCalendar,
    this.leading,
    this.opensLabel,
    this.showApply = true,
    this.action = RegistrationAction.register,
    this.price = 0,
    this.enabled = true,
    this.label,
  });

  final EventCta cta;
  final bool busy;
  final VoidCallback onApply;
  final VoidCallback onCalendar;

  /// Kayıt henüz açılmadıysa kilitli düğmenin metni ("Kayıt 20 Oca 10:00'da açılır").
  final String? opensLabel;

  /// Takvim düğmesinin yerine (ör. çok günlü programda ücret).
  final Widget? leading;

  /// false → başvuru düğmesi yerine "Bu işlemi velin yapabilir" notu (çocuk oturumu: başvuru veliye ait; site
  /// `ProgramKayitCta`); takvim / ücret kalır.
  final bool showApply;

  /// Kayıt düğmesinin eylemi (`kayitEylemi`, ortak karar 0071; site `EventDetailPanel`): "Kaydol" ya da "Başvur".
  /// [RegistrationAction.none] görünümde [EventCta.invited] olarak gelir, düğme çizilmez.
  final RegistrationAction action;

  /// Ücret (0 → ücretsiz). Ücretli programda düğme "Kaydol · ₺…" yazar; ücret [leading]'de gösteriliyorsa yazmaz.
  final num price;

  /// Kayıt açık ama sayfadaki seçim kilitli (seçili kişi programa uymuyor) ya da yükleniyor: düğme pasif.
  final bool enabled;

  /// Kayıt düğmesinin metni (seansla satılan programda "Saat seç" / "Devam et"); null → eylem ve ücretten.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return StickyBottomBar(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leading case final w?)
            w
          else
          Pressable(
            onTap: onCalendar,
            scale: PressScale.small,
            circle: true,
            semanticLabel: l.eventAddToCalendar,
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.line, width: 2)),
              alignment: Alignment.center,
              child: AppIcon(EventIcons.calendarPlus, size: 22, color: p.ink),
            ),
          ),
          SizedBox(width: leading == null ? 10 : 16),
          Expanded(child: showApply ? _cta(context) : const ChildParentNote()),
        ],
      ),
    );
  }

  Widget _cta(BuildContext context) {
    final l = context.l10n;
    return switch (cta) {
      EventCta.apply => AppButton(label: label ?? _applyLabel(context), busy: busy, onPressed: enabled ? onApply : null),
      EventCta.waitlist => AppButton(label: l.eventJoinWaitlist, busy: busy, onPressed: enabled ? onApply : null, variant: AppButtonVariant.outlineInk),
      EventCta.applied => _DoneButton(label: l.eventApplied),
      EventCta.waitlisted => _DoneButton(label: l.eventWaitlisted),
      // Kapalı düğmeler kilitli görünür: neden ve sonraki adım sayfadaki kartta.
      EventCta.full => _Locked(label: l.eventFullCta),
      EventCta.closed => _Locked(label: l.eventClosedCta),
      EventCta.quotaBlocked => _Locked(label: l.eventQuotaBlockedCta),
      EventCta.notYetOpen => _Locked(label: opensLabel ?? l.kytCtaNotYetOpen),
      EventCta.salesEnded => _Locked(label: l.kytCtaSalesEnded),
      EventCta.started => _Locked(label: l.kytCtaProgramStarted),
      // Davetli programda kayıt düğmesi yok; bilgi notu detayda.
      EventCta.invited => _InfoLabel(label: l.kytBadgeInvited),
      // Personele özel programda hedef kitlede olmayan kişi: düğme yerine açıklama (ortak karar 0078).
      EventCta.staffOnly => const StaffOnlyNote(),
    };
  }

  /// Site `EventDetailPanel` `cta`: `BASVUR` → "Başvur", diğerleri "Kaydol"; ücretliyse "· ücret" eklenir.
  String _applyLabel(BuildContext context) {
    final l = context.l10n;
    final apply = action == RegistrationAction.apply;
    if (leading != null || price <= 0) return apply ? l.kyeApply : l.kyeRegister;
    final fee = Fmt.currency(price);
    return apply ? l.kyeApplyPaid(fee) : l.kyeRegisterPaid(fee);
  }
}

/// Kilitli (pasif) düğme: gri zemin, kilit ikonu ve neden ("Kayıt 20 Oca 10:00'da açılır").
class _Locked extends StatelessWidget {
  const _Locked({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      enabled: false,
      label: label,
      excludeSemantics: true,
      child: Container(
        height: 56,
        decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(28)),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(AppIcons.lock, size: 18, color: p.mut, strokeWidth: 2.6),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, style: AppTypography.buttonL.copyWith(color: p.mut)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Düğme yerine pasif bilgi etiketi (davetli program).
class _InfoLabel extends StatelessWidget {
  const _InfoLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 56,
      decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(28)),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.buttonL.copyWith(color: p.ink)),
    );
  }
}

/// "Başvurun alındı" — yeşil yumuşak dolgu, onay işareti, gölgesiz (pasif).
class _DoneButton extends StatelessWidget {
  const _DoneButton({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        height: 56,
        decoration: BoxDecoration(color: p.grnS, borderRadius: BorderRadius.circular(28)),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(AppIcons.check, size: 20, color: p.grnT, strokeWidth: 3),
            const SizedBox(width: 8),
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.buttonL.copyWith(color: p.grnT))),
          ],
        ),
      ),
    );
  }
}
