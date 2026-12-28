import 'package:flutter/material.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/network/child_profile_codes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/child_access.dart';
import '../../../../data/models/profile/child_link.dart';
import '../../../../data/models/profile/child_management.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/child_detail_view_model.dart';

/// Velinin çocuk ekranındaki uç hataları → metin (sitedeki `hata.cocuk.*`); tanınmayan kod [fallback] ya da genel metin.
String childManagementErrorText(BuildContext context, AppException e, {String? fallback}) {
  final l = context.l10n;
  return switch (e.code) {
    ChildProfileCodes.centralAccountRequired => l.childErrorCentralRequired,
    ChildProfileCodes.notFound => l.childErrorNotFound,
    ChildProfileCodes.permissionInvalid => l.childErrorPermissionInvalid,
    ChildProfileCodes.pinInvalid => l.childErrorPinInvalid,
    ChildProfileCodes.logoutRequestMissing => l.childErrorRequestMissing,
    ChildProfileCodes.deviceLimit => l.childErrorDeviceLimit,
    _ when e is NetworkException || fallback == null => errorMessageOf(context, e),
    _ => fallback,
  };
}

/// İzin adı ve açıklaması (sitedeki `cocuk.izin.{X}`).
(String, String) childPermissionText(AppLocalizations l, ChildPermission p) => switch (p) {
  ChildPermission.game => (l.childPermissionGame, l.childPermissionGameBody),
  ChildPermission.buan => (l.childPermissionBuan, l.childPermissionBuanBody),
  ChildPermission.opportunity => (l.childPermissionOpportunity, l.childPermissionOpportunityBody),
  ChildPermission.gift => (l.childPermissionGift, l.childPermissionGiftBody),
};

String _lang(BuildContext context) => Localizations.localeOf(context).languageCode;

String childDate(BuildContext context, DateTime d) => ProfileFmt.dayMonthYear(d, _lang(context));

String childTime(BuildContext context, DateTime d) => Fmt.pattern('HH:mm', _lang(context)).format(d.toLocal());

/// Sitedeki kart: yüzey, büyük köşe, başlık.
class ChildDetailCard extends StatelessWidget {
  const ChildDetailCard({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: AppTypography.display(19, color: p.ink))),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.extra, this.buan = false});

  final String label, value;
  final String? extra;
  final bool buan;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = buan ? p.purT : p.ink;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: buan ? p.purS : p.bg, borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppTypography.body(12, weight: FontWeight.w900, color: buan ? fg : p.mut)),
            Text(value, style: AppTypography.body(17, weight: FontWeight.w900, color: fg)),
            if (extra != null) Text(extra!, style: AppTypography.body(12, color: fg)),
          ],
        ),
      ),
    );
  }
}

/// Özet (sitedeki sıra): BU'AN (toplam + seviye), son giriş ("Henüz yok"), açık başvuru, hediye; son aldığı fırsatlar.
/// Gelmeyen alan çizilmez (karar 0048).
class ChildSummaryCard extends StatelessWidget {
  const ChildSummaryCard({super.key, required this.summary});

  final ChildSummary summary;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final s = summary;
    final buan = s.buan;
    final last = s.lastLogin;
    final facts = <Widget>[
      if (buan?.totalEarned != null)
        _Fact(label: l.childSummaryBuan, value: Fmt.number(buan!.totalEarned!), extra: buan.levelName, buan: true),
      _Fact(label: l.childSummaryLastLogin, value: last == null ? l.childSummaryNever : '${childDate(context, last)} ${childTime(context, last)}'),
      if (s.openApplications != null) _Fact(label: l.childSummaryApplications, value: '${s.openApplications}'),
      if (buan?.giftCount != null) _Fact(label: l.childSummaryGifts, value: '${buan!.giftCount}'),
    ];
    return ChildDetailCard(
      key: const Key('childSummary'),
      title: l.childSummaryTitle,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final w = (c.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [for (final f in facts) SizedBox(width: w, child: f)],
            );
          },
        ),
        if (s.recentOpportunities.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(l.childSummaryOpportunities, style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink)),
          for (final o in s.recentOpportunities)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: o.title, style: const TextStyle(fontWeight: FontWeight.w900)),
                    for (final part in [?o.partnerName, if (o.claimedAt != null) childDate(context, o.claimedAt!)])
                      TextSpan(text: ' · $part'),
                  ],
                ),
                style: AppTypography.body(12, color: p.ink),
              ),
            ),
        ],
      ],
    );
  }
}

/// İzinler: açıklama, her izin için anahtar (kurumun kapattığında kilit + "Kurum bu bölümü kapattı"), son satırda
/// "Ödeme ve kayıt · Veli yapar". İstek sürerken bütün anahtarlar pasif (sitedeki gibi).
class ChildPermissionsCard extends StatelessWidget {
  const ChildPermissionsCard({super.key, required this.vm, required this.onToggle, this.error});

  final ChildDetailViewModel vm;
  final void Function(ChildPermission permission, bool value) onToggle;

  /// Son değişikliğin hatası (kartın içinde, role=alert).
  final String? error;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final a = vm.access;
    final saving = vm.savingPermission != null;
    return ChildDetailCard(
      title: l.childPermissionsTitle,
      children: [
        Text(l.childPermissionsIntro, style: AppTypography.body(13, color: p.mut, height: 1.4)),
        if (error != null) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(error!, style: AppTypography.body(13, weight: FontWeight.w700, color: p.errorText)),
          ),
        ],
        const SizedBox(height: 8),
        for (final s in a?.permissions ?? const <ChildPermissionSetting>[]) _permission(context, s, saving),
        _row(
          context,
          title: l.childPermissionsPayment,
          subtitle: l.childPermissionsPaymentBody,
          trailing: StatusPill(label: l.childPermissionsParentOnly, icon: AppIcons.lock, background: p.sf, foreground: p.ink, fontSize: 12),
        ),
        if (a?.lastChangedAt case final at?) ...[
          const SizedBox(height: 4),
          Text(
            l.childPermissionsChangedAt('${childDate(context, at)} ${childTime(context, at)}'),
            key: const Key('childPermissionsChangedAt'),
            style: AppTypography.body(12, color: p.mut),
          ),
        ],
      ],
    );
  }

  Widget _permission(BuildContext context, ChildPermissionSetting s, bool saving) {
    final l = context.l10n;
    final p = context.palette;
    final (name, body) = childPermissionText(l, s.permission);
    if (!s.institutionAllows) {
      return _row(
        context,
        key: Key('childPermission-${s.permission.wire}'),
        title: name,
        subtitle: l.childPermissionsInstitutionOff,
        trailing: Semantics(label: l.childPermissionsInstitutionOff, child: AppIcon(AppIcons.lock, size: 18, color: p.mut)),
      );
    }
    final change = saving ? null : (bool v) => onToggle(s.permission, v);
    return MergeSemantics(
      child: _row(
        context,
        key: Key('childPermission-${s.permission.wire}'),
        title: name,
        subtitle: body,
        onTap: change == null ? null : () => change(!s.enabled),
        trailing: Switch(value: s.enabled, onChanged: change),
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    Key? key,
    required String title,
    required String subtitle,
    required Widget trailing,
    VoidCallback? onTap,
  }) {
    final p = context.palette;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink)),
                Text(subtitle, style: AppTypography.body(12, color: p.mut)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          trailing,
        ],
      ),
    );
    return Padding(
      key: key,
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: p.bg,
        borderRadius: BorderRadius.circular(16),
        child: onTap == null
            ? content
            : Pressable(onTap: onTap, haptic: PressHaptic.selection, borderRadius: BorderRadius.circular(16), child: content),
      ),
    );
  }
}

/// Bağlı cihazlar ({n}/{sınır}): her satırda ad, bağlanma yolu · son kullanım, "Kaldır" (onaylı). Sözleşme §6.1: son
/// kullanımı 7 günden eski cihaz "Uzun süredir kullanılmıyor" diye işaretlenir ve "Kaldır" öne çıkar (sitede yok).
/// Altında: bağlama kapalı / sınır dolu notu, "Cihaz bağla", "PIN belirle/değiştir", "Bu cihazı çocuğa ata", PIN notu.
class ChildDevicesCard extends StatelessWidget {
  const ChildDevicesCard({
    super.key,
    required this.vm,
    required this.linkAvailable,
    required this.onRemove,
    required this.onLink,
    required this.onPin,
    required this.onAssign,
  });

  final ChildDetailViewModel vm;

  /// Aydınlatma metni yayımlandı mı (yoksa bağlama düğmeleri yerine not).
  final bool? linkAvailable;
  final ValueChanged<ChildLinkedDevice> onRemove;
  final VoidCallback onLink, onPin, onAssign;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final list = vm.devices;
    final limit = vm.deviceLimit;
    final full = vm.limitReached;
    final at = vm.now();
    final childId = vm.childId;
    return ChildDetailCard(
      key: const Key('childDevices'),
      title: limit == null ? l.childDevicesTitleNoLimit(list.length) : l.childDevicesTitle(list.length, limit),
      children: [
        if (list.isEmpty)
          Text(l.childDevicesEmpty, key: const Key('childDevicesEmpty'), style: AppTypography.body(13, color: p.mut))
        else
          for (final d in list) _device(context, d, at),
        const SizedBox(height: 6),
        if (linkAvailable == false)
          Container(
            key: const Key('childLinkUnavailable'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(16)),
            child: Text(l.childDetailLinkUnavailable, style: AppTypography.body(13, color: p.ink)),
          )
        else if (full && limit != null)
          Text(l.childDevicesLimitFull(limit), key: const Key('childDevicesLimitFull'), style: AppTypography.body(13, color: p.ink)),
        const SizedBox(height: 10),
        if (linkAvailable == true) ...[
          AppButton(
            key: Key('childLink-$childId'),
            label: l.childLinkAction,
            icon: AppIcons.qr,
            size: AppButtonSize.medium,
            onPressed: full ? null : onLink,
          ),
          const SizedBox(height: 8),
        ],
        AppButton.outline(
          key: const Key('childPin'),
          label: vm.pinSet ? l.childPinChange : l.childPinSet,
          onPressed: onPin,
        ),
        if (linkAvailable == true) ...[
          const SizedBox(height: 4),
          AppButton.text(key: Key('childAssign-$childId'), label: l.childLinkAssignAction, onPressed: full ? null : onAssign),
        ],
        const SizedBox(height: 6),
        Text(vm.pinSet ? l.childPinNoteSet : l.childPinNoteNotSet, style: AppTypography.body(12, color: p.mut)),
      ],
    );
  }

  Widget _device(BuildContext context, ChildLinkedDevice d, DateTime at) {
    final l = context.l10n;
    final p = context.palette;
    final name = d.deviceName ?? l.childLinkDeviceUnnamed;
    final stale = d.isStale(at);
    final path = switch (d.linkPath) {
      'KOD' => l.childDevicePathCode,
      'ATA' => l.childDevicePathAssign,
      _ => l.childDevicePathSelf,
    };
    final last = d.lastUsed;
    final sub = [path, if (last != null) l.childDeviceLastUsed(childDate(context, last), childTime(context, last))].join(' · ');
    final busy = vm.removingId == d.sessionId;
    final remove = vm.removingId == null && d.sessionId.isNotEmpty ? () => onRemove(d) : null;
    return Container(
      key: Key('childDevice-${d.sessionId}'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 6, 10),
      decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          AppIcon(d.deviceType == 'WEB' ? AppIcons.globe : AppIcons.phone, size: 22, color: p.ink),
          const SizedBox(width: 12),
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink)),
                  Text(sub, style: AppTypography.body(12, color: p.mut)),
                  if (stale)
                    Text(l.childLinkDeviceStale, style: AppTypography.body(12, weight: FontWeight.w800, color: p.errorText)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          if (stale)
            AppButton(
              key: Key('childDeviceRemove-${d.sessionId}'),
              label: l.childDeviceRemove,
              semanticLabel: l.childDeviceRemoveSemantics(name),
              size: AppButtonSize.small,
              expand: false,
              busy: busy,
              onPressed: remove,
            )
          else
            AppButton.text(
              key: Key('childDeviceRemove-${d.sessionId}'),
              label: l.childDeviceRemove,
              semanticLabel: l.childDeviceRemoveSemantics(name),
              size: AppButtonSize.small,
              expand: false,
              busy: busy,
              onPressed: remove,
            ),
        ],
      ),
    );
  }
}
