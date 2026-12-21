import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/profile/child_access.dart';
import '../../../l10n/l10n.dart';

/// "Velini davet et"in hedefi: Bursa Hesabı › Velilerim (sözleşme `mobil-cocuk-profili.md` §4.2). Davet ve kabul Bursa
/// Hesabı'ndadır; GK'de uç yoktur. Sistem tarayıcısında açılır.
final Uri parentInviteUri = Uri.https(ApiConfig.bursaHesapHost, '/velilerim');

/// [parentInviteUri]'yi açar; açılamazsa false.
Future<bool> openParentInvite() async {
  try {
    return await launchUrl(parentInviteUri, mode: LaunchMode.externalApplication);
  } on Object catch (e) {
    debugPrint('[child] davet: $e');
    return false;
  }
}

/// İzin bölümünün çocuğa gösterilen adı (velinin izin ekranıyla aynı metin; site `cocuk.izin.X.ad`).
String childPermissionName(AppLocalizations l, ChildPermission p) => switch (p) {
  ChildPermission.game => l.childPermissionGame,
  ChildPermission.buan => l.childPermissionBuan,
  ChildPermission.opportunity => l.childPermissionOpportunity,
  ChildPermission.gift => l.childPermissionGift,
};

/// Çocuğun yaş grubu adı (§4.1): "Genç üye" / "Minik üye"; yaş grubu yoksa null.
String? childAgeGroupLabel(AppLocalizations l, ChildAccess access) => switch (access.ageGroup) {
  _ when !access.isChild => null,
  ChildAgeGroup.teen => l.childAgeGroupTeen,
  ChildAgeGroup.junior => l.childAgeGroupJunior,
  null => null,
};

/// "Velini davet et" gösterilir mi: veliye ait işte ([permission] null) ve çocuğun bağlı velisi yoksa (`veliBagli`
/// false). Bölüm kapatma veli ayarıdır; velisi yoksa izin kutusunda davet çıkmaz (site `CocukVeliKutusu` ile aynı).
bool childNeedsParentInvite(ChildAccess access, ChildPermission? permission) =>
    permission == null && access.isChild && !access.parentLinked;

/// Kısıt kutusunun başlığı ve metni (site `CocukVeliKutusu`): kapalı bölüm → "Bu bölüm şu an kapalı" + bölüm adı;
/// veliye ait iş → "Bu işlemi velin yapabilir" (velisi yoksa "Henüz bağlı bir velin yok…").
(String title, String body) childRestrictionText(AppLocalizations l, ChildAccess access, ChildPermission? permission) {
  if (permission != null) {
    return (l.childBlockedPermissionTitle, l.childBlockedPermissionBody(childPermissionName(l, permission)));
  }
  return (
    l.childBlockedParentTitle,
    childNeedsParentInvite(access, null) ? l.childBlockedNoParent : l.childBlockedParentBody,
  );
}

/// Çocuk oturumunda veliye ait işlemin (kayıt, ödeme…) yerine çizilen küçük not: kilit + "Bu işlemi velin yapabilir"
/// + kısa açıklama; velisi yoksa "Velini davet et" (site `CocukVeliKutusu yogun`).
class ChildParentNote extends StatelessWidget {
  const ChildParentNote({super.key, this.permission, this.access});

  /// Kapalı bölüm; null → veliye ait iş.
  final ChildPermission? permission;

  /// Verilmezse kapsamdan ([ChildAccessScope]) okunur.
  final ChildAccess? access;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final a = access ?? ChildAccessScope.of(context);
    final (title, body) = childRestrictionText(l, a, permission);
    final invite = childNeedsParentInvite(a, permission);
    return Container(
      key: const Key('childParentNote'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: p.yelS, borderRadius: BorderRadius.circular(18)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: AppIcon(AppIcons.lock, size: 20, color: p.ink, strokeWidth: 2.4),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink, height: 1.3)),
                ),
                const SizedBox(height: 2),
                Text(body, style: AppTypography.body(13, color: p.ink, height: 1.4)),
                if (invite)
                  AppButton.text(
                    key: const Key('childInviteParent'),
                    label: l.childInviteParent,
                    size: AppButtonSize.small,
                    expand: false,
                    onPressed: () => unawaited(openParentInvite()),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
