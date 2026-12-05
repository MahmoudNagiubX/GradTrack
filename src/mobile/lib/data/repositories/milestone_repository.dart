import 'dart:typed_data';

import '../../core/network/api_client.dart';
import '../../core/network/api_error.dart';
import '../models/milestone_models.dart';
import '../models/submission_models.dart';

class MilestoneRepository {
  const MilestoneRepository(this._client);

  final ApiClient _client;

  Future<List<Milestone>> listMilestones(String teamId) async {
    final json = await _client.getJson('/teams/$teamId/milestones');
    final list = json as List<dynamic>;
    return list
        .map((e) => Milestone.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Milestone> getMilestone({
    required String teamId,
    required String milestoneId,
  }) async {
    final json = await _client.getJson(
      '/teams/$teamId/milestones/$milestoneId',
    );
    return Milestone.fromJson(json as Map<String, dynamic>);
  }

  Future<List<SubmissionVersion>> listSubmissions({
    required String teamId,
    required String milestoneId,
  }) async {
    final json = await _client.getJson(
      '/teams/$teamId/milestones/$milestoneId/submissions',
    );
    final list = json as List<dynamic>;
    return list
        .map((e) => SubmissionVersion.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<SubmissionVersion> submitLink({
    required String teamId,
    required String milestoneId,
    required String url,
    bool isRevision = false,
  }) async {
    final suffix = isRevision ? 'revisions/link' : 'link';
    final json = await _client.postJson(
      '/teams/$teamId/milestones/$milestoneId/submissions/$suffix',
      body: {'url': url.trim()},
    );
    return SubmissionVersion.fromJson(json as Map<String, dynamic>);
  }

  Future<SubmissionVersion> submitFile({
    required String teamId,
    required String milestoneId,
    required String filename,
    required List<int> bytes,
    bool isRevision = false,
  }) async {
    final suffix = isRevision ? 'revisions/file' : 'file';
    final json = await _client.postMultipartFile(
      '/teams/$teamId/milestones/$milestoneId/submissions/$suffix',
      fieldName: 'file',
      filename: filename,
      bytes: bytes,
    );
    return SubmissionVersion.fromJson(json as Map<String, dynamic>);
  }

  Future<SupervisorReview?> getReview({
    required String teamId,
    required String milestoneId,
    required String versionId,
  }) async {
    try {
      final json = await _client.getJson(
        '/teams/$teamId/milestones/$milestoneId/submissions/$versionId/review',
      );
      return SupervisorReview.fromJson(json as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.isNotFound) return null;
      rethrow;
    }
  }

  Future<Uint8List?> downloadSubmissionFile({
    required String teamId,
    required String milestoneId,
    required String versionId,
  }) {
    return _client.getBytes(
      '/teams/$teamId/milestones/$milestoneId/submissions/$versionId/download',
    );
  }
}
