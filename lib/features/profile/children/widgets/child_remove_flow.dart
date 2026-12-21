import 'package:flutter/material.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/account_ops.dart';
import '../../../../data/models/profile/child_profile.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/children_view_model.dart';

/// Çocuk satırına dokununca: açık → ad + sonuç cümlesi + yıkıcı "Çocuğu kaldır"; yeniden bağlan → aynı sayfanın
/// "Yeniden giriş yap" biçimi. Sonuç snack ile bildirilir.
Future<void> openChildRemoveSheet(
  BuildContext context,
  ChildrenViewModel vm,
  ChildProfile child, {
  required Future<void> Function() onReconnect,
}) async {
  final l = context.l10n;
  if (vm.removeState == AccountOpState.reconnect) {
    final go = await showConfirmSheet(
      context,
      title: child.displayName,
      message: l.childrenRemoveReconnectBody,
      confirmLabel: l.profileChildReloginAction,
    );
    if (go && context.mounted) await onReconnect();
    return;
  }
  final ok = await showConfirmSheet(
    context,
    title: child.displayName,
    message: l.childrenRemoveBody,
    confirmLabel: l.childrenRemoveAction,
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  final error = await vm.remove(child);
  if (!context.mounted || error is CancelledException) return;
  if (error == null) {
    Haptics.medium();
    showProfileSnack(context, l.childrenRemoved(child.displayName));
    return;
  }
  // Oturum izni yetmedi: kaldırma yeniden giriş sonrası denenebilir, aynı sayfa o biçimde açılır.
  if (ChildrenViewModel.needsReconnect(error)) {
    await openChildRemoveSheet(context, vm, child, onReconnect: onReconnect);
    return;
  }
  showProfileSnack(context, childRemoveErrorText(context, error));
}

String childRemoveErrorText(BuildContext context, AppException e) {
  final l = context.l10n;
  return switch (e) {
    AppException(code: 'cocuk_kaldirma.acik_kayit_var') => l.childrenRemoveOpenRegs,
    RateLimitException(:final retryAfterSeconds?) => l.profileChildRateLimited(retryAfterSeconds),
    RateLimitException() => l.childrenRemoveRateLimited,
    AppException(code: 'cocuk_kaldirma.kapali' || 'cocuk_kaldirma.yapilandirma_hatasi') => l.childrenRemoveUnavailable,
    NetworkException() => errorMessageOf(context, e),
    _ when childProfileMessageFor(l, e) != null => errorMessageOf(context, e),
    _ => l.childrenRemoveFailed,
  };
}
