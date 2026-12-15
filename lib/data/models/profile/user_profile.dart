import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/utils/formatters.dart';

part 'user_profile.freezed.dart';
part 'user_profile.g.dart';

/// `GET /users/me` — oturumdaki kullanıcının profil özeti.
///
/// KVKK: TCKN sunucudan yalnız maskeli gelir (`tcknMasked`); istemci açık TCKN saklamaz.
@freezed
abstract class UserProfile with _$UserProfile {
  const UserProfile._();

  const factory UserProfile({
    required String id,
    required String firstName,
    required String lastName,
    @Default('') String tcknMasked,
    @Default('') String memberNo,
    @Default(1) int level,
    @Default('') String levelName,
    @Default('') String phoneMasked,
    @Default('') String emailMasked,
    String? avatarUrl,
    DateTime? passwordChangedAt,
    @Default(0) int buanBalance,
    @Default(0) int streak,

    /// Nüfus kaydındaki doğum tarihi (yalnız gün); bilinmiyorsa null → Ayarlar'da satır yok.
    DateTime? birthDate,

    /// Cinsiyet; alan hiç gelmediyse null → satır yok, merkez bildirmediyse [Gender.unspecified].
    @JsonKey(unknownEnumValue: Gender.unspecified) Gender? gender,

    /// Bursa Hesabı kullanıcı kodu (ortak karar 0056): saklanan biçim (ayraçsız, büyük harf, 8 karakter). Yalnız
    /// sahibine gösterilir; yoksa null (ekranda hiç çizilmez).
    String? userCode,
  }) = _UserProfile;

  factory UserProfile.fromJson(Map<String, dynamic> json) => _$UserProfileFromJson(json);

  /// Kullanıcı kodunun uzunluğu (saklanan biçim).
  static const userCodeLength = 8;

  /// Kodun ekran (ve kopyalama) biçimi `ABCD-EFGH`. Biçimi tutmayan değer olduğu gibi kalır (uydurma düzeltme yok).
  static String formatUserCode(String code) =>
      code.length == userCodeLength ? '${code.substring(0, 4)}-${code.substring(4)}' : code;

  /// [userCode]'un gösterimi; kod yoksa null.
  String? get displayUserCode => switch (userCode) {
    final code? when code.isNotEmpty => formatUserCode(code),
    _ => null,
  };

  String get fullName => '$firstName $lastName'.trim();

  String get initials {
    String first(String s) => s.isEmpty ? '' : String.fromCharCode(s.runes.first);
    return trUpper(first(firstName) + first(lastName));
  }

  /// Her durumda maskeli gösterim: sunucu yanlışlıkla açık TCKN gönderse bile maskelenir.
  String get displayTckn {
    final digits = tcknMasked.replaceAll(RegExp(r'\s'), '');
    return RegExp(r'^\d{11}$').hasMatch(digits) ? Fmt.maskTckn(digits) : tcknMasked;
  }
}

/// Profildeki cinsiyet (canlı `Cinsiyet`: `ERKEK`, `KADIN`, merkezi kimlik bildirmediyse `BELIRTILMEMIS`).
enum Gender { female, male, unspecified }
