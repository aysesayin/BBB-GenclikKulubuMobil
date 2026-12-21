import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/repositories/child_link_repository.dart';
import '../../../../l10n/l10n.dart';
import '../view/child_device_link_view.dart';

/// Giriş ekranının ikincil eylemi: "Çocuk profili kur" (veliden kod/QR almış çocuk için).
class ChildSetupEntry extends StatelessWidget {
  const ChildSetupEntry({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.childSetupEntryHint, textAlign: TextAlign.center, style: AppTypography.body(12, color: p.mut)),
          AppButton.text(key: const Key('childSetupEntry'), label: l.childSetupTitle, onPressed: () => context.push(Routes.childSetup)),
        ],
      ),
    );
  }
}

/// Veli tarafında cihaz bağlama açık mı: aydınlatma metni yayımlanmışsa (404 / `aydinlatma_yok` → kapalı, düğmeler
/// hiç çizilmez). Geçici hatada da gizli kalır (ekran yeniden açılınca sorulur). [_repo] null (DI'sız ekran testi) →
/// kapalı.
class ChildLinkAvailability extends BaseViewModel {
  ChildLinkAvailability(this._repo);

  final ChildLinkRepository? _repo;

  bool _available = false;
  bool get available => _available;

  Future<void> load() async {
    final repo = _repo;
    if (repo == null) return;
    final r = await repo.consentText();
    _available = r is Success;
    notify();
  }
}

/// Çocuk satırının altındaki "Cihaz bağla" ve "Bu cihazı çocuğa ata". [onSyncChildren]: bağlama ekranı "Çocukları
/// yenile" isteğiyle kapanınca.
class ChildLinkActions extends StatelessWidget {
  const ChildLinkActions({super.key, required this.childId, required this.onSyncChildren});

  final String childId;
  final VoidCallback onSyncChildren;

  Future<void> _open(BuildContext context, {required bool assign}) async {
    final result = await context.push<String>(Routes.childDeviceLink(childId, assign: assign));
    if (result == ChildDeviceLinkResult.syncChildren) onSyncChildren();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          AppButton.outline(
            key: Key('childLink-$childId'),
            label: l.childLinkAction,
            size: AppButtonSize.small,
            expand: false,
            onPressed: () => _open(context, assign: false),
          ),
          AppButton.text(
            key: Key('childAssign-$childId'),
            label: l.childLinkAssignAction,
            size: AppButtonSize.small,
            expand: false,
            onPressed: () => _open(context, assign: true),
          ),
        ],
      ),
    );
  }
}
