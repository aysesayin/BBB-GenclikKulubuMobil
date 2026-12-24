import 'package:flutter/material.dart';

import '../../../core/di/locator.dart';
import '../../../data/models/profile/child_access.dart';
import '../../../data/repositories/profile_picture_repository.dart';
import '../../../l10n/l10n.dart';
import '../hesap_reconnect.dart';
import '../widgets/profile_ui.dart';
import 'view_model/profile_picture_view_model.dart';
import 'widgets/profile_picture_sheet.dart';

/// Bu oturum kendi görselini değiştirebilir mi (sözleşme §3 "Kim neyi yapabilir"): yetişkin ve kendi Bursa Hesabı ile
/// giren çocuk evet; velinin kodla (`KOD`) ya da cihazını atayarak (`ATA`, PIN'li) açtığı çocuk oturumunda düğme hiç
/// yoktur (sunucu da `veliGerekli` döner). Bağlama yolu bilinmeyen eski sunucuda karar `durum`'a kalır.
bool profilePictureAllowed(ChildAccess access) =>
    !access.isChild || access.linkPath == null || access.linkPath == ChildLinkPath.selfLogin;

/// Ekranın görsel ViewModel'i (DI'da depo yoksa pasif: düğme yok). Ekran açılınca bilgi bir kez okunur.
ProfilePictureViewModel createProfilePictureViewModel({String? childId, bool enabled = true}) => ProfilePictureViewModel(
  sl.isRegistered<ProfilePictureRepository>() ? sl<ProfilePictureRepository>() : null,
  childId: childId,
  enabled: enabled,
  reconnect: reconnectBursaHesap,
)..load();

/// Düğmenin metni: veli çocuğunda "Avatarı değiştir", çocuğun kendi oturumunda "Avatarını değiştir", yetişkinde
/// "Fotoğrafını değiştir" (site `hesabim.profil.gorsel.*`).
String profilePictureButtonText(AppLocalizations l, {required bool forChild, required bool childSession}) {
  if (forChild) return l.profilePicChangeChild;
  return childSession ? l.profilePicChangeAvatar : l.profilePicChange;
}

/// Pencereyi açar; başarıda "Görsel güncellendi." / "Görsel kaldırıldı." duyurulur.
Future<void> openProfilePicture(BuildContext context, ProfilePictureViewModel vm, {required String title, required String initials}) async {
  final l = context.l10n;
  final outcome = await showProfilePictureSheet(context, vm, title: title, initials: initials);
  if (outcome == null || !context.mounted) return;
  showProfileSnack(context, outcome == ProfilePictureOutcome.removed ? l.profilePicRemoved : l.profilePicChanged);
}
