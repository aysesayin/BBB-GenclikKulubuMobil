/// Herkese açık değerlendirme (`HerkeseAcikDegerlendirme`). Yazar adı maskeli gelir ("Ayşe K."), anonimde [author]
/// null. [liked]: bu cihazda "faydalı" işaretlendi mi (liste ucu bildirmez; işaret ucunun yanıtından öğrenilir).
class PublicRating {
  const PublicRating({
    required this.id,
    required this.score,
    this.author,
    this.comment,
    this.anonymous = false,
    this.helpfulCount = 0,
    this.createdAt,
    this.liked = false,
    this.reported = false,
  });

  final String id;
  final int score;
  final String? author;
  final String? comment;
  final bool anonymous;
  final int helpfulCount;
  final DateTime? createdAt;
  final bool liked;

  /// Bu oturumda bildirildi (sunucu yorumu hemen gizlemez; yönetici inceler).
  final bool reported;

  PublicRating copyWith({int? helpfulCount, bool? liked, bool? reported}) => PublicRating(
    id: id,
    score: score,
    author: author,
    comment: comment,
    anonymous: anonymous,
    helpfulCount: helpfulCount ?? this.helpfulCount,
    createdAt: createdAt,
    liked: liked ?? this.liked,
    reported: reported ?? this.reported,
  );
}

/// `DegerlendirmeListesi {ortalama, toplamDegerlendirme, degerlendirmeler}` — bir sayfa.
class RatingPage {
  const RatingPage({required this.average, required this.total, required this.items});

  final double average;
  final int total;
  final List<PublicRating> items;
}

/// `BegeniSonucu {begenildi, faydaliSayisi}`.
class RatingLikeResult {
  const RatingLikeResult({required this.liked, required this.helpfulCount});

  final bool liked;
  final int helpfulCount;
}
