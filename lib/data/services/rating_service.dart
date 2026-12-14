import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../models/profile/my_rating.dart';
import '../models/ratings/public_rating.dart';

/// Herkese açık değerlendirmeler (program, tesis). Mock sözleşmesinde karşılığı yok: bölüm gizlenir
/// ([UnavailableException]). Canlısı `LiveRatingService`.
class RatingService {
  const RatingService();

  Future<ApiResult<RatingPage>> list(RatingTarget target, String targetId, {int page = 1, int size = 10}) async =>
      const Failure(UnavailableException());

  /// "Faydalı" işaretini değiştirir (ikinci çağrı kaldırır).
  Future<ApiResult<RatingLikeResult>> like(String ratingId) async => const Failure(UnavailableException());

  /// Uygunsuz içerik bildirimi; yorum yönetici incelemesine düşer.
  Future<ApiResult<void>> report(String ratingId) async => const Failure(UnavailableException());
}
