import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/dio_client.dart';
import '../models/stories/story.dart';

/// Hikâyeler: detay + görüldü bildirimi.
///
/// Görüldü her segment için ayrı bildirilir ([markSeen]); sunucu ucu hikâye düzeyindedir, segment kimliği
/// yalnız cihazda tutan canlı serviste (`LiveStoryService`) kullanılır.
class StoryService {
  StoryService(this._client);

  final DioClient _client;

  Future<ApiResult<Story>> detail(String id) =>
      _client.get(ApiEndpoints.storyDetail(id), parse: (d) => Story.fromJson(Json.map(d)), cacheKey: 'story.$id');

  Future<ApiResult<void>> markSeen(String storyId, String slideId) =>
      _client.post(ApiEndpoints.storySeen(storyId), parse: Json.ignore);
}
