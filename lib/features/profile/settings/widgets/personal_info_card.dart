import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../data/models/profile/user_profile.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/profile_ui.dart';
import 'settings_rows.dart';

/// Ayarlar › Kişisel bilgiler: ad soyad, doğum tarihi ve cinsiyet; yalnız okunur (sitedeki "Hesap bilgileri" gibi).
/// Nüfus kaydından gelir, uygulamadan değiştirilmez. Bilinmeyen alanın satırı çizilmez.
class PersonalInfoCard extends StatelessWidget {
  const PersonalInfoCard({super.key, required this.user});

  final UserProfile user;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final birth = user.birthDate;
    final gender = user.gender;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DividedCard(
          children: [
            SettingsInfoRow(title: l.profileFullName, value: user.fullName),
            if (birth != null) SettingsInfoRow(title: l.profileBirthDate, value: Fmt.fullDate(birth, l.localeName)),
            if (gender != null) SettingsInfoRow(title: l.profileGender, value: genderLabel(l, gender)),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
          child: Text(l.profilePersonalNote, style: AppTypography.body(12, color: context.palette.mut)),
        ),
      ],
    );
  }

  static String genderLabel(AppLocalizations l, Gender g) => switch (g) {
    Gender.female => l.profileGenderFemale,
    Gender.male => l.profileGenderMale,
    Gender.unspecified => l.profileNotSpecified,
  };
}
