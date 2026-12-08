import '../models/api_exception.dart';
import '../models/presence.dart';
import 'api_client.dart';

class PresenceService {
  const PresenceService(this._api);

  static const maxIds = 100;

  final ApiClient _api;

  Future<Map<String, PresenceState>> presences(Iterable<String> userIds) async {
    final ids = userIds.toSet().take(maxIds).toList();
    if (ids.isEmpty) return const {};
    final res = await _api.requestJson(
      'GET',
      'presence',
      query: {'userIds': ids.join(',')},
    );
    final raw = res.json?['presences'];
    if (raw is! Map<String, dynamic>) {
      throw const ApiException(ApiFailure.invalidResponse);
    }
    return {
      for (final entry in raw.entries)
        entry.key: ?PresenceState.tryParse(entry.value),
    };
  }
}
