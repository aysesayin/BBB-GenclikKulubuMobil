import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/profile_picture.dart';
import '../view_model/profile_picture_view_model.dart';

/// Hazır avatarlar: tek seçimli grup (ekran okuyucuda radyo), altında panelden gelen adı. Seçili olan çerçeve ve onay
/// işaretiyle. Sütun sayısı genişliğe ve yazı ölçeğine göre (site gibi 3–6; büyük yazıda 2'ye iner).
class ProfileAvatarGrid extends StatelessWidget {
  const ProfileAvatarGrid({super.key, required this.vm, required this.avatars});

  final ProfilePictureViewModel vm;
  final List<ProfileAvatarOption> avatars;

  static const _gap = 10.0;

  /// Adın sığması istenen en dar sütun (yazı ölçeği 1'de).
  static const _minColumn = 72.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final column = math.max(_AvatarOptionTile.size, MediaQuery.textScalerOf(context).scale(_minColumn));
      final columns = ((box.maxWidth + _gap) / (column + _gap)).floor().clamp(2, 6);
      final width = ((box.maxWidth - _gap * (columns - 1)) / columns).floorToDouble();
      return Wrap(
        spacing: _gap,
        runSpacing: 12,
        children: [
          for (final a in avatars)
            SizedBox(
              width: width,
              child: _AvatarOptionTile(
                avatar: a,
                selected: vm.selectedAvatar == a.id,
                onTap: vm.busy != null
                    ? null
                    : () {
                        Haptics.selection();
                        vm.selectAvatar(a.id);
                      },
              ),
            ),
        ],
      );
    },
  );
}

class _AvatarOptionTile extends StatelessWidget {
  const _AvatarOptionTile({required this.avatar, required this.selected, required this.onTap});

  final ProfileAvatarOption avatar;
  final bool selected;
  final VoidCallback? onTap;

  static const size = 64.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final url = avatar.url;
    final Widget fallback = Container(
      color: p.tile6,
      alignment: Alignment.center,
      child: Text(_initials(avatar.name), style: AppTypography.display(20, color: p.onTile)),
    );
    return Pressable(
      key: Key('profileAvatar-${avatar.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      scale: PressScale.small,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      semanticLabel: avatar.name,
      // Ekran okuyucu yalnız adı okur (yedek baş harfler değil).
      child: ExcludeSemantics(
        child: Column(
          children: [
            SizedBox.square(
              dimension: size,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: selected ? p.teal : p.line, width: selected ? 3 : 1),
                    ),
                    padding: const EdgeInsets.all(3),
                    child: ClipOval(
                      child: url == null
                          ? fallback
                          : CachedNetworkImage(
                              imageUrl: url,
                              width: size,
                              height: size,
                              fit: BoxFit.cover,
                              memCacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
                              placeholder: (_, _) => fallback,
                              errorWidget: (_, _, _) => fallback,
                            ),
                    ),
                  ),
                  if (selected)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: p.teal,
                          shape: BoxShape.circle,
                          border: Border.all(color: p.sf, width: 2),
                        ),
                        alignment: Alignment.center,
                        child: AppIcon(AppIcons.check, size: 12, color: p.sf, strokeWidth: 3),
                      ),
                    ),
                ],
              ),
            ),
            if (avatar.name.isNotEmpty) ...[
              const SizedBox(height: 4),
              UnbrokenText(
                avatar.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body(12, weight: FontWeight.w800, color: p.ink, height: 1.25),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).take(2);
    return trUpper(parts.map((s) => String.fromCharCode(s.runes.first)).join());
  }
}
