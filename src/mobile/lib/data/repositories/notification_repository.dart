import '../../core/network/api_client.dart';
import '../models/notification_models.dart';

class NotificationRepository {
  const NotificationRepository(this._client);

  final ApiClient _client;

  Future<List<ReminderItem>> listNotifications({
    bool unreadOnly = false,
  }) async {
    final json = await _client.getJson(
      '/notifications',
      queryParameters: unreadOnly ? const {'unread_only': 'true'} : null,
    );
    final list = json as List<dynamic>;
    return list
        .map((e) => ReminderItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<MarkReminderReadResponse> markRead(String reminderId) async {
    final json = await _client.postJson('/notifications/$reminderId/read');
    return MarkReminderReadResponse.fromJson(json as Map<String, dynamic>);
  }
}
