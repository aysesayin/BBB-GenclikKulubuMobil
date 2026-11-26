import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/profile_ui.dart';

/// Canlı mod: çocuk ekleme formu yerine açıklama + "Bursa Hesabı'nda yönet" bağlantısı
/// (çocuk profilleri merkezi kimlikte tutulur, `profil/cocuk` canlıda kapalı).
class BursaHesapCard extends StatelessWidget {
  const BursaHesapCard({super.key});

  Future<void> _open(BuildContext context) async {
    final l = context.l10n;
    final ok = await launchUrl(Uri.parse(ApiConfig.bursaHesapUrl), mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) showProfileSnack(context, l.profileChildrenCentralOpenFailed);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(l.profileChildrenCentralTitle, style: AppTypography.display(20, color: p.ink)),
          ),
          const SizedBox(height: 10),
          Text(l.profileChildrenCentralBody, style: AppTypography.body(14, color: p.mut)),
          const SizedBox(height: 16),
          AppButton.outline(label: l.profileChildrenCentralCta, onPressed: () => _open(context)),
        ],
      ),
    );
  }
}
