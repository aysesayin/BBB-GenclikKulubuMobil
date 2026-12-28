import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/profile/user_profile.dart';
import '../../../l10n/l10n.dart';
import 'profile_icons.dart';
import 'user_code_row.dart';

/// Profil başlığı: blob avatar (baş harfler) + düzenle butonu, ad, seviye çipi, üye no, kullanıcı kodu, maskeli TCKN.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.user,
    required this.onEditAvatar,
    this.avatarBusy = false,
    this.ageGroupLabel,
    this.editAvatarLabel,
  });

  final UserProfile user;

  /// Çocuk oturumunda kişinin kendi adı ("Genç üye" / "Minik üye"); yetişkinde ve yaş grubu bilinmiyorsa null.
  final String? ageGroupLabel;
  /// null → düzenleme düğmesi yok (görsel ucu yok ya da kapalı, velinin bağladığı çocuk cihazı).
  final VoidCallback? onEditAvatar;
  final bool avatarBusy;

  /// Düzenleme düğmesinin ekran okuyucu adı ("Fotoğrafını değiştir" / "Avatarını değiştir").
  final String? editAvatarLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Column(
      children: [
        // Görsel Bursa Hesabı'ndan (`avatarUrl`) gelir; boşsa ya da yüklenemezse ad-soyadın baş harfleri. Düzenleme
        // profil görseli ucu (`auth/bursa-hesap/profil/gorsel`) yapılacak bir iş bildirdiyse çizilir.
        ProfileAvatar(
          initials: user.initials,
          avatarUrl: user.avatarUrl,
          onEdit: onEditAvatar,
          busy: avatarBusy,
          editLabel: editAvatarLabel,
        ),
        const SizedBox(height: 10),
        Semantics(
          header: true,
          child: Text(
            user.fullName,
            textAlign: TextAlign.center,
            style: AppTypography.display(28, height: 1, color: p.ink),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            if (ageGroupLabel case final label?) _AgeGroupChip(text: label),
            // Seviye okunamazsa çip çizilmez.
            if (user.levelName.isNotEmpty) _LevelChip(text: l.profileLevelChip(user.level, user.levelName)),
            if (user.memberNo.isNotEmpty)
              Text(
                l.profileMemberNo(user.memberNo),
                style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
              ),
          ],
        ),
        // Bursa Hesabı kullanıcı kodu (ortak karar 0056), kopyalanabilir; kodu olmayan üyede satır yok.
        if (user.displayUserCode case final code?) UserCodeRow(code: code),
        // Canlı modda TC saklanmaz (merkezi kimlik); alan zaten boş gelir, yine de gizlenir.
        if (user.tcknMasked.isNotEmpty && !ApiConfig.isLive) ...[
          const SizedBox(height: 4),
          Text(
            l.profileTckn(user.displayTckn),
            style: AppTypography.number(12, weight: FontWeight.w700, color: p.mut),
          ),
        ],
      ],
    );
  }
}

/// 108 px blob avatar. [onEdit] null ise düzenle butonu gizlenir.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.initials, this.avatarUrl, this.onEdit, this.busy = false, this.icon, this.editLabel});

  final String initials;
  final String? avatarUrl;
  final VoidCallback? onEdit;
  final bool busy;

  /// Düzenle butonunun ekran okuyucu adı; null → "Avatarı düzenle".
  final String? editLabel;

  /// Baş harf yerine ikon (misafir).
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final url = avatarUrl;
    final Widget fallback = icon != null
        ? AppIcon(icon!, size: 44, color: p.onTile, strokeWidth: 2.2)
        : ExcludeSemantics(child: Text(initials, style: AppTypography.display(40, color: p.onTile)));
    return SizedBox.square(
      dimension: 108,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          SvgArt(
            '<svg viewBox="0 0 108 108"><path d="M58 4c28 2 46 22 46 50s-20 50-50 50S4 84 4 54 26 2 58 4z" '
            'fill="${p.tile6.hex}" stroke="${p.onTile.hex}" stroke-width="3"/></svg>',
            width: 108,
            height: 108,
          ),
          Positioned.fill(
            child: Center(
              child: url != null && url.isNotEmpty
                  ? ClipOval(
                      // 92 px kutu için tam çözünürlük çözmek yerine genişliğe göre küçült (bellek/CPU). Yüklenirken ve
                      // yüklenemezse baş harfler kalır.
                      child: CachedNetworkImage(
                        imageUrl: url,
                        width: 92,
                        height: 92,
                        fit: BoxFit.cover,
                        memCacheWidth: (2 * 92 * MediaQuery.devicePixelRatioOf(context)).round(),
                        placeholder: (_, _) => fallback,
                        errorWidget: (_, _, _) => fallback,
                      ),
                    )
                  : fallback,
            ),
          ),
          if (onEdit != null)
            PositionedDirectional(
              end: -4,
              bottom: 0,
              child: Pressable(
                onTap: busy ? null : onEdit,
                scale: PressScale.small,
                circle: true,
                semanticLabel: editLabel ?? context.l10n.profileEditAvatar,
                child: Container(
                  width: AppSpacing.minTouch,
                  height: AppSpacing.minTouch,
                  alignment: Alignment.center,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: p.buanFill,
                      shape: BoxShape.circle,
                      border: Border.all(color: p.bg, width: 3),
                    ),
                    alignment: Alignment.center,
                    child: busy
                        ? SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2.4, color: p.onBuan))
                        : AppIcon(ProfileIcons.pencil, size: 18, color: p.onBuan, strokeWidth: 2.4),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Çocuğun yaş grubu adı: kilit + "Genç üye" (site hesap kabuğundaki rozet).
class _AgeGroupChip extends StatelessWidget {
  const _AgeGroupChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      key: const Key('profileAgeGroup'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: p.yelS, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(AppIcons.lock, size: 14, color: p.ink, strokeWidth: 2.4),
          const SizedBox(width: 5),
          Text(text, style: AppTypography.body(13, weight: FontWeight.w900, color: p.ink)),
        ],
      ),
    );
  }
}

/// Eğik seviye çipi ("Sv 3 · Kâşif" ya da canlıda "Seviye · Yakında").
class _LevelChip extends StatelessWidget {
  const _LevelChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Transform.rotate(
      angle: -3 * math.pi / 180,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: p.cta,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.onTile, width: 2),
        ),
        child: Text(text, style: AppTypography.body(12, weight: FontWeight.w900, color: p.onCta)),
      ),
    );
  }
}
