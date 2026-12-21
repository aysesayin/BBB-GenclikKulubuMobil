import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/repositories/child_link_repository.dart';
import '../../../../l10n/l10n.dart';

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

  /// Cevap geldi mi (gelene kadar ne düğme ne "bağlama kapalı" notu çizilir).
  bool _loaded = false;
  bool get loaded => _loaded;

  Future<void> load() async {
    final repo = _repo;
    if (repo == null) {
      _loaded = true;
      notify();
      return;
    }
    final r = await repo.consentText();
    _available = r is Success;
    _loaded = true;
    notify();
  }
}
