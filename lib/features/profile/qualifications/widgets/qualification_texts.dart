import 'package:flutter/material.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/account_extras.dart';
import '../../../../l10n/l10n.dart';

/// Nitelik kodu → ad; alt kademe (`ogrenci:lisans`) yalnız kök adıyla gösterilir, bilinmeyen kod olduğu gibi.
String qualificationTypeName(AppLocalizations l, String code) {
  final root = code.split(':').first;
  return switch (root) {
    'engelli' => l.hsqQualTypeEngelli,
    'sehit_yakini' => l.hsqQualTypeSehitYakini,
    'gazi' => l.hsqQualTypeGazi,
    'gazi_yakini' => l.hsqQualTypeGaziYakini,
    'ogrenci' => l.hsqQualTypeOgrenci,
    'personel' => l.hsqQualTypePersonel,
    _ => code,
  };
}

String relationName(AppLocalizations l, String code) => switch (code) {
  'es' => l.hsqRelEs,
  'anne' => l.hsqRelAnne,
  'baba' => l.hsqRelBaba,
  'cocuk' => l.hsqRelCocuk,
  'kardes' => l.hsqRelKardes,
  _ => code,
};

/// Durum hapı: metin + ikon (yalnız renkle değil).
Widget qualificationStatusPill(BuildContext context, QualificationStatus status) {
  final p = context.palette;
  final l = context.l10n;
  final (label, icon, bg, fg) = switch (status) {
    QualificationStatus.approved => (l.hsqQualStatusApproved, AppIcons.check, p.grnS, p.grnT),
    QualificationStatus.pending => (l.hsqQualStatusPending, AppIcons.clock, p.purS, p.purT),
    QualificationStatus.rejected => (l.hsqQualStatusRejected, AppIcons.close, p.pinkS, p.pinkT),
    QualificationStatus.expired || QualificationStatus.unknown => (l.hsqQualStatusExpired, AppIcons.info, p.sf2, p.mut),
  };
  return _Pill(label: label, icon: icon, background: bg, foreground: fg);
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.icon, required this.background, required this.foreground});

  final String label, icon;
  final Color background, foreground;

  @override
  Widget build(BuildContext context) => Container(
    height: 26,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(13)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(icon, size: 12, color: foreground, strokeWidth: 3),
        const SizedBox(width: 4),
        Text(label, maxLines: 1, style: AppTypography.body(12, weight: FontWeight.w900, color: foreground)),
      ],
    ),
  );
}

/// Merkezin nitelik hata kodları; bilinmeyen kod genel hata iletisine düşer.
String qualificationErrorText(BuildContext context, AppException e) {
  final l = context.l10n;
  return switch (e.code) {
    'nitelik_basvuru.bekleyen_basvuru_var' => l.hsqErrPendingExists,
    'nitelik_basvuru.zaten_onayli' => l.hsqErrAlreadyApproved,
    'nitelik_basvuru.tur_basvurulamaz' => l.hsqErrTypeNotAllowed,
    'nitelik_basvuru.belge_gecersiz' || 'nitelik_basvuru.belge_sayisi_gecersiz' => l.hsqErrDocInvalid,
    'nitelik_basvuru.belge_zararli' => l.hsqErrDocInfected,
    'nitelik_basvuru.cok_buyuk' => l.hsqErrTooLarge,
    'nitelik_basvuru.geri_cekilemez' => l.hsqErrNotWithdrawable,
    'nitelik_basvuru.islem_suruyor' => l.hsqErrInProgress,
    'nitelik_basvuru.profil_bagli_degil' => l.hsqErrNotLinked,
    'nitelik_basvuru.yogun' ||
    'nitelik_basvuru.cok_sik' ||
    'nitelik_basvuru.tarama_yapilamadi' ||
    'nitelik_basvuru.merkez_ulasilamiyor' ||
    'nitelik_basvuru.basarisiz' => l.hsqErrRetryLater,
    _ => errorMessageOf(context, e),
  };
}
