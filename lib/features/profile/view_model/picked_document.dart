/// Kullanıcının seçtiği yerel dosya (indirim belgesi, destek eki).
/// Görünüm `pickDocument` ile (kamera, galeri ya da dosya) seçer; ViewModel yalnız bu değeri tutar.
class PickedDocument {
  const PickedDocument({required this.path, required this.name, required this.sizeBytes});

  final String path, name;
  final int sizeBytes;

  /// Sunucu `DosyaDogrulayici.AzamiBoyut` ve site `BELGE_KURALI`: en çok 10 MB.
  static const maxBytes = 10 * 1024 * 1024;

  bool get tooLarge => sizeBytes > maxBytes;
}
