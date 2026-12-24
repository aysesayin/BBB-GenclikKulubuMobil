import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/profile_picture.dart';
import '../view_model/profile_picture_view_model.dart';

/// Hazır avatarlar: tek seçimli grup (ekran okuyucuda radyo), adı etiket. Seçili olan çerçeve ve onay işaretiyle.
class ProfileAvatarGrid extends StatelessWidget {
  const ProfileAvatarGrid({super.key, required this.vm, required this.avatars});

  final ProfilePictureViewModel vm;
  final List<ProfileAvatarOption> avatars;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 10,
    children: [
      for (final a in avatars)
        _AvatarOptionTile(
          avatar: a,
          selected: vm.selectedAvatar == a.id,
          onTap: vm.busy != null
              ? null
              : () {
                  Haptics.selection();
                  vm.selectAvatar(a.id);
                },
        ),
    ],
  );
}

class _AvatarOptionTile extends StatelessWidget {
  const _AvatarOptionTile({required this.avatar, required this.selected, required this.onTap});

  final ProfileAvatarOption avatar;
  final bool selected;
  final VoidCallback? onTap;

  static const _size = 64.0;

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
      circle: true,
      scale: PressScale.small,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      semanticLabel: avatar.name,
      // Ekran okuyucu yalnız adı okur (yedek baş harfler değil).
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: _size,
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
                          width: _size,
                          height: _size,
                          fit: BoxFit.cover,
                          memCacheWidth: (_size * MediaQuery.devicePixelRatioOf(context)).round(),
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
      ),
    );
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).take(2);
    return trUpper(parts.map((s) => String.fromCharCode(s.runes.first)).join());
  }
}
