/// Bursa Hesabı'na (merkezi kimlik) bağlı bir işlemin uygulamadaki durumu: `GET auth/bursa-hesap/islemler` →
/// `durumlar`. [open]: işlem uygulama içinde yapılır. [reconnect]: oturum gerekli izni taşımıyor, yeniden giriş
/// ister. [soon]: merkezde izin yok; bileşen tasarımdaki yerinde "Yakında" ile çizilir.
enum AccountOpState { open, reconnect, soon }

/// Çocuk ekleme/kaldırma ve telefon/e-posta değişiminin durumu. Bu işlemler Gençlik Kulübü API'si üzerinden yapılır;
/// uygulama giriş ve üyelik dışında hesap.bursa.bel.tr'ye gitmez.
class AccountOps {
  const AccountOps({this.childAdd = AccountOpState.soon, this.childRemove = AccountOpState.soon, this.profileEdit = AccountOpState.soon});

  /// `durumlar` yoksa (eski API) bool alanlar okunur: `true` = açık. Bilinmeyen değer "yakında" sayılır.
  factory AccountOps.fromJson(Map<String, dynamic> j) {
    final states = j['durumlar'];
    AccountOpState pick(String key) {
      if (states is Map) return _state(states[key]);
      return j[key] == true ? AccountOpState.open : AccountOpState.soon;
    }

    return AccountOps(childAdd: pick('cocukEkleme'), childRemove: pick('cocukKaldirma'), profileEdit: pick('profilDuzenleme'));
  }

  /// Mock: bütün işlemler açık (tasarımdaki akış).
  static const allOpen = AccountOps(childAdd: AccountOpState.open, childRemove: AccountOpState.open, profileEdit: AccountOpState.open);

  /// Durum okunamadı: ne form ne dış bağlantı gösterilir.
  static const allSoon = AccountOps();

  final AccountOpState childAdd, childRemove, profileEdit;

  /// İşlemin yanıtı durumu değiştirdiğinde (ör. `scope_yetersiz` → yeniden bağlan) ekranın yerel kopyası için.
  AccountOps copyWith({AccountOpState? childAdd, AccountOpState? childRemove, AccountOpState? profileEdit}) => AccountOps(
    childAdd: childAdd ?? this.childAdd,
    childRemove: childRemove ?? this.childRemove,
    profileEdit: profileEdit ?? this.profileEdit,
  );

  static AccountOpState _state(Object? value) => switch (value) {
    'acik' => AccountOpState.open,
    'yenidenBaglan' => AccountOpState.reconnect,
    _ => AccountOpState.soon,
  };
}
