import '../../core/network/api_result.dart';
import '../models/profile/my_rating.dart';
import '../models/ratings/public_rating.dart';
import '../services/rating_service.dart';

abstract interface class RatingRepository {
  Future<ApiResult<RatingPage>> list(RatingTarget target, String targetId, {int page = 1, int size = 10});
  Future<ApiResult<RatingLikeResult>> like(String ratingId);
  Future<ApiResult<void>> report(String ratingId);
}

class RatingRepositoryImpl implements RatingRepository {
  RatingRepositoryImpl(this._service);

  final RatingService _service;

  @override
  Future<ApiResult<RatingPage>> list(RatingTarget target, String targetId, {int page = 1, int size = 10}) =>
      _service.list(target, targetId, page: page, size: size);

  @override
  Future<ApiResult<RatingLikeResult>> like(String ratingId) => _service.like(ratingId);

  @override
  Future<ApiResult<void>> report(String ratingId) => _service.report(ratingId);
}
