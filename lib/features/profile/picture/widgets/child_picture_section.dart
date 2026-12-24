import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/profile_header.dart';
import '../profile_picture_flow.dart';
import '../view_model/profile_picture_view_model.dart';

/// Velinin çocuk ekranında görsel ve "Avatarı değiştir" (site `cocuk-profili/[id].vue` → `ProfilGorseli :cocuk-id`).
/// Çocukta yalnız avatar. Bilgi ekran açılınca bir kez okunur; okunamazsa (uç yok, ağ) bölüm çizilmez.
/// [viewModel] yalnız testte verilir.
class ChildPictureSection extends StatelessWidget {
  const ChildPictureSection({super.key, required this.childId, required this.name, this.viewModel});

  final String childId;
  final String name;
  final ProfilePictureViewModel? viewModel;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => viewModel ?? createProfilePictureViewModel(childId: childId),
    child: _Body(name: name),
  );
}

class _Body extends StatelessWidget {
  const _Body({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ProfilePictureViewModel>();
    final info = vm.info;
    if (info == null) return const SizedBox.shrink();
    final l = context.l10n;
    final initials = _initials(name);
    final title = profilePictureButtonText(l, forChild: true, childSession: false);
    return Padding(
      key: const Key('childPicture'),
      padding: const EdgeInsets.only(bottom: 16),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 8,
        children: [
          ProfileAvatar(initials: initials, avatarUrl: info.url),
          if (vm.showButton)
            AppButton.outline(
              key: const Key('childPictureChange'),
              label: title,
              icon: AppIcons.camera,
              expand: false,
              onPressed: () => openProfilePicture(context, vm, title: title, initials: initials),
            ),
        ],
      ),
    );
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).take(2);
    return trUpper(parts.map((s) => String.fromCharCode(s.runes.first)).join());
  }
}
