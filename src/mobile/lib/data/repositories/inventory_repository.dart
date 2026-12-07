import 'dart:typed_data';

import '../../core/network/api_client.dart';
import '../models/inventory_models.dart';

class InventoryRepository {
  const InventoryRepository(this._client);

  final ApiClient _client;

  String _teamPath(String teamId) => '/teams/$teamId/inventory';

  Future<List<InventoryItem>> listItems(
    String teamId, {
    InventoryStatus? status,
  }) async {
    final result = await _client.getJson(
      _teamPath(teamId),
      queryParameters: status == null ? null : {'status': status.name},
    );
    return (result as List<dynamic>)
        .map((value) => InventoryItem.fromJson(value as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<InventoryBudgetSummary> getSummary(String teamId) async {
    final result = await _client.getJson('${_teamPath(teamId)}/summary');
    return InventoryBudgetSummary.fromJson(result as Map<String, dynamic>);
  }

  Future<InventoryItem> getItem({
    required String teamId,
    required String itemId,
  }) async {
    final result = await _client.getJson('${_teamPath(teamId)}/$itemId');
    return InventoryItem.fromJson(result as Map<String, dynamic>);
  }

  Future<InventoryItem> createItem({
    required String teamId,
    required Map<String, Object?> details,
  }) async {
    final result = await _client.postJson(_teamPath(teamId), body: details);
    return InventoryItem.fromJson(result as Map<String, dynamic>);
  }

  Future<InventoryItem> updateItem({
    required String teamId,
    required String itemId,
    required Map<String, Object?> changes,
  }) async {
    final result = await _client.patchJson(
      '${_teamPath(teamId)}/$itemId',
      body: changes,
    );
    return InventoryItem.fromJson(result as Map<String, dynamic>);
  }

  Future<InventoryItem> updateStatus({
    required String teamId,
    required String itemId,
    required InventoryStatus status,
  }) async {
    final result = await _client.patchJson(
      '${_teamPath(teamId)}/$itemId/status',
      body: {'status': status.name},
    );
    return InventoryItem.fromJson(result as Map<String, dynamic>);
  }

  Future<void> deleteItem({required String teamId, required String itemId}) {
    return _client.delete('${_teamPath(teamId)}/$itemId');
  }

  Future<List<InventoryAttachment>> listAttachments({
    required String teamId,
    required String itemId,
  }) async {
    final result = await _client.getJson(
      '${_teamPath(teamId)}/$itemId/attachments',
    );
    return (result as List<dynamic>)
        .map(
          (value) =>
              InventoryAttachment.fromJson(value as Map<String, dynamic>),
        )
        .toList(growable: false);
  }

  Future<InventoryAttachment> uploadAttachment({
    required String teamId,
    required String itemId,
    required String filename,
    required List<int> bytes,
    required String contentType,
  }) async {
    final result = await _client.postMultipartFile(
      '${_teamPath(teamId)}/$itemId/attachments',
      fieldName: 'file',
      filename: filename,
      bytes: bytes,
      contentType: contentType,
    );
    return InventoryAttachment.fromJson(result as Map<String, dynamic>);
  }

  Future<Uint8List?> downloadAttachment({
    required String teamId,
    required String itemId,
    required String attachmentId,
  }) {
    return _client.getBytes(
      '${_teamPath(teamId)}/$itemId/attachments/$attachmentId/download',
    );
  }
}
