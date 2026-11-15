import '../models/media_type.dart';
import 'api_client.dart';

class AnimeMappingService {
  const AnimeMappingService(this._api);

  final ApiClient _api;

  Future<int?> resolve(MediaType type, String tmdbId) async {
    if (type != MediaType.movie && type != MediaType.tv) return null;
    if (!RegExp(r'^[1-9]\d*$').hasMatch(tmdbId)) return null;
    final json = await _api.getJson('anime/resolve/${type.slug}/$tmdbId');
    final anime = json['anime'];
    return anime is Map<String, dynamic> ? anime['malId'] as int? : null;
  }
}
