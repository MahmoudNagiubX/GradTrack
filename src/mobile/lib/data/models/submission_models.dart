enum ReviewStatus {
  notSubmitted,
  pendingReview,
  returned,
  approved;

  static ReviewStatus fromApi(String value) {
    switch (value) {
      case 'pending_review':
        return ReviewStatus.pendingReview;
      case 'returned':
        return ReviewStatus.returned;
      case 'approved':
        return ReviewStatus.approved;
      case 'not_submitted':
      default:
        return ReviewStatus.notSubmitted;
    }
  }

  String get label {
    switch (this) {
      case ReviewStatus.notSubmitted:
        return 'Not submitted';
      case ReviewStatus.pendingReview:
        return 'In review';
      case ReviewStatus.returned:
        return 'Changes requested';
      case ReviewStatus.approved:
        return 'Approved';
    }
  }
}

class SubmissionVersion {
  const SubmissionVersion({
    required this.id,
    required this.submissionId,
    required this.milestoneId,
    required this.teamId,
    required this.versionNumber,
    required this.submittedBy,
    required this.submittedAt,
    required this.deadlineAtSubmission,
    required this.isLate,
    required this.sourceType,
    required this.originalFilename,
    required this.fileSizeBytes,
    required this.mediaType,
    required this.url,
    required this.reviewStatus,
  });

  final String id;
  final String submissionId;
  final String milestoneId;
  final String teamId;
  final int versionNumber;
  final String submittedBy;
  final DateTime submittedAt;
  final DateTime deadlineAtSubmission;
  final bool isLate;
  final String sourceType; // 'file' | 'link'
  final String? originalFilename;
  final int? fileSizeBytes;
  final String? mediaType;
  final String? url;
  final ReviewStatus reviewStatus;

  String get receiptCode {
    final compact = id.replaceAll('-', '').toUpperCase();
    final tail = compact.length >= 6 ? compact.substring(0, 6) : compact;
    return 'GT-SUB-$tail';
  }

  String get displaySource => sourceType == 'file'
      ? (originalFilename ?? 'Uploaded file')
      : (url ?? '');

  factory SubmissionVersion.fromJson(Map<String, dynamic> json) {
    return SubmissionVersion(
      id: json['id'] as String,
      submissionId: json['submission_id'] as String,
      milestoneId: json['milestone_id'] as String,
      teamId: json['team_id'] as String,
      versionNumber: (json['version_number'] as num).toInt(),
      submittedBy: json['submitted_by'] as String,
      submittedAt: DateTime.parse(json['submitted_at'] as String).toUtc(),
      deadlineAtSubmission: DateTime.parse(
        json['deadline_at_submission'] as String,
      ).toUtc(),
      isLate: (json['is_late'] as bool?) ?? false,
      sourceType: json['source_type'] as String,
      originalFilename: json['original_filename'] as String?,
      fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt(),
      mediaType: json['media_type'] as String?,
      url: json['url'] as String?,
      reviewStatus: ReviewStatus.fromApi(json['review_status'] as String),
    );
  }
}

class SupervisorReview {
  const SupervisorReview({
    required this.id,
    required this.versionId,
    required this.reviewerId,
    required this.decision,
    required this.feedback,
    required this.reviewedAt,
  });

  final String id;
  final String versionId;
  final String reviewerId;
  final ReviewStatus decision;
  final String? feedback;
  final DateTime reviewedAt;

  factory SupervisorReview.fromJson(Map<String, dynamic> json) {
    return SupervisorReview(
      id: json['id'] as String,
      versionId: json['version_id'] as String,
      reviewerId: json['reviewer_id'] as String,
      decision: ReviewStatus.fromApi(json['decision'] as String),
      feedback: json['feedback'] as String?,
      reviewedAt: DateTime.parse(json['reviewed_at'] as String).toUtc(),
    );
  }
}

class PendingReviewSubmission {
  const PendingReviewSubmission({
    required this.id,
    required this.teamId,
    required this.teamName,
    required this.milestoneId,
    required this.milestoneName,
    required this.versionNumber,
    required this.submitterName,
    required this.submittedAt,
    required this.isLate,
    required this.sourceType,
    this.originalFilename,
    this.fileSizeBytes,
    this.url,
  });

  final String id;
  final String teamId;
  final String teamName;
  final String milestoneId;
  final String milestoneName;
  final int versionNumber;
  final String submitterName;
  final DateTime submittedAt;
  final bool isLate;
  final String sourceType;
  final String? originalFilename;
  final int? fileSizeBytes;
  final String? url;

  factory PendingReviewSubmission.fromJson(Map<String, dynamic> json) =>
      PendingReviewSubmission(
        id: json['id'] as String,
        teamId: json['team_id'] as String,
        teamName: json['team_name'] as String,
        milestoneId: json['milestone_id'] as String,
        milestoneName: json['milestone_name'] as String,
        versionNumber: (json['version_number'] as num).toInt(),
        submitterName: json['submitter_name'] as String,
        submittedAt: DateTime.parse(json['submitted_at'] as String).toUtc(),
        isLate: json['is_late'] as bool,
        sourceType: json['source_type'] as String,
        originalFilename: json['original_filename'] as String?,
        fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt(),
        url: json['url'] as String?,
      );
}
