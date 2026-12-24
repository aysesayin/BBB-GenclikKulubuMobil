import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/profile_picture.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/document_picker.dart';
import '../../widgets/profile_header.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/profile_picture_view_model.dart';
import 'profile_avatar_grid.dart';
import 'profile_picture_texts.dart';

/// Profil görselini değiştirme penceresi (site `ProfilGorseliDiyalogu.vue`): önizleme + kaldır, hazır avatarlar (tek
/// seçimli grup), fotoğraf yükleme, Vazgeç / Kaydet. Avatar yoksa avatar bölümü, `fotografYuklenebilir` değilse yükleme
/// bölümü çizilmez; `tur = yok` iken "Kaldır" yok. İzin yetmiyorsa yalnız "Yeniden bağlan".
///
/// Başarıda pencere kapanır ve sonucu döner (duyuruyu çağıran yapar).
Future<ProfilePictureOutcome?> showProfilePictureSheet(
  BuildContext context,
  ProfilePictureViewModel vm, {
  required String title,
  required String initials,
}) {
  vm.beginEdit();
  return AppSheet.show<ProfilePictureOutcome>(
    context,
    builder: (_) => ChangeNotifierProvider.value(
      value: vm,
      child: ProfilePictureSheetBody(title: title, initials: initials),
    ),
  );
}

class ProfilePictureSheetBody extends StatelessWidget {
  const ProfilePictureSheetBody({super.key, required this.title, required this.initials});

  final String title, initials;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ProfilePictureViewModel>();
    final info = vm.info;
    final l = context.l10n;
    final p = context.palette;
    final busy = vm.busy != null;
    return Column(
      key: const Key('profilePictureSheet'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: AppTypography.sectionTitle.copyWith(color: p.ink)),
        ),
        const SizedBox(height: 16),
        if (info == null || vm.reconnectNeeded)
          ..._reconnect(context, vm)
        else ...[
          _PreviewRow(vm: vm, info: info, initials: initials),
          if (info.avatars.isNotEmpty) ...[
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: Text(l.profilePicAvatars, style: AppTypography.cardTitle.copyWith(color: p.ink)),
            ),
            const SizedBox(height: 10),
            ProfileAvatarGrid(vm: vm, avatars: info.avatars),
          ],
          if (info.photoUploadable) ...[const SizedBox(height: 20), _PhotoField(vm: vm)],
          if (vm.error case final e?) ...[const SizedBox(height: 16), InlineAlert(profilePictureErrorText(l, e))],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: AppButton.text(
                  label: l.profilePicCancel,
                  onPressed: busy ? null : () => Navigator.of(context).pop(),
                ),
              ),
              if (info.avatars.isNotEmpty || info.photoUploadable) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton(
                    key: const Key('profilePictureSave'),
                    label: l.profilePicSave,
                    size: AppButtonSize.medium,
                    busy: vm.busy == ProfilePictureAction.save,
                    onPressed: !vm.canSave || busy ? null : () => _finish(context, vm.save()),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  List<Widget> _reconnect(BuildContext context, ProfilePictureViewModel vm) {
    final l = context.l10n;
    final p = context.palette;
    return [
      Text(l.profilePicReconnectTitle, style: AppTypography.cardTitle.copyWith(color: p.ink)),
      const SizedBox(height: 6),
      Text(l.profilePicReconnect, style: AppTypography.body(14, color: p.mut, height: 1.4)),
      if (vm.error case final e?) ...[const SizedBox(height: 12), InlineAlert(profilePictureErrorText(l, e))],
      const SizedBox(height: 16),
      AppButton.outline(
        key: const Key('profilePictureReconnect'),
        label: l.profilePicReconnectAction,
        busy: vm.reconnecting,
        onPressed: vm.reconnecting ? null : vm.reconnect,
      ),
      const SizedBox(height: 8),
      AppButton.text(label: l.profilePicCancel, onPressed: () => Navigator.of(context).pop()),
    ];
  }
}

/// Sonuç gelince pencere kapanır (başarı); hata pencerede kalır.
Future<void> _finish(BuildContext context, Future<ProfilePictureOutcome?> run) async {
  final navigator = Navigator.of(context);
  final outcome = await run;
  if (outcome == null) return;
  Haptics.medium();
  navigator.pop(outcome);
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({required this.vm, required this.info, required this.initials});

  final ProfilePictureViewModel vm;
  final ProfilePicture info;
  final String initials;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final photo = vm.photo;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 8,
      children: [
        ExcludeSemantics(
          child: photo == null
              ? ProfileAvatar(key: const Key('profilePicturePreview'), initials: initials, avatarUrl: vm.previewUrl)
              : _PhotoPreview(path: photo.path),
        ),
        if (info.removable)
          AppButton.text(
            key: const Key('profilePictureRemove'),
            label: info.kind == ProfilePictureKind.photo ? l.profilePicRemovePhoto : l.profilePicRemoveAvatar,
            expand: false,
            busy: vm.busy == ProfilePictureAction.remove,
            onPressed: vm.busy != null ? null : () => _finish(context, vm.remove()),
          ),
      ],
    );
  }
}

class _PhotoPreview extends StatelessWidget {
  const _PhotoPreview({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 108,
    child: Center(
      child: ClipOval(
        child: Image.file(
          File(path),
          key: const Key('profilePicturePhotoPreview'),
          width: 92,
          height: 92,
          fit: BoxFit.cover,
          cacheWidth: (92 * MediaQuery.devicePixelRatioOf(context)).round(),
          errorBuilder: (_, _, _) => const SizedBox.square(dimension: 92),
        ),
      ),
    ),
  );
}

/// "Fotoğraf yükle": kamera ya da galeri; ipucu, seçilen dosya ve dosya hatası alanın altında.
class _PhotoField extends StatelessWidget {
  const _PhotoField({required this.vm});

  final ProfilePictureViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final issue = vm.photoIssue;
    final serverError = vm.photoError;
    final error = issue != null
        ? profilePhotoIssueText(l, issue)
        : (serverError == null ? null : profilePictureErrorText(l, serverError));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton.outline(
          key: const Key('profilePictureUpload'),
          label: l.profilePicUpload,
          icon: AppIcons.camera,
          onPressed: vm.busy != null ? null : () => _pick(context),
        ),
        const SizedBox(height: 6),
        Text(l.profilePicUploadHint, style: AppTypography.caption.copyWith(color: p.mut)),
        if (vm.photo case final photo?) ...[
          const SizedBox(height: 4),
          Semantics(
            liveRegion: true,
            child: Text(l.profilePicSelected(photo.name), style: AppTypography.caption.copyWith(color: p.mut)),
          ),
        ],
        if (error != null) ...[
          const SizedBox(height: 4),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              key: const Key('profilePicturePhotoError'),
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.errorText),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _pick(BuildContext context) async {
    final file = await pickDocument(context, files: const [], maxDimension: 1600);
    if (file == null) return;
    await vm.pickPhoto(file);
  }
}
