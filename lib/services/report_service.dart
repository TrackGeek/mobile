import 'api_client.dart';

enum ReportTargetType { user, message, comment }

enum ReportReason { spam, harassment, hateSpeech, inappropriate, other }

class ReportService {
  const ReportService(this._api);

  static const detailsMaxLength = 1000;

  final ApiClient _api;

  Future<void> report({
    required ReportTargetType targetType,
    required String targetId,
    required ReportReason reason,
    String? details,
  }) {
    final trimmed = details?.trim();
    return _api.requestJson(
      'POST',
      'report',
      body: {
        'targetType': switch (targetType) {
          ReportTargetType.user => 'User',
          ReportTargetType.message => 'Message',
          ReportTargetType.comment => 'Comment',
        },
        'targetId': targetId,
        'reason': switch (reason) {
          ReportReason.spam => 'Spam',
          ReportReason.harassment => 'Harassment',
          ReportReason.hateSpeech => 'HateSpeech',
          ReportReason.inappropriate => 'Inappropriate',
          ReportReason.other => 'Other',
        },
        if (trimmed != null && trimmed.isNotEmpty) 'details': trimmed,
      },
    );
  }
}
