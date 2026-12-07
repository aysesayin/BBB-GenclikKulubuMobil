/// Veli eşliği: eşlikli yaş bandında çocuğun ve velinin kaydı (sepette kalemi) birbirine bağlıdır.
enum Escort {
  none,

  /// Velinin eşlik kaydı: tek başına iptal edilemez, çocuğun kaydı iptal edilince kapanır.
  parent,

  /// Veli eşliğinde katılan çocuğun kaydı.
  child,
}
